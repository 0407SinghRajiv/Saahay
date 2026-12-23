import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/camera/camera_capture_service.dart';
import '../../../../core/config/app_config.dart';
import '../../../../models/incident_report_model.dart';

/// Repository contract for citizen incident reporting & history.
abstract class IncidentRepository {
  Future<List<IncidentReport>> fetchMyIncidents({
    required String userId,
    int limit = 40,
    int offset = 0,
  });

  Future<IncidentReport> submitIncident({
    required String userId,
    required String submittedBy,
    required String category,
    required String title,
    required String description,
    required String severity,
    required String taluka,
    required String location,
    required CapturedEvidencePhoto evidencePhoto,
    String supportingInfo = '',
    String? clientRequestId,
  });

  void Function() subscribeToMyIncidents({
    required String userId,
    required void Function() onChanged,
  });
}

/// Extended incident repository contract for risk-based classification,
/// public map visibility, community confirmations, and Realtime map updates.
abstract class RiskWorkflowIncidentRepository {
  Future<IncidentReport> submitIncidentWithRisk({
    required String userId,
    required String submittedBy,
    required String category,
    required String title,
    required String description,
    required String severity,
    required String taluka,
    required String location,
    required CapturedEvidencePhoto evidencePhoto,
    String supportingInfo = '',
    String? clientRequestId,
    bool threatToSafety = false,
    bool immediatePublicAwareness = false,
  });

  Future<List<IncidentReport>> fetchPublicMapIncidents({
    String? taluka,
    int limit = 60,
  });

  Future<void> confirmIncident({
    required String incidentId,
    required String userId,
    required String voteType,
    String note = '',
  });

  void Function() subscribeToPublicMapIncidents({
    required void Function() onChanged,
  });
}

