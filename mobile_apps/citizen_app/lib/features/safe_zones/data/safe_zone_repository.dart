import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../models/safe_zone_model.dart';

/// Repository contract for fetching and observing emergency shelters.
abstract class SafeZoneRepository {
  Future<List<SafeZone>> fetchActiveShelters({
    String? taluka,
    int limit = 100,
    int offset = 0,
  });

  /// Subscribes to realtime updates on `public.safe_zones` and returns a cleanup callback.
  void Function() subscribeToUpdates(void Function() onChanged);
}

/// Supabase-backed shelter repository reusing `public.safe_zones` from the SAHAAY website.
class SupabaseSafeZoneRepository implements SafeZoneRepository {
  SupabaseSafeZoneRepository({SupabaseClient? client})
      : _overrideClient = client;

  final SupabaseClient? _overrideClient;

  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  @override
  Future<List<SafeZone>> fetchActiveShelters({
    String? taluka,
    int limit = 100,
    int offset = 0,
  }) async {
    var query = _client
        .from('safe_zones')
        .select()
        .neq('status', 'Closed')
        .neq('status', 'CLOSED');

    if (taluka != null &&
        taluka.trim().isNotEmpty &&
        taluka.trim().toLowerCase() != 'all') {
      query = query.ilike('taluka', taluka.trim());
    }

    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;

    final rows = await query
        .order('created_at', ascending: false)
        .range(safeOffset, safeOffset + safeLimit - 1)
        .timeout(AppConfig.requestTimeout);

    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(SafeZone.fromSupabase)
        .where((z) => !z.isClosed && z.latitude != 0.0 && z.longitude != 0.0)
        .toList();
  }

  @override
  void Function() subscribeToUpdates(void Function() onChanged) {
    try {
      final channel = _client
          .channel('public:safe_zones')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'safe_zones',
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
