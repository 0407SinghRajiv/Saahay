import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/app_config.dart';
import '../../../../models/lost_found_model.dart';

/// Repository contract for Lost & Found records backed by Supabase `public.lost_found`.
abstract class LostFoundRepository {
  Future<List<LostFoundEntry>> fetchReports({
    String taluka = '',
    String type = '',
    String category = '',
    String status = '',
    String search = '',
    String userId = '',
    int limit = 50,
    int offset = 0,
  });

  Future<LostFoundEntry> createReport({
    required String userId,
    required LostFoundType type,
    required String title,
    required String category,
    required String location,
    required String incidentDate,
    required String description,
    required String contactName,
    required String contactPhone,
    required String contactPreference,
    required String taluka,
    Uint8List? imageBytes,
    String? imageFileName,
    String? imageMimeType,
    String? clientRequestId,
  });

  Future<void> deleteReport({
    required String reportId,
    required String userId,
    String? imagePath,
  });

  void Function() subscribeToUpdates(void Function() onChanged);
}

/// Concrete Supabase Lost & Found repository mirroring `frontend/src/services/lostFoundService.js`.
class SupabaseLostFoundRepository implements LostFoundRepository {
  SupabaseLostFoundRepository({SupabaseClient? client})
      : _overrideClient = client;

  final SupabaseClient? _overrideClient;

  static const String bucketName = 'lost-found-images';
  static const int maxImageBytes = 5 * 1024 * 1024;
  static const Set<String> allowedMimeTypes = {
    'image/jpeg',
    'image/jpg',
    'image/png',
    'image/webp',
  };

  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  @override
  Future<List<LostFoundEntry>> fetchReports({
    String taluka = '',
    String type = '',
    String category = '',
    String status = '',
    String search = '',
    String userId = '',
    int limit = 50,
    int offset = 0,
  }) async {
    var query = _client.from('lost_found').select('*');

    if (userId.trim().isNotEmpty) {
      query = query.eq('user_id', userId.trim());
    }
    if (type.trim().isNotEmpty && type.toLowerCase() != 'all') {
      query = query.eq('type', type.trim().toUpperCase());
    }
    if (category.trim().isNotEmpty && category.toLowerCase() != 'all') {
      query = query.eq('category', category.trim());
    }
    if (status.trim().isNotEmpty && status.toLowerCase() != 'all') {
      query = query.eq('status', status.trim().toUpperCase());
    }
    if (taluka.trim().isNotEmpty && taluka.toLowerCase() != 'all') {
      query = query.ilike('taluka', taluka.trim());
    }
    if (search.trim().isNotEmpty) {
      final q = search.trim().replaceAll(',', ' ');
      query = query.or(
        'title.ilike.%$q%,description.ilike.%$q%,location.ilike.%$q%,category.ilike.%$q%',
      );
    }

    final safeLimit = limit.clamp(1, 100);
    final safeOffset = offset < 0 ? 0 : offset;

    final rows = await query
        .order('created_at', ascending: false)
        .range(safeOffset, safeOffset + safeLimit - 1)
        .timeout(AppConfig.requestTimeout);

    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(LostFoundEntry.fromSupabase)
        .toList();
  }

