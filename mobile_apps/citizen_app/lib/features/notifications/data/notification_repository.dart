import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../models/citizen_notification_model.dart';

/// Repository contract for persistent taluka-based citizen notifications.
///
/// Recipients are strictly determined server-side (Supabase trigger + RLS).
/// Clients can only read and mark-read their own notification records.
abstract class CitizenNotificationRepository {
  Future<List<CitizenNotification>> fetchMyNotifications({
    required String userId,
    int limit = 50,
  });

  Future<void> markAsRead({
    required String notificationId,
    required String userId,
  });

  Future<void> registerDeviceToken({
    required String userId,
    required String fcmToken,
    required String platform,
    String? taluka,
  });

  /// Subscribes to Realtime inserts/updates for [userId].
  /// Calls [onReconnected] whenever the Realtime channel re-establishes so the
  /// caller can catch up any persisted notifications missed while disconnected.
  void Function() subscribeToMyNotifications({
    required String userId,
    required void Function(CitizenNotification? incoming) onChanged,
    void Function()? onReconnected,
  });
}

/// Supabase-backed implementation using `public.citizen_notifications` and
/// `public.citizen_device_tokens`.
class SupabaseNotificationRepository implements CitizenNotificationRepository {
  SupabaseNotificationRepository({SupabaseClient? client})
      : _overrideClient = client;

  final SupabaseClient? _overrideClient;

  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  @override
  Future<List<CitizenNotification>> fetchMyNotifications({
    required String userId,
    int limit = 50,
  }) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty) return const [];

    final safeLimit = limit.clamp(1, 100);
    final rows = await _client
        .from('citizen_notifications')
        .select('*')
        .eq('recipient_user_id', cleanUid)
        .order('created_at', ascending: false)
        .limit(safeLimit)
        .timeout(AppConfig.requestTimeout);

    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(CitizenNotification.fromJson)
        .toList();
  }

  @override
  Future<void> markAsRead({
    required String notificationId,
    required String userId,
  }) async {
    final cleanId = notificationId.trim();
    final cleanUid = userId.trim();
    if (cleanId.isEmpty || cleanUid.isEmpty) return;

    await _client
        .from('citizen_notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', cleanId)
        .eq('recipient_user_id', cleanUid)
        .timeout(AppConfig.requestTimeout);
  }

  @override
  Future<void> registerDeviceToken({
    required String userId,
    required String fcmToken,
    required String platform,
    String? taluka,
  }) async {
    final cleanUid = userId.trim();
    final cleanToken = fcmToken.trim();
    if (cleanUid.isEmpty || cleanToken.isEmpty) return;

    try {
      await _client
          .from('citizen_device_tokens')
          .upsert(
            {
              'user_id': cleanUid,
              'fcm_token': cleanToken,
              'platform': platform,
              if (taluka != null && taluka.trim().isNotEmpty)
                'taluka': taluka.trim(),
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            },
            onConflict: 'user_id,fcm_token',
          )
          .timeout(AppConfig.requestTimeout);
    } catch (err) {
      debugPrint('[Notifications] Device token registration note: $err');
    }
  }

  @override
  void Function() subscribeToMyNotifications({
    required String userId,
    required void Function(CitizenNotification? incoming) onChanged,
    void Function()? onReconnected,
  }) {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty) return () {};

    var hadInitialSubscribe = false;
    var sawDisconnect = false;

    try {
      final channel = _client
          .channel('public:citizen_notifications:$cleanUid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'citizen_notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'recipient_user_id',
              value: cleanUid,
            ),
            callback: (payload) {
              CitizenNotification? parsed;
              final rawNew = payload.newRecord;
              if (rawNew.isNotEmpty) {
                try {
                  parsed = CitizenNotification.fromJson(rawNew);
                } catch (_) {
                  parsed = null;
                }
              }
              onChanged(parsed);
            },
          )
          .subscribe((status, error) {
        if (status == RealtimeSubscribeStatus.closed ||
            status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          sawDisconnect = true;
        } else if (status == RealtimeSubscribeStatus.subscribed) {
          if (hadInitialSubscribe && sawDisconnect) {
            sawDisconnect = false;
            onReconnected?.call();
          }
          hadInitialSubscribe = true;
        }
      });

      return () {
        unawaited(_client.removeChannel(channel));
      };
    } catch (err) {
      debugPrint('[Notifications] Realtime subscription note: $err');
      return () {};
    }
  }
}
