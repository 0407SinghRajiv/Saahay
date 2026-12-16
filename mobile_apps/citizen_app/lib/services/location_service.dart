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

  bool get hasCoordinates =>
      status == LocationStateStatus.granted &&
      latitude != null &&
      longitude != null;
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
      return LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: last.latitude,
        longitude: last.longitude,
        accuracyMeters: last.accuracy,
      );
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

      return LocationFetchResult(
        status: LocationStateStatus.granted,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
      );
    } catch (_) {
      return const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage: 'Unable to acquire GPS signal right now.',
      );
    }
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
