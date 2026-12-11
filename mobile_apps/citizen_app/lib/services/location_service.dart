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
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
  });

  Future<bool> openAppSettings();

  Future<bool> openLocationSettings();
}

/// Production location service powered by `geolocator`.
class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationFetchResult> resolveCurrentPosition({
    bool requestPermissionIfNeeded = true,
  }) async {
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

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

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
