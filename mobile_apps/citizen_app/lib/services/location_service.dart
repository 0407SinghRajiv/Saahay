import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../core/logging/app_logger.dart';

/// Current state of GPS location permission and hardware availability.
enum LocationStateStatus {
  initial,
  loading,
  granted,
  denied,
  deniedForever,
  serviceDisabled,
  error,
}

/// Result of a location fetch attempt.
class LocationFetchResult {
  const LocationFetchResult({
    required this.status,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    this.errorMessage,
  });

  final LocationStateStatus status;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final String? errorMessage;

  bool get hasCoordinates {
    if (status != LocationStateStatus.granted) return false;
    final lat = latitude;
    final lng = longitude;
    if (lat == null || lng == null) return false;
    if (lat.isNaN || lng.isNaN || !lat.isFinite || !lng.isFinite) return false;
    if (lat == 0.0 && lng == 0.0) return false;
    return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0;
  }

  /// True when GPS lock is coarser than 150 m (e.g. cell tower fallback).
  bool get isLowAccuracy =>
      accuracyMeters != null &&
      accuracyMeters!.isFinite &&
      accuracyMeters! > 150.0;
}

/// Abstraction over device GPS & permission checks for clean testing.
abstract class LocationService {
  /// Returns last known OS GPS fix without prompting or blocking, if available.
  Future<LocationFetchResult?> getLastKnownPosition();

  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  });

  Future<bool> openAppSettings();

  Future<bool> openLocationSettings();
}

