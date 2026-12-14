import 'package:flutter/services.dart';

/// Abstract key-value secure vault contract for storing sensitive session tokens.
abstract class SecureKeyValueStore {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);
  Future<bool> containsKey(String key);
  Future<void> deleteAll();
}

/// Hardware-backed encrypted storage service using Android Keystore
/// AES-256-GCM via `MethodChannel('com.sahaay.citizen/secure_storage')`.
///
/// Security guarantees:
/// - Never falls back to plain-text SharedPreferences.
/// - Supports a `persistToDisk` preference ("Remember session"): when false,
///   tokens are kept only in volatile memory for the active process and any
///   persisted disk session is purged.
/// - When running in headless unit/widget tests without an Android platform
///   host (`MissingPluginException`), operates purely in volatile memory.
class SecureStorageService implements SecureKeyValueStore {
  SecureStorageService({
    MethodChannel? channel,
    this._persistToDisk = true,
  }) : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'com.sahaay.citizen/secure_storage';

  final MethodChannel _channel;
  final Map<String, String> _memoryCache = <String, String>{};
  final Set<String> _knownMissingKeys = <String>{};
  bool _persistToDisk;
  bool _platformChannelAvailable = true;

  bool get persistToDisk => _persistToDisk;

  /// Updates whether future writes are persisted in encrypted Keystore storage
  /// or retained only in memory for the current session.
  Future<void> setPersistToDisk(bool value) async {
    _persistToDisk = value;
    if (!value) {
      _knownMissingKeys.clear();
      await _deleteAllFromPlatform();
    }
  }

  @override
  Future<void> write(String key, String value) async {
    _memoryCache[key] = value;
    _knownMissingKeys.remove(key);
    if (!_persistToDisk || !_platformChannelAvailable) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('write', <String, String>{
        'key': key,
        'value': value,
      });
    } on MissingPluginException {
      _platformChannelAvailable = false;
    } on PlatformException {
      // Keep volatile session working without leaking to plain-text storage.
    }
  }

  @override
  Future<String?> read(String key) async {
    if (_memoryCache.containsKey(key)) {
      return _memoryCache[key];
    }
    if (_knownMissingKeys.contains(key)) {
      return null;
    }
    if (!_persistToDisk || !_platformChannelAvailable) {
      return null;
    }
    try {
      final value = await _channel.invokeMethod<String>('read', <String, String>{
        'key': key,
      });
      if (value != null) {
        _memoryCache[key] = value;
        _knownMissingKeys.remove(key);
      } else {
        _knownMissingKeys.add(key);
      }
      return value;
    } on MissingPluginException {
      _platformChannelAvailable = false;
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> delete(String key) async {
    _memoryCache.remove(key);
    _knownMissingKeys.add(key);
    if (!_platformChannelAvailable) return;
    try {
      await _channel.invokeMethod<void>('delete', <String, String>{'key': key});
    } on MissingPluginException {
      _platformChannelAvailable = false;
    } on PlatformException {
      // Best-effort purge.
    }
  }

  @override
  Future<bool> containsKey(String key) async {
    if (_memoryCache.containsKey(key)) return true;
    if (_knownMissingKeys.contains(key)) return false;
    if (!_persistToDisk || !_platformChannelAvailable) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'containsKey',
        <String, String>{'key': key},
      );
      final exists = result ?? false;
      if (!exists) {
        _knownMissingKeys.add(key);
      }
      return exists;
    } on MissingPluginException {
      _platformChannelAvailable = false;
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> deleteAll() async {
    _memoryCache.clear();
    _knownMissingKeys.clear();
    await _deleteAllFromPlatform();
  }

  Future<void> _deleteAllFromPlatform() async {
    if (!_platformChannelAvailable) return;
    try {
      await _channel.invokeMethod<void>('deleteAll');
    } on MissingPluginException {
      _platformChannelAvailable = false;
    } on PlatformException {
      // Best-effort purge.
    }
  }
}
