import 'dart:async';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// HTTP client wrapper enforcing HTTPS in production, strict request timeouts,
/// and sanitized connection behavior for Supabase and API traffic.
class SecureHttpClient extends http.BaseClient {
  SecureHttpClient({
    http.Client? inner,
    this.timeout = AppConfig.requestTimeout,
    this.allowInsecureLocalhost = false,
  }) : _inner = inner ?? http.Client();

  final http.Client _inner;
  final Duration timeout;
  final bool allowInsecureLocalhost;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final uri = request.url;
    final isLocalhost = uri.host == 'localhost' ||
        uri.host == '127.0.0.1' ||
        uri.host == '10.0.2.2';
    if (uri.scheme != 'https' && !(allowInsecureLocalhost && isLocalhost)) {
      throw http.ClientException(
        'Insecure HTTP requests are blocked in production.',
        uri,
      );
    }

    return _inner.send(request).timeout(
      timeout,
      onTimeout: () => throw TimeoutException(
        'Request timed out after ${timeout.inSeconds} seconds.',
        timeout,
      ),
    );
  }

  @override
  void close() {
    _inner.close();
  }
}
