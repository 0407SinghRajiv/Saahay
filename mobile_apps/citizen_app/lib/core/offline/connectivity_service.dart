import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Connectivity state presented to UI banners and sync controllers.
enum NetworkStatus { online, offline, reconnecting }

/// Tracks device & backend network connectivity without battery-draining polling.
///
/// Combines Android `ConnectivityManager.NetworkCallback` events (via
/// `EventChannel`) with passive outcomes from real API calls and an optional
/// throttled `/health` reachability check.
class ConnectivityService extends ChangeNotifier {
  ConnectivityService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    Future<bool> Function()? reachabilityProbe,
    DateTime Function()? clock,
    bool initialOnline = true,
  })  : _methodChannel = methodChannel ?? const MethodChannel(_methodName),
        _eventChannel = eventChannel ?? const EventChannel(_eventName),
        _reachabilityProbe = reachabilityProbe,
        _clock = clock ?? DateTime.now,
        _status = initialOnline ? NetworkStatus.online : NetworkStatus.offline;

  static const String _methodName = 'com.sahaay.citizen/connectivity';
  static const String _eventName = 'com.sahaay.citizen/connectivity_events';
  static const Duration _minProbeInterval = Duration(seconds: 20);

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final Future<bool> Function()? _reachabilityProbe;
  final DateTime Function() _clock;

  StreamSubscription<dynamic>? _subscription;
  NetworkStatus _status;
  bool _deviceHasNetwork = true;
  DateTime? _lastProbeAt;
  bool _started = false;

  NetworkStatus get status => _status;
  bool get isOnline => _status == NetworkStatus.online;
  bool get isOffline => _status == NetworkStatus.offline;
  bool get isReconnecting => _status == NetworkStatus.reconnecting;
  bool get deviceHasNetwork => _deviceHasNetwork;

  final List<VoidCallback> _reconnectListeners = <VoidCallback>[];

  /// Registers a callback invoked whenever connectivity recovers (`offline`/`reconnecting` -> `online`).
  void addOnReconnectListener(VoidCallback listener) {
    _reconnectListeners.add(listener);
  }

  void removeOnReconnectListener(VoidCallback listener) {
    _reconnectListeners.remove(listener);
  }

  /// Starts observing OS connectivity changes (idempotent; safe in widget tests).
  Future<void> start() async {
    if (_started) return;
    _started = true;
    if (kIsWeb || !Platform.isAndroid) return;

    try {
      final online = await _methodChannel.invokeMethod<bool>('isOnline');
      if (online != null) {
        _applyDeviceNetworkChange(online);
      }
    } on MissingPluginException {
      // Headless tests or desktop without platform channel.
    } catch (_) {}

    try {
      _subscription = _eventChannel.receiveBroadcastStream().listen(
        (event) {
          if (event is bool) {
            _applyDeviceNetworkChange(event);
          }
        },
        onError: (_) {},
      );
    } on MissingPluginException {
      // Ignore in widget tests.
    } catch (_) {}
  }

  void _applyDeviceNetworkChange(bool hasNetwork) {
    final prevStatus = _status;
    _deviceHasNetwork = hasNetwork;
    if (!hasNetwork) {
      _status = NetworkStatus.offline;
      if (prevStatus != _status) notifyListeners();
      return;
    }

    if (prevStatus == NetworkStatus.offline) {
      _status = NetworkStatus.reconnecting;
      notifyListeners();
      unawaited(probeBackendReachability(force: true));
    } else if (prevStatus != NetworkStatus.online) {
      _status = NetworkStatus.online;
      notifyListeners();
      _notifyReconnectListeners();
    }
  }

  /// Passive feedback from a real API or Supabase request succeeding.
  void reportNetworkSuccess() {
    final wasOfflineOrReconnecting = _status != NetworkStatus.online;
    _deviceHasNetwork = true;
    _status = NetworkStatus.online;
    if (wasOfflineOrReconnecting) {
      notifyListeners();
      _notifyReconnectListeners();
    }
  }

  /// Passive feedback from a real API or Supabase socket/timeout failure.
  void reportNetworkFailure() {
    if (_status == NetworkStatus.offline) return;
    _status = _deviceHasNetwork
        ? NetworkStatus.reconnecting
        : NetworkStatus.offline;
    notifyListeners();
  }

  /// Test/manual override for simulating connectivity transitions cleanly.
  void setSimulatedOnline(bool online) {
    final prev = _status;
    _deviceHasNetwork = online;
    _status = online ? NetworkStatus.online : NetworkStatus.offline;
    if (prev != _status) {
      notifyListeners();
      if (online && prev != NetworkStatus.online) {
        _notifyReconnectListeners();
      }
    }
  }

  /// Runs a lightweight `/health` probe with cooldown to avoid battery drain.
  Future<bool> probeBackendReachability({bool force = false}) async {
    if (!_deviceHasNetwork) {
      if (_status != NetworkStatus.offline) {
        _status = NetworkStatus.offline;
        notifyListeners();
      }
      return false;
    }

    final probe = _reachabilityProbe;
    if (probe == null) {
      final wasDisconnected = _status != NetworkStatus.online;
      _status = NetworkStatus.online;
      if (wasDisconnected) {
        notifyListeners();
        _notifyReconnectListeners();
      }
      return true;
    }

    final now = _clock();
    if (!force &&
        _lastProbeAt != null &&
        now.difference(_lastProbeAt!) < _minProbeInterval) {
      return isOnline;
    }
    _lastProbeAt = now;

    if (_status == NetworkStatus.offline) {
      _status = NetworkStatus.reconnecting;
      notifyListeners();
    }

    final reachable = await probe();
    if (reachable) {
      reportNetworkSuccess();
    } else {
      _status = _deviceHasNetwork
          ? NetworkStatus.reconnecting
          : NetworkStatus.offline;
      notifyListeners();
    }
    return reachable;
  }

  void _notifyReconnectListeners() {
    for (final listener in List<VoidCallback>.from(_reconnectListeners)) {
      listener();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _reconnectListeners.clear();
    super.dispose();
  }
}