  @override
  Future<LostFoundEntry> createReport({
    required String userId,
    required LostFoundType type,
    required String title,
    required String category,
    required String location,
    required String incidentDate,
    required String description,
    required String contactName,
    required String contactPhone,
    required String contactPreference,
    required String taluka,
    Uint8List? imageBytes,
    String? imageFileName,
    String? imageMimeType,
    String? clientRequestId,
  }) async {
    if (userId.trim().isEmpty) {
      throw StateError('You must be signed in as a Citizen to file a report.');
    }
    if (title.trim().isEmpty) {
      throw ArgumentError('Title / Item Name is required.');
    }
    if (description.trim().isEmpty) {
      throw ArgumentError('Description is required.');
    }
    if (location.trim().isEmpty) {
      throw ArgumentError('Location is required.');
    }
    if (contactPhone.trim().isEmpty) {
      throw ArgumentError('Contact phone number is required.');
    }

    String imageUrl = '';
    String? uploadedFilePath;

    if (imageBytes != null && imageBytes.isNotEmpty) {
      final mime = (imageMimeType ?? 'image/jpeg').toLowerCase();
      if (!allowedMimeTypes.contains(mime)) {
        throw ArgumentError(
          'Invalid image format. Upload JPG, JPEG, PNG, or WebP.',
        );
      }
      if (imageBytes.length > maxImageBytes) {
        final mb = (imageBytes.length / (1024 * 1024)).toStringAsFixed(1);
        throw ArgumentError(
          'Image is too large ($mb MB). Maximum allowed size is 5 MB.',
        );
      }

      final cleanName = (imageFileName ?? 'item.jpg')
          .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')
          .toLowerCase();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final filePath = 'lost-found/$userId/${ts}_$cleanName';

      await _client.storage
          .from(bucketName)
          .uploadBinary(
            filePath,
            imageBytes,
            fileOptions: FileOptions(
              contentType: mime,
              cacheControl: '3600',
              upsert: false,
            ),
          )
          .timeout(AppConfig.telemetryTimeout);

      uploadedFilePath = filePath;
      imageUrl = _client.storage.from(bucketName).getPublicUrl(filePath);
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final payload = <String, dynamic>{
      'user_id': userId,
      'type': type == LostFoundType.lost ? 'LOST' : 'FOUND',
      'title': title.trim(),
      'description': description.trim(),
      'category': category.trim().isEmpty ? 'Other' : category.trim(),
      'location': location.trim(),
      'incident_date': incidentDate.trim().isEmpty
          ? DateTime.now().toIso8601String().split('T').first
          : incidentDate.trim(),
      'contact_name': contactName.trim(),
      'contact_phone': contactPhone.trim(),
      'contact_preference': contactPreference.trim().isEmpty
          ? 'Phone Call'
          : contactPreference.trim(),
      'image_url': imageUrl,
      'image_path': uploadedFilePath,
      'status': 'OPEN',
      'taluka': taluka.trim().isEmpty ? 'Chiplun' : taluka.trim(),
      'created_at': nowIso,
      'updated_at': nowIso,
      if (clientRequestId != null && clientRequestId.trim().isNotEmpty)
        'client_request_id': clientRequestId.trim(),
    };

    try {
      try {
        final inserted = await _client
            .from('lost_found')
            .insert(payload)
            .select()
            .single()
            .timeout(AppConfig.requestTimeout);

        return LostFoundEntry.fromSupabase(inserted);
      } on PostgrestException catch (pgErr) {
        if (pgErr.code == '23505' &&
            clientRequestId != null &&
            clientRequestId.trim().isNotEmpty) {
          final existing = await _client
              .from('lost_found')
              .select()
              .eq('user_id', userId)
              .eq('client_request_id', clientRequestId.trim())
              .maybeSingle()
              .timeout(AppConfig.requestTimeout);
          if (existing != null) {
            return LostFoundEntry.fromSupabase(existing);
          }
        }
        rethrow;
      }
    } catch (err) {
      if (uploadedFilePath != null) {
        try {
          await _client.storage.from(bucketName).remove([uploadedFilePath]);
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<void> deleteReport({
    required String reportId,
    required String userId,
    String? imagePath,
  }) async {
    if (userId.trim().isEmpty || reportId.trim().isEmpty) {
      throw ArgumentError('Report ID and user ID are required for deletion.');
    }

    await _client
        .from('lost_found')
        .delete()
        .eq('id', reportId)
        .eq('user_id', userId)
        .timeout(AppConfig.requestTimeout);

    if (imagePath != null && imagePath.trim().isNotEmpty) {
      try {
        await _client.storage.from(bucketName).remove([imagePath.trim()]);
      } catch (_) {}
    }
  }

  @override
  void Function() subscribeToUpdates(void Function() onChanged) {
    try {
      final channel = _client
          .channel('public:lost_found')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'lost_found',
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
}
