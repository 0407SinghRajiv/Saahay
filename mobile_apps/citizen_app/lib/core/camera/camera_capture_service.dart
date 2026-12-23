import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../logging/app_logger.dart';
import '../../services/location_service.dart';

/// Captured photograph paired with optional device GPS & UTC timestamp metadata.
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
    this.locationStatus,
    this.isManualLocation = false,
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
  final LocationStateStatus? locationStatus;
  final bool isManualLocation;

  bool get hasValidCoordinates {
    final lat = latitude;
    final lng = longitude;
    if (lat == null || lng == null) return false;
    if (lat.isNaN || lng.isNaN || !lat.isFinite || !lng.isFinite) return false;
    if (lat == 0.0 && lng == 0.0) return false;
    return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0;
  }

  /// Returns a copy carrying updated manual map pin coordinates (never marked
  /// as automatically GPS-verified).
  CapturedEvidencePhoto withManualLocation({
    required double latitude,
    required double longitude,
  }) {
    return CapturedEvidencePhoto(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
      capturedAtUtc: capturedAtUtc,
      isGeoVerified: false,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: null,
      locationWarning:
          'Location selected manually on map (not automatically GPS-verified).',
      locationStatus: null,
      isManualLocation: true,
    );
  }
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

  /// Opens the device camera and returns the validated photograph immediately
  /// without waiting for GPS, allowing callers to show the photo right away and
  /// run [refreshGeoTag] asynchronously.
  Future<CapturedEvidencePhoto?> captureIncidentPhotoWithoutLocation() =>
      captureIncidentPhoto();

  /// Picks or captures a photo for Lost & Found items (max 5 MB).
  Future<CapturedEvidencePhoto?> pickLostFoundPhoto({required bool fromCamera});

  /// Recovers a captured incident photo if Android killed the activity while
  /// the camera intent was open. Returns `null` when nothing is pending.
  Future<CapturedEvidencePhoto?> recoverLostIncidentPhoto() async => null;

  /// Re-attempts GPS lock for an already captured photo without losing it.
  Future<CapturedEvidencePhoto> refreshGeoTag(
    CapturedEvidencePhoto photo,
  ) async =>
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
    final basePhoto = await captureIncidentPhotoWithoutLocation();
    if (basePhoto == null) return null;
    return refreshGeoTag(basePhoto);
  }

  @override
  Future<CapturedEvidencePhoto?> captureIncidentPhotoWithoutLocation() async {
    // Strictly use device camera for verified incident evidence (never gallery).
    final file = await _pickCameraFile();
    if (file == null) return null;
    return _readValidatedPhoto(file);
  }

  Future<XFile?> _pickCameraFile() async {
    try {
      return await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        imageQuality: 75,
        maxWidth: 1600,
        maxHeight: 1600,
      );
    } on PlatformException catch (err) {
      final code = err.code.toLowerCase();
      AppLogger.warn('CAM', 'camera_platform_exception', {'code': err.code});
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
      if (code.contains('already_active')) {
        throw const CameraCaptureException(
          'Camera is already open. Please wait a moment and retry.',
        );
      }
      throw CameraCaptureException(
        err.message?.trim().isNotEmpty == true
            ? err.message!.trim()
            : 'Unable to open camera right now. Check camera permissions.',
      );
    } catch (err, st) {
      AppLogger.error('CAM', 'camera_open_failed', error: err, stackTrace: st);
      throw const CameraCaptureException(
        'Unable to open camera right now. Check camera permissions.',
      );
    }
  }

  @override
  Future<CapturedEvidencePhoto?> recoverLostIncidentPhoto() async {
    try {
      final LostDataResponse response = await _picker.retrieveLostData();
      if (response.isEmpty || response.file == null) return null;
      AppLogger.info('CAM', 'recovered_lost_camera_photo');
      return await _readValidatedPhoto(response.file!);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (err) {
      AppLogger.warn('CAM', 'recover_lost_data_platform_error', {
        'code': err.code,
      });
      return null;
    } catch (err) {
      AppLogger.warn('CAM', 'recover_lost_data_failed', {
        'errorType': err.runtimeType.toString(),
      });
      return null;
    }
  }

  @override
  Future<CapturedEvidencePhoto> refreshGeoTag(
    CapturedEvidencePhoto photo,
  ) async {
    LocationFetchResult locationResult;
    try {
      locationResult = await _locationService.resolveCurrentPosition(
        requestPermissionIfNeeded: true,
        highAccuracy: true,
      );
    } catch (err, st) {
      AppLogger.error('GPS', 'geotag_lookup_crashed', error: err, stackTrace: st);
      locationResult = const LocationFetchResult(
        status: LocationStateStatus.error,
        errorMessage:
            'Unable to capture GPS location automatically. You can retry, pick on the map, or continue without GPS.',
      );
    }

    final isGeoVerified = locationResult.hasCoordinates;
    final warning = isGeoVerified
        ? (locationResult.isLowAccuracy
            ? 'GPS accuracy is low (±${locationResult.accuracyMeters!.round()} m). Move to an open area for better pin accuracy.'
            : null)
        : (locationResult.errorMessage ??
            'Location could not be captured automatically. Photo is preserved.');

    AppLogger.info('CAM', 'geotag_result', {
      'verified': isGeoVerified,
      'status': locationResult.status.name,
      'lowAccuracy': locationResult.isLowAccuracy,
    });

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
      locationStatus: locationResult.status,
      isManualLocation: false,
    );
  }

  Future<CapturedEvidencePhoto> _readValidatedPhoto(XFile file) async {
    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (err, st) {
      AppLogger.error('CAM', 'photo_read_failed', error: err, stackTrace: st);
      throw const CameraCaptureException(
        'Unable to read the captured photograph. Please retake the photo.',
      );
    }
    if (bytes.isEmpty) {
      AppLogger.warn('CAM', 'photo_empty');
      throw const CameraCaptureException('Captured photograph is empty.');
    }
    if (bytes.length > maxImageBytes) {
      final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
      AppLogger.warn('CAM', 'photo_too_large', {'sizeBytes': bytes.length});
      throw CameraCaptureException(
        'Photograph is too large ($sizeMb MB). Maximum allowed size is 5 MB.',
      );
    }

    return CapturedEvidencePhoto(
      bytes: bytes,
      fileName: 'incident_photo.jpg',
      mimeType: _resolveMimeType(file.name),
      capturedAtUtc: DateTime.now().toUtc(),
      isGeoVerified: false,
    );
  }

  @override
  Future<CapturedEvidencePhoto?> pickLostFoundPhoto({
    required bool fromCamera,
  }) async {
    XFile? file;
    try {
      file = await _picker.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 75,
        maxWidth: 1600,
        maxHeight: 1600,
      );
    } on PlatformException catch (err) {
      AppLogger.warn('CAM', 'lost_found_pick_platform_error', {
        'code': err.code,
        'fromCamera': fromCamera,
      });
      throw CameraCaptureException(
        err.message?.trim().isNotEmpty == true
            ? err.message!.trim()
            : 'Unable to access ${fromCamera ? 'camera' : 'photo library'}. Check permissions and retry.',
      );
    } catch (err, st) {
      AppLogger.error('CAM', 'lost_found_pick_failed', error: err, stackTrace: st);
      throw CameraCaptureException(
        'Unable to access ${fromCamera ? 'camera' : 'photo library'} right now.',
      );
    }

    if (file == null) return null;

    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (err, st) {
      AppLogger.error('CAM', 'lost_found_read_failed', error: err, stackTrace: st);
      throw const CameraCaptureException(
        'Unable to read the selected image. Please try another photo.',
      );
    }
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