/// Production location service powered by `geolocator`.
///
/// Hardened against:
/// - Hung platform channels (explicit Dart `.timeout()` guards on every call)
/// - Concurrent `requestPermission()` calls (single-flight lock)
/// - High-accuracy GPS timeouts indoors/post-camera (safe fallback to medium
///   accuracy and last-known OS position, each isolated in try/catch)
/// - `denied`, `deniedForever`, `unableToDetermine`, and disabled services
/// - Null, NaN, infinite, `(0, 0)`, and out-of-range coordinates
class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  static const Duration _serviceCheckTimeout = Duration(seconds: 4);
  static const Duration _permissionCheckTimeout = Duration(seconds: 5);
  static const Duration _permissionRequestTimeout = Duration(seconds: 25);
  static const Duration _lastKnownTimeout = Duration(seconds: 3);

  static Future<LocationPermission>? _inFlightPermissionRequest;

  @override
  Future<LocationFetchResult?> getLastKnownPosition() async {
    if (!kIsWeb && !Platform.isAndroid && !Platform.isIOS) return null;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled()
          .timeout(_serviceCheckTimeout, onTimeout: () => false);
      if (!serviceEnabled) return null;

      final permission = await Geolocator.checkPermission()
          .timeout(_permissionCheckTimeout, onTimeout: () => LocationPermission.denied);
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          permission == LocationPermission.unableToDetermine) {
        return null;
      }

      final last = await Geolocator.getLastKnownPosition()
          .timeout(_lastKnownTimeout, onTimeout: () => null);
      if (last == null) return null;
      final candidate = LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: last.latitude,
        longitude: last.longitude,
        accuracyMeters: last.accuracy,
      );
      return candidate.hasCoordinates ? candidate : null;
    } on MissingPluginException {
      return null;
    } catch (err) {
      AppLogger.warn('GPS', 'last_known_failed', {
        'errorType': err.runtimeType.toString(),
      });
      return null;
    }
  }

  Future<LocationPermission> _requestPermissionSingleFlight() async {
    final existing = _inFlightPermissionRequest;
    if (existing != null) {
      AppLogger.debug('GPS', 'permission_request_coalesced');
      return existing;
    }

    late final Future<LocationPermission> future;
    future = () async {
      try {
        return await Geolocator.requestPermission().timeout(
          _permissionRequestTimeout,
          onTimeout: () {
            AppLogger.warn('GPS', 'permission_request_timeout');
            return LocationPermission.denied;
          },
        );
      } on PermissionRequestInProgressException {
        AppLogger.warn('GPS', 'permission_request_in_progress');
        return Geolocator.checkPermission()
            .timeout(_permissionCheckTimeout, onTimeout: () => LocationPermission.denied);
      } finally {
        if (identical(_inFlightPermissionRequest, future)) {
          _inFlightPermissionRequest = null;
        }
      }
    }();
    _inFlightPermissionRequest = future;
    return future;
  }

  Future<Position?> _safeGetCurrentPosition({
    required LocationAccuracy accuracy,
    required Duration timeLimit,
  }) async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: accuracy,
          timeLimit: timeLimit,
        ),
      ).timeout(
        timeLimit + const Duration(seconds: 3),
        onTimeout: () => throw TimeoutException('GPS lookup timed out', timeLimit),
      );
    } on TimeoutException {
      AppLogger.warn('GPS', 'position_timeout', {
        'accuracy': accuracy.name,
        'limitSec': timeLimit.inSeconds,
      });
      return null;
    } on LocationServiceDisabledException {
      AppLogger.warn('GPS', 'service_disabled_during_fix');
      rethrow;
    } on PermissionDeniedException {
      AppLogger.warn('GPS', 'permission_denied_during_fix');
      rethrow;
    } catch (err) {
      AppLogger.warn('GPS', 'position_error', {
        'accuracy': accuracy.name,
        'errorType': err.runtimeType.toString(),
      });
      return null;
    }
  }

  Future<Position?> _safeGetLastKnown() async {
    try {
      return await Geolocator.getLastKnownPosition().timeout(
        _lastKnownTimeout,
        onTimeout: () => null,
      );
    } catch (err) {
      AppLogger.warn('GPS', 'fallback_last_known_error', {
        'errorType': err.runtimeType.toString(),
      });
      return null;
    }
  }

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
    bool highAccuracy = false,
  }) async {
    if (!kIsWeb && !Platform.isAndroid && !Platform.isIOS) {
      return const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage: 'GPS hardware is unavailable on this platform.',
      );
    }
    try {
      bool serviceEnabled;
      try {
        serviceEnabled = await Geolocator.isLocationServiceEnabled().timeout(
          _serviceCheckTimeout,
          onTimeout: () => throw TimeoutException('Location service check timed out'),
        );
      } on TimeoutException {
        AppLogger.warn('GPS', 'service_check_timeout');
        return const LocationFetchResult(
          status: LocationStateStatus.error,
          errorMessage: 'Location service did not respond in time. Please retry or pick location manually.',
        );
      }

      if (!serviceEnabled) {
        AppLogger.info('GPS', 'service_disabled');
        return const LocationFetchResult(
          status: LocationStateStatus.serviceDisabled,
          errorMessage: 'Location services are disabled on this device.',
        );
      }

      LocationPermission permission;
      try {
        permission = await Geolocator.checkPermission().timeout(
          _permissionCheckTimeout,
          onTimeout: () => throw TimeoutException('Permission check timed out'),
        );
      } on TimeoutException {
        AppLogger.warn('GPS', 'permission_check_timeout');
        return const LocationFetchResult(
          status: LocationStateStatus.error,
          errorMessage: 'Unable to check location permission right now. Please retry.',
        );
      }

      if (permission == LocationPermission.denied &&
          requestPermissionIfNeeded) {
        permission = await _requestPermissionSingleFlight();
      }

      AppLogger.debug('GPS', 'permission_status', {
        'status': permission.name,
        'highAccuracy': highAccuracy,
      });

      if (permission == LocationPermission.denied) {
        return const LocationFetchResult(
          status: LocationStateStatus.denied,
          errorMessage:
              'Location permission denied. Retry, pick manually on the map, or continue without GPS.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationFetchResult(
          status: LocationStateStatus.deniedForever,
          errorMessage:
              'Location permission is permanently denied. Enable it in app settings.',
        );
      }

      if (permission == LocationPermission.unableToDetermine) {
        AppLogger.warn('GPS', 'permission_unable_to_determine');
        return const LocationFetchResult(
          status: LocationStateStatus.error,
          errorMessage:
              'Location permission status could not be determined. Retry or select location manually.',
        );
      }

      Position? position;
      try {
        position = await _safeGetCurrentPosition(
          accuracy:
              highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
          timeLimit: Duration(seconds: highAccuracy ? 10 : 6),
        );

        // If high-accuracy GPS failed/timed out (common indoors or after camera),
        // fall back safely to medium accuracy, then last-known OS fix.
        if (position == null && highAccuracy) {
          AppLogger.info('GPS', 'falling_back_to_medium_accuracy');
          position = await _safeGetCurrentPosition(
            accuracy: LocationAccuracy.medium,
            timeLimit: const Duration(seconds: 5),
          );
        }

        if (position == null) {
          AppLogger.info('GPS', 'falling_back_to_last_known');
          position = await _safeGetLastKnown();
        }
      } on LocationServiceDisabledException {
        return const LocationFetchResult(
          status: LocationStateStatus.serviceDisabled,
          errorMessage: 'Location services were turned off. Enable GPS and retry.',
        );
      } on PermissionDeniedException {
        return const LocationFetchResult(
          status: LocationStateStatus.denied,
          errorMessage:
              'Location permission denied. Retry, pick manually on the map, or continue without GPS.',
        );
      }

      if (position == null) {
        AppLogger.warn('GPS', 'fix_unavailable');
        return const LocationFetchResult(
          status: LocationStateStatus.error,
          errorMessage:
              'Unable to acquire GPS signal right now. You can retry GPS, pick on the map, or continue without coordinates.',
        );
      }

      final resolved = LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
      );
      if (!resolved.hasCoordinates) {
        AppLogger.warn('GPS', 'invalid_coordinates_rejected');
        return const LocationFetchResult(
          status: LocationStateStatus.error,
          errorMessage:
              'Acquired invalid GPS coordinates. Move to an open area and retry, or pick on the map.',
        );
      }

      AppLogger.info('GPS', 'fix_acquired', {
        'accuracyM': resolved.accuracyMeters?.isFinite == true
            ? resolved.accuracyMeters!.round()
            : 'unknown',
        'lowAccuracy': resolved.isLowAccuracy,
      });
      return resolved;
    } on MissingPluginException {
      return const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage: 'GPS service is unavailable on this device.',
      );
    } on PlatformException catch (err) {
      AppLogger.error('GPS', 'platform_exception', error: err, fields: {
        'code': err.code,
      });
      return const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage:
            'Unable to acquire GPS signal right now. You can retry or select location manually.',
      );
    } catch (err, st) {
      AppLogger.error('GPS', 'unexpected_error', error: err, stackTrace: st);
      return const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage:
            'Unable to acquire GPS signal right now. You can retry or select location manually.',
      );
    }
  }

  @override
  Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (err) {
      AppLogger.warn('GPS', 'open_app_settings_failed', {
        'errorType': err.runtimeType.toString(),
      });
      return false;
    }
  }

  @override
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (err) {
      AppLogger.warn('GPS', 'open_location_settings_failed', {
        'errorType': err.runtimeType.toString(),
      });
      return false;
    }
  }
}
