import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';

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
class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationFetchResult?> getLastKnownPosition() async {
    if (!kIsWeb && !Platform.isAndroid && !Platform.isIOS) return null;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      final last = await Geolocator.getLastKnownPosition();
      if (last == null) return null;
      final candidate = LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: last.latitude,
        longitude: last.longitude,
        accuracyMeters: last.accuracy,
      );
      return candidate.hasCoordinates ? candidate : null;
    } catch (_) {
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
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationFetchResult(
          status: LocationStateStatus.serviceDisabled,
          errorMessage: 'Location services are disabled on this device.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied &&
          requestPermissionIfNeeded) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const LocationFetchResult(
          status: LocationStateStatus.denied,
          errorMessage:
              'Location permission denied. Select your taluka manually or retry.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationFetchResult(
          status: LocationStateStatus.deniedForever,
          errorMessage:
              'Location permission is permanently denied. Enable it in app settings.',
        );
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
            accuracy:
                highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
            timeLimit: Duration(seconds: highAccuracy ? 12 : 6),
          ),
        );
      } catch (_) {
        if (!highAccuracy) {
          position = await Geolocator.getLastKnownPosition();
        }
      }

      if (position == null) {
        return const LocationFetchResult(
          status: LocationStateStatus.error,
          errorMessage: 'Unable to acquire GPS signal right now.',
        );
      }

      final resolved = LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
      );
      if (!resolved.hasCoordinates) {
        return const LocationFetchResult(
          status: LocationStateStatus.error,
          errorMessage: 'Acquired invalid GPS coordinates. Please move to an open area and retry.',
        );
      }
      return resolved;
    } catch (_) {
      return const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage: 'Unable to acquire GPS signal right now.',
      );
    }
  }

  @override
  Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }
}