/// Supabase-backed incident repository reusing `public.incidents`,
/// `public.incident_evidence`, `public.incident_confirmations`, and bucket `incident-evidence`.
class SupabaseIncidentRepository
    implements IncidentRepository, RiskWorkflowIncidentRepository {
  SupabaseIncidentRepository({SupabaseClient? client})
      : _overrideClient = client;

  final SupabaseClient? _overrideClient;

  static const String bucketName = 'incident-evidence';
  static const List<String> criticalDisasterCategories = [
    'Flood',
    'Flash Flood',
    'Rising River Water',
    'Rising Floodwater',
    'River Overflow',
    'Residential Flooding',
    'Water Entering Residential Areas',
    'Flooding Near Bridges',
    'Severe Waterlogging',
    'Submerged Bridges',
    'Flood-Related Road Blockage',
  ];

  static const List<String> categories = [
    'Flood',
    'Rising River Water',
    'River Overflow',
    'Water Entering Residential Areas',
    'Flash Flood',
    'Flooding Near Bridges',
    'Waterlogging',
    'Road Blocked',
    'Landslide',
    'Bridge Damage',
    'Power Outage',
    'Potholes',
    'Rising Floodwater',
    'Residential Flooding',
    'Severe Waterlogging',
    'Submerged Bridges',
    'Flood-Related Road Blockage',
    'Fallen Electric Pole',
    'Broken Streetlights',
    'Minor Road Damage',
    'General Maintenance',
    'Non-Critical Obstruction',
    'Other',
  ];

  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  /// Uploads only the evidence photograph to Supabase Storage so the centralized
  /// FastAPI backend (`POST /incidents/report`) can classify and persist the report.
  Future<({String photoPath, String photoUrl, String? accessToken})>
      uploadEvidenceForBackend({
    required String userId,
    required CapturedEvidencePhoto evidencePhoto,
    String? clientRequestId,
  }) async {
    final trimmedUser = userId.trim();
    if (trimmedUser.isEmpty) {
      throw StateError('Please sign in again before uploading evidence.');
    }
    if (evidencePhoto.bytes.isEmpty) {
      throw StateError('Captured photograph is empty. Please retake the photo.');
    }
    final trimmedReqId = clientRequestId?.trim();
    final incidentId = (trimmedReqId != null && _uuidRegex.hasMatch(trimmedReqId))
        ? trimmedReqId
        : _generateUuidV4();
    final storagePath = '$trimmedUser/$incidentId/incident_photo.jpg';
    await _client.storage
        .from(bucketName)
        .uploadBinary(
          storagePath,
          evidencePhoto.bytes,
          fileOptions: FileOptions(
            contentType: evidencePhoto.mimeType,
            cacheControl: '3600',
            upsert: true,
          ),
        )
        .timeout(AppConfig.telemetryTimeout);
    final signedUrl = await _createSignedUrl(storagePath);
    String? token;
    try {
      token = _client.auth.currentSession?.accessToken;
    } catch (_) {
      token = null;
    }
    return (
      photoPath: storagePath,
      photoUrl: signedUrl,
      accessToken: token,
    );
  }

  /// Removes an orphaned evidence photograph from Supabase Storage (best-effort).
  Future<void> removeUploadedEvidence(String storagePath) async {
    final clean = storagePath.trim();
    if (clean.isEmpty) return;
    try {
      await _client.storage
          .from(bucketName)
          .remove([clean])
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Best-effort cleanup; never hide original reporting error.
    }
  }

  @override
  Future<List<IncidentReport>> fetchMyIncidents({
    required String userId,
    int limit = 40,
    int offset = 0,
  }) async {
    if (userId.trim().isEmpty) return const [];

    final safeLimit = limit.clamp(1, 100);
    final safeOffset = offset < 0 ? 0 : offset;

    final rows = await _client
        .from('incidents')
        .select('*')
        .eq('user_id', userId.trim())
        .order('created_at', ascending: false)
        .range(safeOffset, safeOffset + safeLimit - 1)
        .timeout(AppConfig.requestTimeout);

    final list = (rows as List<dynamic>).whereType<Map<String, dynamic>>().toList();
    return Future.wait(
      list.map((row) async {
        final photoPath = (row['photo_path'] ?? '').toString().trim();
        final signedUrl = await _createSignedUrl(photoPath);
        return IncidentReport.fromSupabase(row, photoSignedUrl: signedUrl);
      }),
    );
  }

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  @override
  Future<IncidentReport> submitIncident({
    required String userId,
    required String submittedBy,
    required String category,
    required String title,
    required String description,
    required String severity,
    required String taluka,
    required String location,
    required CapturedEvidencePhoto evidencePhoto,
    String supportingInfo = '',
    String? clientRequestId,
  }) {
    return submitIncidentWithRisk(
      userId: userId,
      submittedBy: submittedBy,
      category: category,
      title: title,
      description: description,
      severity: severity,
      taluka: taluka,
      location: location,
      evidencePhoto: evidencePhoto,
      supportingInfo: supportingInfo,
      clientRequestId: clientRequestId,
    );
  }

  @override
  Future<IncidentReport> submitIncidentWithRisk({
    required String userId,
    required String submittedBy,
    required String category,
    required String title,
    required String description,
    required String severity,
    required String taluka,
    required String location,
    required CapturedEvidencePhoto evidencePhoto,
    String supportingInfo = '',
    String? clientRequestId,
    bool threatToSafety = false,
    bool immediatePublicAwareness = false,
    bool allowWithoutGeoVerification = false,
    String? existingPhotoPath,
    String? existingPhotoUrl,
  }) async {
    if (userId.trim().isEmpty) {
      throw StateError('Authentication required to submit an incident.');
    }
    final lat = evidencePhoto.latitude;
    final lng = evidencePhoto.longitude;
    final hasAnyCoord = lat != null || lng != null;
    final hasValidCoords = lat != null &&
        lng != null &&
        !lat.isNaN &&
        !lng.isNaN &&
        lat.isFinite &&
        lng.isFinite &&
        !(lat == 0.0 && lng == 0.0) &&
        lat >= -90.0 &&
        lat <= 90.0 &&
        lng >= -180.0 &&
        lng <= 180.0;

    if (!allowWithoutGeoVerification) {
      if (!evidencePhoto.isGeoVerified || !hasValidCoords) {
        throw StateError(
          'Valid geo-verified GPS coordinates are required before submitting.',
        );
      }
    } else if (hasAnyCoord && !hasValidCoords) {
      throw StateError(
        'Selected coordinates are invalid. Pick a valid location on the map or continue without coordinates.',
      );
    }

    final resolvedLat = hasValidCoords ? lat : null;
    final resolvedLng = hasValidCoords ? lng : null;
    final effectiveGeoVerified = evidencePhoto.isGeoVerified && hasValidCoords;

    final trimmedReqId = clientRequestId?.trim();
    final incidentId = (trimmedReqId != null && _uuidRegex.hasMatch(trimmedReqId))
        ? trimmedReqId
        : _generateUuidV4();
    final reusePath = existingPhotoPath?.trim() ?? '';
    final storagePath = reusePath.isNotEmpty
        ? reusePath
        : '$userId/$incidentId/incident_photo.jpg';
    var uploaded = reusePath.isNotEmpty;

    try {
      if (reusePath.isEmpty) {
        await _client.storage
            .from(bucketName)
            .uploadBinary(
              storagePath,
              evidencePhoto.bytes,
              fileOptions: FileOptions(
                contentType: evidencePhoto.mimeType,
                cacheControl: '3600',
                upsert: true,
              ),
            )
            .timeout(AppConfig.telemetryTimeout);
        uploaded = true;
      }

      final capturedIso = evidencePhoto.capturedAtUtc.toUtc().toIso8601String();
      // DB BEFORE INSERT trigger evaluates risk classification rules & sets authoritative status.
      final incidentPayload = <String, dynamic>{
        'id': incidentId,
        'user_id': userId,
        'category': category,
        'title': title.trim(),
        'description': description.trim(),
        'severity': severity,
        'taluka': taluka,
        'location': location.trim(),
        'supporting_info': supportingInfo.trim(),
        'latitude': resolvedLat,
        'longitude': resolvedLng,
        'location_accuracy_meters':
            effectiveGeoVerified ? evidencePhoto.accuracyMeters : null,
        'is_geo_verified': effectiveGeoVerified,
        'photo_path': storagePath,
        'photo_captured_at': capturedIso,
        'submitted_by': submittedBy.trim().isEmpty ? 'Citizen' : submittedBy.trim(),
        'threat_to_safety': threatToSafety,
        'immediate_public_awareness': immediatePublicAwareness,
        if (trimmedReqId != null && trimmedReqId.isNotEmpty)
          'client_request_id': trimmedReqId,
      };

      Map<String, dynamic> inserted;
      try {
        inserted = await _client
            .from('incidents')
            .insert(incidentPayload)
            .select()
            .single()
            .timeout(AppConfig.requestTimeout);
      } on PostgrestException catch (pgErr) {
        if (pgErr.code == '23505') {
          // Idempotent retry: fetch existing record instead of duplicating
          final existing = await _client
              .from('incidents')
              .select()
              .eq('id', incidentId)
              .maybeSingle()
              .timeout(AppConfig.requestTimeout);
          if (existing != null) {
            final signedUrl = (existingPhotoUrl?.isNotEmpty == true)
                ? existingPhotoUrl!
                : await _createSignedUrl(storagePath);
            return IncidentReport.fromSupabase(existing, photoSignedUrl: signedUrl);
          }
        }
        rethrow;
      }

      try {
        await _client
            .from('incident_evidence')
            .insert(<String, dynamic>{
              'incident_id': incidentId,
              'user_id': userId,
              'storage_path': storagePath,
              'latitude': resolvedLat,
              'longitude': resolvedLng,
              'location_accuracy_meters':
                  effectiveGeoVerified ? evidencePhoto.accuracyMeters : null,
              'captured_at': capturedIso,
              'is_geo_verified': effectiveGeoVerified,
            })
            .timeout(AppConfig.requestTimeout);
      } on PostgrestException catch (pgErr) {
        if (pgErr.code != '23505') rethrow;
      }

      final signedUrl = (existingPhotoUrl?.isNotEmpty == true)
          ? existingPhotoUrl!
          : await _createSignedUrl(storagePath);
      return IncidentReport.fromSupabase(inserted, photoSignedUrl: signedUrl);
    } catch (err) {
      if (uploaded) {
        await removeUploadedEvidence(storagePath);
      }
      rethrow;
    }
  }

  @override
  Future<List<IncidentReport>> fetchPublicMapIncidents({
    String? taluka,
    int limit = 60,
  }) async {
    final safeLimit = limit.clamp(1, 100);
    dynamic query = _client
        .from('incidents')
        .select('*')
        .inFilter('status', const ['community_reported', 'verified', 'in_progress', 'resolved']);
    if (taluka != null && taluka.trim().isNotEmpty && taluka.trim().toLowerCase() != 'all') {
      query = query.eq('taluka', taluka.trim());
    }
    final rows = await query
        .order('created_at', ascending: false)
        .limit(safeLimit)
        .timeout(AppConfig.requestTimeout);
    final list = (rows as List<dynamic>).whereType<Map<String, dynamic>>().toList();
    return Future.wait(
      list.map((row) async {
        final photoPath = (row['photo_path'] ?? '').toString().trim();
        final signedUrl = await _createSignedUrl(photoPath);
        return IncidentReport.fromSupabase(row, photoSignedUrl: signedUrl);
      }),
    );
  }

  @override
  Future<void> confirmIncident({
    required String incidentId,
    required String userId,
    required String voteType,
    String note = '',
  }) async {
    final cleanUid = userId.trim();
    final cleanVote = voteType.trim().toLowerCase();
    if (cleanUid.isEmpty) {
      throw StateError('Authentication required to confirm an incident.');
    }
    if (!const {'confirm', 'cannot_confirm', 'inaccurate', 'worsened'}
        .contains(cleanVote)) {
      throw StateError('Invalid community response type.');
    }
    try {
      await _client
          .from('incident_confirmations')
          .upsert(
            <String, dynamic>{
              'incident_id': incidentId,
              'user_id': cleanUid,
              'vote_type': cleanVote,
              'note': note.trim(),
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            },
            onConflict: 'incident_id,user_id',
          )
          .timeout(AppConfig.requestTimeout);
    } on PostgrestException catch (pgErr) {
      final msg = pgErr.message.toLowerCase();
      if (msg.contains('original reporter') || msg.contains('own incident')) {
        throw StateError(
          'You cannot confirm or respond to your own incident report.',
        );
      }
      if (pgErr.code == '42501') {
        throw StateError(
          'Permission denied: you can only submit your own response on eligible incidents.',
        );
      }
      rethrow;
    }
  }

  /// Loads the authenticated citizen's own previous responses from Supabase.
  Future<Map<String, String>> fetchMyIncidentResponses({
    required String userId,
  }) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty) return const {};
    try {
      final rows = await _client
          .from('incident_confirmations')
          .select('incident_id, vote_type')
          .eq('user_id', cleanUid)
          .timeout(AppConfig.requestTimeout);
      final out = <String, String>{};
      for (final row in (rows as List<dynamic>).whereType<Map<String, dynamic>>()) {
        final incId = (row['incident_id'] ?? '').toString();
        final vote = (row['vote_type'] ?? '').toString().toLowerCase();
        if (incId.isNotEmpty && vote.isNotEmpty) {
          out[incId] = vote;
        }
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  /// Fetches the single source-of-truth community confirmation threshold from DB.
  Future<int> fetchCommunityConfirmThreshold() async {
    try {
      final row = await _client
          .from('incident_verification_config')
          .select('int_value')
          .eq('config_key', 'community_confirm_threshold')
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      final val = row?['int_value'];
      if (val is int && val >= 1) return val;
      if (val is num && val.toInt() >= 1) return val.toInt();
    } catch (_) {}
    return IncidentReport.defaultCommunityConfirmThreshold;
  }

  @override
  void Function() subscribeToPublicMapIncidents({
    required void Function() onChanged,
  }) {
    try {
      final channel = _client
          .channel('public:incidents:map')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'incidents',
            callback: (_) => onChanged(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'incident_confirmations',
            callback: (_) => onChanged(),
          )
          .subscribe();
      return () {
        unawaited(_client.removeChannel(channel));
      };
    } catch (_) {
      return () {};
    }
  }

  @override
  void Function() subscribeToMyIncidents({
    required String userId,
    required void Function() onChanged,
  }) {
    if (userId.trim().isEmpty) return () {};
    try {
      final channel = _client
          .channel('public:incidents:$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'incidents',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => onChanged(),
          )
          .subscribe();

      return () {
        unawaited(_client.removeChannel(channel));
      };
    } catch (_) {
      return () {};
    }
  }

  Future<String> _createSignedUrl(String storagePath) async {
    if (storagePath.isEmpty) return '';
    try {
      return await _client.storage
          .from(bucketName)
          .createSignedUrl(storagePath, 3600)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return '';
    }
  }

  static String _generateUuidV4() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }
}
