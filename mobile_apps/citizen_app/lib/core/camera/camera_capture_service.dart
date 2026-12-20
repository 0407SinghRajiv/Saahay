import 'package:flutter/services.dart';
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

  /// Recovers a captured incident photo if Android killed the activity while
  /// the camera intent was open. Returns `null` when nothing is pending.
  Future<CapturedEvidencePhoto?> recoverLostIncidentPhoto() async => null;

  /// Re-attempts GPS lock for an already captured photo without losing it.
  Future<CapturedEvidencePhoto> refreshGeoTag(CapturedEvidencePhoto photo) async =>
      photo;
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
    XFile? file;
    try {
      file = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        imageQuality: 75,
        maxWidth: 1600,
        maxHeight: 1600,
      );
    } on PlatformException catch (err) {
      final code = err.code.toLowerCase();
      if (code.contains('camera_access_denied') || code.contains('permission')) {
        throw const CameraCaptureException(
          'Camera permission denied. Enable camera access in app settings and retry.',
        );
      }
      if (code.contains('no_available_camera')) {
        throw const CameraCaptureException(
          'No camera is available on this device.',
        );
      }
      throw CameraCaptureException(
        err.message?.trim().isNotEmpty == true
            ? err.message!.trim()
            : 'Unable to open camera right now. Check camera permissions.',
      );
    } catch (_) {
      throw const CameraCaptureException(
        'Unable to open camera right now. Check camera permissions.',
      );
    }

    if (file == null) return null;
    return _buildGeoTaggedEvidence(file);
  }

  @override
  Future<CapturedEvidencePhoto?> recoverLostIncidentPhoto() async {
    try {
      final LostDataResponse response = await _picker.retrieveLostData();
      if (response.isEmpty || response.file == null) return null;
      return await _buildGeoTaggedEvidence(response.file!);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CapturedEvidencePhoto> refreshGeoTag(
    CapturedEvidencePhoto photo,
  ) async {
    final locationResult = await _locationService.resolveCurrentPosition(
      requestPermissionIfNeeded: true,
      highAccuracy: true,
    );
    final isGeoVerified = locationResult.hasCoordinates;
    final warning = isGeoVerified
        ? (locationResult.isLowAccuracy
            ? 'GPS accuracy is low (±${locationResult.accuracyMeters!.round()} m). Move to an open area for better pin accuracy.'
            : null)
        : (locationResult.errorMessage ??
            'GPS location is unavailable. Photo is not geo-verified.');

    return CapturedEvidencePhoto(
      bytes: photo.bytes,
      fileName: photo.fileName,
      mimeType: photo.mimeType,
      capturedAtUtc: photo.capturedAtUtc,
      isGeoVerified: isGeoVerified,
      latitude: isGeoVerified ? locationResult.latitude : null,
      longitude: isGeoVerified ? locationResult.longitude : null,
      accuracyMeters: isGeoVerified ? locationResult.accuracyMeters : null,
      locationWarning: warning,
    );
  }

  Future<CapturedEvidencePhoto> _buildGeoTaggedEvidence(XFile file) async {
    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      throw const CameraCaptureException(
        'Unable to read the captured photograph. Please retake the photo.',
      );
    }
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
        ? (locationResult.isLowAccuracy
            ? 'GPS accuracy is low (±${locationResult.accuracyMeters!.round()} m). Move to an open area for better pin accuracy.'
            : null)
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
