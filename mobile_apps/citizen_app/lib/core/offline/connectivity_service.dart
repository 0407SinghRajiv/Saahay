import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../logging/app_logger.dart';

/// Connectivity state presented to UI banners and sync controllers.
enum NetworkStatus { online, offline, reconnecting }

/// Availability of the SAHAAY FastAPI backend, tracked separately from device
/// internet connectivity so a healthy Wi-Fi/5G connection is never confused
/// with a sleeping or temporarily unavailable backend.
enum BackendAvailability { unknown, available, waking, unavailable }

/// Tracks device internet connectivity & backend availability separately
/// without battery-draining polling.
///
/// Combines Android `ConnectivityManager.NetworkCallback` events (via
/// `EventChannel`) with passive outcomes from real backend API calls, a
/// single-flight coalesced `/health` reachability probe, and a bounded
/// exponential-backoff wake-up loop for sleeping free-tier backends (Render).
class ConnectivityService extends ChangeNotifier {
  ConnectivityService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    this._reachabilityProbe,
    DateTime Function()? clock,
    bool initialOnline = true,
    this.wakeUpBaseDelay = const Duration(seconds: 2),
    this.wakeUpMaxDelay = const Duration(seconds: 30),
    this.maxWakeUpAttempts = 6,
    this.backendFailureThreshold = 2,
    this.minProbeInterval = const Duration(seconds: 20),
  })  : _methodChannel = methodChannel ?? const MethodChannel(_methodName),
        _eventChannel = eventChannel ?? const EventChannel(_eventName),
        _clock = clock ?? DateTime.now,
        _status = initialOnline ? NetworkStatus.online : NetworkStatus.offline,
        _deviceHasNetwork = initialOnline,
        _backendAvailability = initialOnline
            ? BackendAvailability.unknown
            : BackendAvailability.unavailable;

  static const String _methodName = 'com.sahaay.citizen/connectivity';
  static const String _eventName = 'com.sahaay.citizen/connectivity_events';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final Future<bool> Function()? _reachabilityProbe;
  final DateTime Function() _clock;
  final Duration wakeUpBaseDelay;
  final Duration wakeUpMaxDelay;
  final int maxWakeUpAttempts;
  final int backendFailureThreshold;
  final Duration minProbeInterval;

  StreamSubscription<dynamic>? _subscription;
  Timer? _wakeUpTimer;
  Future<bool>? _inFlightProbe;
  int _wakeUpAttempts = 0;
  int _consecutiveBackendFailures = 0;
  bool _disposed = false;
  NetworkStatus _status;
  bool _deviceHasNetwork;
  BackendAvailability _backendAvailability;
  DateTime? _lastProbeAt;
  bool _started = false;

  NetworkStatus get status => _status;
  bool get isOnline => _status == NetworkStatus.online;
  bool get isOffline => _status == NetworkStatus.offline;
  bool get isReconnecting => _status == NetworkStatus.reconnecting;
  bool get deviceHasNetwork => _deviceHasNetwork;
  BackendAvailability get backendAvailability => _backendAvailability;
  bool get isBackendAvailable =>
      _backendAvailability == BackendAvailability.available;
  bool get isBackendWakeUpActive =>
      _wakeUpTimer != null || _inFlightProbe != null;
  int get wakeUpAttempts => _wakeUpAttempts;
  int get consecutiveBackendFailures => _consecutiveBackendFailures;

  final List<VoidCallback> _reconnectListeners = <VoidCallback>[];

  /// Registers a callback invoked whenever connectivity recovers (`offline`/`reconnecting` -> `online`).
  void addOnReconnectListener(VoidCallback listener) {
    if (!_reconnectListeners.contains(listener)) {
      _reconnectListeners.add(listener);
    }
  }

  void removeOnReconnectListener(VoidCallback listener) {
    _reconnectListeners.remove(listener);
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Starts observing OS connectivity changes (idempotent; safe in widget tests).
  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    if (kIsWeb || !Platform.isAndroid) return;

    try {
      final online = await _methodChannel.invokeMethod<bool>('isOnline');
      if (!_disposed && online != null) {
        _applyDeviceNetworkChange(online);
      }
    } on MissingPluginException {
      // Headless tests or desktop without platform channel.
    } catch (err) {
      AppLogger.warn('NET', 'connectivity_check_failed', {
        'errorType': err.runtimeType.toString(),
      });
    }

    if (_disposed) return;

    try {
      _subscription = _eventChannel.receiveBroadcastStream().listen(
        (event) {
          if (!_disposed && event is bool) {
            _applyDeviceNetworkChange(event);
          }
        },
        onError: (Object err) {
          AppLogger.warn('NET', 'connectivity_stream_error', {
            'errorType': err.runtimeType.toString(),
          });
        },
      );
    } on MissingPluginException {
      // Ignore in widget tests.
    } catch (err) {
      AppLogger.warn('NET', 'connectivity_subscribe_failed', {
        'errorType': err.runtimeType.toString(),
      });
    }
  }

  void _applyDeviceNetworkChange(bool hasNetwork) {
    if (_disposed) return;
    final prevStatus = _status;
    final prevDeviceNetwork = _deviceHasNetwork;
    _deviceHasNetwork = hasNetwork;

    if (!hasNetwork) {
      cancelWakeUpProbe();
      _status = NetworkStatus.offline;
      _backendAvailability = BackendAvailability.unavailable;
      if (prevStatus != _status || prevDeviceNetwork != hasNetwork) {
        AppLogger.info('NET', 'device_network_lost');
        _safeNotify();
      }
      return;
    }

    // Device internet is present.
    if (prevStatus == NetworkStatus.offline) {
      AppLogger.info('NET', 'device_network_restored');
      if (_reachabilityProbe == null) {
        _status = NetworkStatus.online;
        _backendAvailability = BackendAvailability.available;
        _consecutiveBackendFailures = 0;
        _safeNotify();
        _notifyReconnectListeners();
        return;
      }
      _status = NetworkStatus.online;
      _backendAvailability = BackendAvailability.waking;
      _safeNotify();
      unawaited(
        startBackgroundWakeUpProbe(
          force: true,
          enterReconnectingOnFailure: false,
        ),
      );
      return;
    }

    // Do NOT blindly flip `reconnecting` -> `online` just because Android
    // emitted another network capability update while the backend is still down.
    if (prevStatus == NetworkStatus.reconnecting &&
        _reachabilityProbe != null &&
        _inFlightProbe == null &&
        _wakeUpTimer == null) {
      unawaited(probeBackendReachability());
    }
  }

  /// Passive feedback from a real backend API request succeeding.
  void reportNetworkSuccess() {
    if (_disposed) return;
    final wasOfflineOrReconnecting = _status != NetworkStatus.online;
    final wasBackendDown = _backendAvailability == BackendAvailability.waking ||
        _backendAvailability == BackendAvailability.unavailable;
    final prevBackend = _backendAvailability;
    cancelWakeUpProbe();
    _consecutiveBackendFailures = 0;
    _deviceHasNetwork = true;
    _backendAvailability = BackendAvailability.available;
    _status = NetworkStatus.online;
    if (wasOfflineOrReconnecting || prevBackend != _backendAvailability) {
      if (wasOfflineOrReconnecting || wasBackendDown) {
        AppLogger.info('NET', 'backend_reconnected');
      }
      _safeNotify();
      if (wasOfflineOrReconnecting || wasBackendDown) {
        _notifyReconnectListeners();
      }
    }
  }

  /// Passive feedback from a real SAHAAY backend socket/timeout failure.
  ///
  /// Requires [backendFailureThreshold] consecutive failures before surfacing
  /// the global "Reconnecting to SAHAAY..." banner so a single flaky request
  /// never alarms the user or triggers a reconnection storm.
  void reportNetworkFailure({bool immediate = false}) {
    if (_disposed || _status == NetworkStatus.offline) return;
    if (!_deviceHasNetwork) {
      _status = NetworkStatus.offline;
      _backendAvailability = BackendAvailability.unavailable;
      _safeNotify();
      return;
    }

    _consecutiveBackendFailures += 1;
    final reachedThreshold =
        immediate || _consecutiveBackendFailures >= backendFailureThreshold;

    AppLogger.warn('NET', 'backend_request_failure', {
      'consecutiveFailures': _consecutiveBackendFailures,
      'threshold': backendFailureThreshold,
      'enteredReconnecting': reachedThreshold,
    });

    if (!reachedThreshold) {
      // Single hiccup: keep UI usable and silently schedule a single probe
      // if one isn't already running or cooling down.
      final now = _clock();
      final cooledDown = _lastProbeAt == null ||
          now.difference(_lastProbeAt!) >= minProbeInterval;
      if (cooledDown && _inFlightProbe == null && _reachabilityProbe != null) {
        unawaited(
          startBackgroundWakeUpProbe(enterReconnectingOnFailure: false),
        );
      }
      return;
    }

    final prevStatus = _status;
    _backendAvailability = _wakeUpAttempts >= maxWakeUpAttempts
        ? BackendAvailability.unavailable
        : BackendAvailability.waking;
    _status = NetworkStatus.reconnecting;
    _scheduleWakeUpRetry();
    if (prevStatus != _status || _consecutiveBackendFailures == backendFailureThreshold) {
      _safeNotify();
    }
  }

  /// Test/manual override for simulating connectivity transitions cleanly.
  void setSimulatedOnline(bool online) {
    if (_disposed) return;
    final prev = _status;
    _deviceHasNetwork = online;
    _status = online ? NetworkStatus.online : NetworkStatus.offline;
    _backendAvailability = online
        ? BackendAvailability.available
        : BackendAvailability.unavailable;
    _consecutiveBackendFailures = 0;
    if (!online) {
      cancelWakeUpProbe();
    }
    if (prev != _status) {
      _safeNotify();
      if (online && prev != NetworkStatus.online) {
        cancelWakeUpProbe();
        _notifyReconnectListeners();
      }
    }
  }

  /// Cancels any pending Render wake-up retry timer.
  void cancelWakeUpProbe() {
    _wakeUpTimer?.cancel();
    _wakeUpTimer = null;
    _wakeUpAttempts = 0;
  }

  /// Computes bounded exponential backoff for waking a sleeping backend.
  Duration computeWakeUpDelay(int attempt) {
    final expFactor = 1 << attempt.clamp(0, 6);
    final rawMs = wakeUpBaseDelay.inMilliseconds * expFactor;
    final cappedMs = min(wakeUpMaxDelay.inMilliseconds, rawMs);
    return Duration(milliseconds: cappedMs);
  }

  /// Fires an asynchronous non-blocking health probe to wake a sleeping backend
  /// (e.g. Render free tier). Coalesces with any active probe so duplicate
  /// simultaneous `/health` requests are never issued.
  ///
  /// When [enterReconnectingOnFailure] is `false` (used for silent startup
  /// warm-up probes), backend availability still updates to `waking`/`unavailable`
  /// with bounded exponential backoff, without interrupting citizens with a
  /// global reconnecting banner.
  Future<bool> startBackgroundWakeUpProbe({
    bool force = false,
    bool enterReconnectingOnFailure = true,
  }) {
    if (_disposed || !_deviceHasNetwork || _reachabilityProbe == null) {
      return Future<bool>.value(false);
    }
    final existing = _inFlightProbe;
    if (existing != null) {
      return existing;
    }
    if (!force && _wakeUpTimer != null) {
      return Future<bool>.value(isOnline);
    }

    _wakeUpTimer?.cancel();
    _wakeUpTimer = null;
    return _runCoalescedProbe(
      enterReconnectingOnFailure: enterReconnectingOnFailure,
    );
  }

  Future<bool> _runCoalescedProbe({
    required bool enterReconnectingOnFailure,
  }) {
    final existing = _inFlightProbe;
    if (existing != null) return existing;

    final probe = _reachabilityProbe;
    if (probe == null) return Future<bool>.value(isOnline);

    _lastProbeAt = _clock();
    late final Future<bool> tracked;
    tracked = () async {
      try {
        final reachable = await probe();
        if (_disposed) return false;
        if (reachable) {
          reportNetworkSuccess();
          return true;
        }
        _handleProbeFailure(enterReconnecting: enterReconnectingOnFailure);
        return false;
      } catch (err) {
        AppLogger.warn('NET', 'health_probe_exception', {
          'errorType': err.runtimeType.toString(),
          'attempt': _wakeUpAttempts,
        });
        if (!_disposed) {
          _handleProbeFailure(enterReconnecting: enterReconnectingOnFailure);
        }
        return false;
      } finally {
        if (identical(_inFlightProbe, tracked)) {
          _inFlightProbe = null;
        }
      }
    }();
    _inFlightProbe = tracked;
    return tracked;
  }

  void _handleProbeFailure({required bool enterReconnecting}) {
    if (_disposed) return;
    if (!_deviceHasNetwork) {
      _status = NetworkStatus.offline;
      _backendAvailability = BackendAvailability.unavailable;
      _safeNotify();
      return;
    }

    if (enterReconnecting) {
      final exhausted = _wakeUpAttempts >= maxWakeUpAttempts;
      _backendAvailability = exhausted
          ? BackendAvailability.unavailable
          : BackendAvailability.waking;
      _status = NetworkStatus.reconnecting;
      if (!exhausted) {
        _scheduleWakeUpRetry(enterReconnectingOnFailure: true);
      } else {
        AppLogger.warn('NET', 'backend_wakeup_exhausted', {
          'attempts': _wakeUpAttempts,
        });
      }
      _safeNotify();
    } else {
      final exhausted = _wakeUpAttempts >= maxWakeUpAttempts;
      final prevAvailability = _backendAvailability;
      _backendAvailability = exhausted
          ? BackendAvailability.unavailable
          : BackendAvailability.waking;
      if (!exhausted) {
        _scheduleWakeUpRetry(enterReconnectingOnFailure: false);
      } else {
        AppLogger.warn('NET', 'silent_backend_wakeup_exhausted', {
          'attempts': _wakeUpAttempts,
        });
      }
      if (prevAvailability != _backendAvailability) {
        _safeNotify();
      }
    }
  }

  void _scheduleWakeUpRetry({bool enterReconnectingOnFailure = true}) {
    if (_disposed || !_deviceHasNetwork || _reachabilityProbe == null) return;
    if (_wakeUpTimer != null) return;
    if (_wakeUpAttempts >= maxWakeUpAttempts) {
      _backendAvailability = BackendAvailability.unavailable;
      return;
    }

    final delay = computeWakeUpDelay(_wakeUpAttempts);
    _wakeUpAttempts += 1;
    AppLogger.debug('NET', 'backend_wakeup_scheduled', {
      'attempt': _wakeUpAttempts,
      'maxAttempts': maxWakeUpAttempts,
      'delayMs': delay.inMilliseconds,
      'silent': !enterReconnectingOnFailure,
    });
    _wakeUpTimer = Timer(delay, () {
      _wakeUpTimer = null;
      if (_disposed ||
          !_deviceHasNetwork ||
          _backendAvailability == BackendAvailability.available) {
        return;
      }
      unawaited(
        startBackgroundWakeUpProbe(
          force: true,
          enterReconnectingOnFailure: enterReconnectingOnFailure,
        ),
      );
    });
  }

  /// Runs a lightweight `/health` probe with cooldown and single-flight locking
  /// to avoid redundant requests and battery drain.
  Future<bool> probeBackendReachability({bool force = false}) async {
    if (_disposed) return false;
    if (!_deviceHasNetwork) {
      cancelWakeUpProbe();
      if (_status != NetworkStatus.offline) {
        _status = NetworkStatus.offline;
        _backendAvailability = BackendAvailability.unavailable;
        _safeNotify();
      }
      return false;
    }

    if (_reachabilityProbe == null) {
      final wasDisconnected = _status != NetworkStatus.online;
      _status = NetworkStatus.online;
      _backendAvailability = BackendAvailability.available;
      if (wasDisconnected) {
        _safeNotify();
        _notifyReconnectListeners();
      }
      return true;
    }

    final existing = _inFlightProbe;
    if (existing != null) {
      return existing;
    }

    final now = _clock();
    if (!force &&
        _lastProbeAt != null &&
        now.difference(_lastProbeAt!) < minProbeInterval) {
      return isOnline;
    }

    if (_status == NetworkStatus.offline) {
      _status = NetworkStatus.reconnecting;
      _backendAvailability = BackendAvailability.waking;
      _safeNotify();
    }

    return _runCoalescedProbe(enterReconnectingOnFailure: true);
  }

  void _notifyReconnectListeners() {
    if (_disposed) return;
    for (final listener in List<VoidCallback>.from(_reconnectListeners)) {
      if (_disposed) break;
      try {
        listener();
      } catch (err) {
        AppLogger.error('NET', 'reconnect_listener_error', error: err);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    cancelWakeUpProbe();
    _subscription?.cancel();
    _subscription = null;
    _reconnectListeners.clear();
    super.dispose();
  }
}
