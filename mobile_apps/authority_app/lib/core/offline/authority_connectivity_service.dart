import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum AuthorityNetworkStatus { online, offline, reconnecting }

class AuthorityConnectivityService extends ChangeNotifier {
  AuthorityConnectivityService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    Future<bool> Function()? reachabilityProbe,
    DateTime Function()? clock,
    bool initialOnline = true,
  })  : _methodChannel = methodChannel ?? const MethodChannel(_methodName),
        _eventChannel = eventChannel ?? const EventChannel(_eventName),
        _reachabilityProbe = reachabilityProbe,
        _clock = clock ?? DateTime.now,
        _status = initialOnline
            ? AuthorityNetworkStatus.online
            : AuthorityNetworkStatus.offline;

  static const String _methodName = 'com.sahaay.authority/connectivity';
  static const String _eventName = 'com.sahaay.authority/connectivity_events';
  static const Duration _minProbeInterval = Duration(seconds: 20);

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final Future<bool> Function()? _reachabilityProbe;
  final DateTime Function() _clock;

  StreamSubscription<dynamic>? _subscription;
  AuthorityNetworkStatus _status;
  bool _deviceHasNetwork = true;
  DateTime? _lastProbeAt;
  bool _started = false;

  AuthorityNetworkStatus get status => _status;
  bool get isOnline => _status == AuthorityNetworkStatus.online;
  bool get isOffline => _status == AuthorityNetworkStatus.offline;
  bool get isReconnecting => _status == AuthorityNetworkStatus.reconnecting;

  final List<VoidCallback> _reconnectListeners = <VoidCallback>[];

  void addOnReconnectListener(VoidCallback listener) {
    _reconnectListeners.add(listener);
  }

  void removeOnReconnectListener(VoidCallback listener) {
    _reconnectListeners.remove(listener);
  }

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
      // Ignore in tests/desktop.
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
      // Ignore in tests/desktop.
    } catch (_) {}
  }

  void _applyDeviceNetworkChange(bool hasNetwork) {
    final prevStatus = _status;
    _deviceHasNetwork = hasNetwork;
    if (!hasNetwork) {
      _status = AuthorityNetworkStatus.offline;
      if (prevStatus != _status) notifyListeners();
      return;
    }

    if (prevStatus == AuthorityNetworkStatus.offline) {
      _status = AuthorityNetworkStatus.reconnecting;
      notifyListeners();
      unawaited(probeBackendReachability(force: true));
    } else if (prevStatus != AuthorityNetworkStatus.online) {
      _status = AuthorityNetworkStatus.online;
      notifyListeners();
      _notifyReconnectListeners();
    }
  }

  void reportNetworkSuccess() {
    final wasDisconnected = _status != AuthorityNetworkStatus.online;
    _deviceHasNetwork = true;
    _status = AuthorityNetworkStatus.online;
    if (wasDisconnected) {
      notifyListeners();
      _notifyReconnectListeners();
    }
  }

  void reportNetworkFailure() {
    if (_status == AuthorityNetworkStatus.offline) return;
    _status = _deviceHasNetwork
        ? AuthorityNetworkStatus.reconnecting
        : AuthorityNetworkStatus.offline;
    notifyListeners();
  }

  void setSimulatedOnline(bool online) {
    final prev = _status;
    _deviceHasNetwork = online;
    _status = online
        ? AuthorityNetworkStatus.online
        : AuthorityNetworkStatus.offline;
    if (prev != _status) {
      notifyListeners();
      if (online && prev != AuthorityNetworkStatus.online) {
        _notifyReconnectListeners();
      }
    }
  }

  Future<bool> probeBackendReachability({bool force = false}) async {
    if (!_deviceHasNetwork) {
      if (_status != AuthorityNetworkStatus.offline) {
        _status = AuthorityNetworkStatus.offline;
        notifyListeners();
      }
      return false;
    }

    final probe = _reachabilityProbe;
    if (probe == null) {
      reportNetworkSuccess();
      return true;
    }

    final now = _clock();
    if (!force &&
        _lastProbeAt != null &&
        now.difference(_lastProbeAt!) < _minProbeInterval) {
      return isOnline;
    }
    _lastProbeAt = now;

    if (_status == AuthorityNetworkStatus.offline) {
      _status = AuthorityNetworkStatus.reconnecting;
      notifyListeners();
    }

    final reachable = await probe();
    if (reachable) {
      reportNetworkSuccess();
    } else {
      _status = _deviceHasNetwork
          ? AuthorityNetworkStatus.reconnecting
          : AuthorityNetworkStatus.offline;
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
