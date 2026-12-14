import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../../services/location_service.dart';

/// Captured photograph paired with device GPS & UTC timestamp metadata.
class CapturedEvidencePhoto {
  const CapturedEvidencePhoto({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
    required this.capturedAtUtc,
    required this.isGeoVerified,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    this.locationWarning,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
  final DateTime capturedAtUtc;
  final bool isGeoVerified;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final String? locationWarning;
}

/// Exception raised when photo capture or validation fails.
class CameraCaptureException implements Exception {
  const CameraCaptureException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Abstraction over camera capture & GPS tagging for clean testing.
abstract class CameraCaptureService {
  /// Opens the device camera directly (never gallery) and tags the captured
  /// image with current GPS coordinates and UTC timestamp.
  Future<CapturedEvidencePhoto?> captureIncidentPhoto();

  /// Picks or captures a photo for Lost & Found items (max 5 MB).
  Future<CapturedEvidencePhoto?> pickLostFoundPhoto({required bool fromCamera});
}

/// Production implementation powered by `image_picker` + [LocationService].
class ImagePickerCameraService implements CameraCaptureService {
  ImagePickerCameraService({
    ImagePicker? picker,
    LocationService? locationService,
  })  : _picker = picker ?? ImagePicker(),
        _locationService = locationService ?? const GeolocatorLocationService();

  static const int maxImageBytes = 5 * 1024 * 1024; // 5 MB

  final ImagePicker _picker;
  final LocationService _locationService;

  @override
  Future<CapturedEvidencePhoto?> captureIncidentPhoto() async {
    // Strictly use device camera for verified incident evidence (never gallery).
    final XFile? file = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      imageQuality: 75,
      maxWidth: 1600,
      maxHeight: 1600,
    );

    if (file == null) return null;

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const CameraCaptureException('Captured photograph is empty.');
    }
    if (bytes.length > maxImageBytes) {
      final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
      throw CameraCaptureException(
        'Photograph is too large ($sizeMb MB). Maximum allowed size is 5 MB.',
      );
    }

    final capturedAtUtc = DateTime.now().toUtc();
    final locationResult = await _locationService.resolveCurrentPosition(
      requestPermissionIfNeeded: true,
      highAccuracy: true,
    );

    final isGeoVerified = locationResult.hasCoordinates;
    final warning = isGeoVerified
        ? null
        : (locationResult.errorMessage ??
            'GPS location is unavailable. Photo is not geo-verified.');

    return CapturedEvidencePhoto(
      bytes: bytes,
      fileName: 'incident_photo.jpg',
      mimeType: _resolveMimeType(file.name),
      capturedAtUtc: capturedAtUtc,
      isGeoVerified: isGeoVerified,
      latitude: isGeoVerified ? locationResult.latitude : null,
      longitude: isGeoVerified ? locationResult.longitude : null,
      accuracyMeters: isGeoVerified ? locationResult.accuracyMeters : null,
      locationWarning: warning,
    );
  }

  @override
  Future<CapturedEvidencePhoto?> pickLostFoundPhoto({
    required bool fromCamera,
  }) async {
    final XFile? file = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 1600,
      maxHeight: 1600,
    );

    if (file == null) return null;

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const CameraCaptureException('Selected image is empty.');
    }
    if (bytes.length > maxImageBytes) {
      final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
      throw CameraCaptureException(
        'Image is too large ($sizeMb MB). Maximum allowed size is 5 MB.',
      );
    }

    final mime = _resolveMimeType(file.name);
    if (mime != 'image/jpeg' &&
        mime != 'image/png' &&
        mime != 'image/webp') {
      throw const CameraCaptureException(
        'Unsupported image format. Please use JPG, PNG, or WebP.',
      );
    }

    return CapturedEvidencePhoto(
      bytes: bytes,
      fileName: file.name.isEmpty ? 'item_photo.jpg' : file.name,
      mimeType: mime,
      capturedAtUtc: DateTime.now().toUtc(),
      isGeoVerified: false,
    );
  }

  String _resolveMimeType(String fileName) {
    final lower = fileName.trim().toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
