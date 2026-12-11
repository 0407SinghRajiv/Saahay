import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Typed authentication and authorization error codes.
enum AuthErrorType {
  invalidCredentials,
  emailNotVerified,
  emailAlreadyExists,
  weakPassword,
  validationError,
  unauthorizedRole,
  sessionExpired,
  rateLimited,
  networkError,
  timeout,
  serverError,
  configurationError,
  unknown,
}

/// Safe, sanitized application exception for authentication flows.
///
/// Never exposes raw SQL statements, internal database schemas, stack traces,
/// or secret tokens in user-facing messages.
class AppAuthException implements Exception {
  const AppAuthException({
    required this.type,
    required this.message,
    this.statusCode,
  });

  final AuthErrorType type;
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Maps Supabase, HTTP, and network errors into safe user-facing messages.
abstract final class AuthErrorMapper {
  /// Returns true when [error] represents a temporary connectivity / timeout
  /// issue rather than a server-confirmed invalid/revoked session.
  static bool isNetworkOrTimeout(Object error) {
    final mapped = fromError(error);
    return mapped.type == AuthErrorType.networkError ||
        mapped.type == AuthErrorType.timeout;
  }

  /// Returns true ONLY when the backend explicitly rejected the token, session,
  /// or user authorization (e.g., revoked refresh token, banned user, or
  /// non-citizen role). Temporary network/5xx errors return false.
  static bool isGenuineSessionInvalidation(Object error) {
    if (error is AppAuthException) {
      return error.type == AuthErrorType.sessionExpired ||
          error.type == AuthErrorType.unauthorizedRole;
    }
    if (error is AuthRetryableFetchException) {
      return false;
    }
    if (error is AuthApiException) {
      final status = int.tryParse(error.statusCode ?? '');
      final code = (error.code ?? '').toLowerCase();
      if (code == 'refresh_token_not_found' ||
          code == 'invalid_grant' ||
          code == 'session_not_found' ||
          code == 'session_expired' ||
          code == 'user_not_found' ||
          code == 'user_banned' ||
          code == 'bad_jwt') {
        return true;
      }
      if (status == 400 || status == 401 || status == 403 || status == 404) {
        return true;
      }
      return false;
    }
    if (error is AuthSessionMissingException) {
      return true;
    }
    final mapped = fromError(error);
    return mapped.type == AuthErrorType.sessionExpired ||
        mapped.type == AuthErrorType.unauthorizedRole;
  }

  static AppAuthException fromError(Object error) {
    if (error is AppAuthException) return error;

    if (error is TimeoutException) {
      return const AppAuthException(
        type: AuthErrorType.timeout,
        message: 'Connection timed out. Check your internet and try again.',
        statusCode: 504,
      );
    }

    if (error is SocketException ||
        error is HandshakeException ||
        error is http.ClientException) {
      return const AppAuthException(
        type: AuthErrorType.networkError,
        message: 'No internet connection. Check your network and try again.',
      );
    }

    if (error is AuthRetryableFetchException) {
      final lower = error.message.toLowerCase();
      if (lower.contains('timeout')) {
        return const AppAuthException(
          type: AuthErrorType.timeout,
          message: 'Connection timed out. Check your internet and try again.',
          statusCode: 504,
        );
      }
      return const AppAuthException(
        type: AuthErrorType.networkError,
        message: 'No internet connection. Check your network and try again.',
      );
    }

    if (error is AuthException) {
      return _fromSupabaseAuthException(error);
    }

    if (error is PostgrestException) {
      return _fromPostgrestException(error);
    }

    return const AppAuthException(
      type: AuthErrorType.unknown,
      message: 'Authentication failed. Please try again.',
    );
  }

  static AppAuthException _fromSupabaseAuthException(AuthException error) {
    final status = int.tryParse(error.statusCode ?? '');
    final lower = error.message.toLowerCase();
    final code = (error.code ?? '').toLowerCase();

    if (code == 'invalid_credentials' ||
        lower.contains('invalid login credentials') ||
        lower.contains('invalid email or password')) {
      return AppAuthException(
        type: AuthErrorType.invalidCredentials,
        message: 'Incorrect email, mobile number, or password.',
        statusCode: status ?? 400,
      );
    }

    if (code == 'email_not_confirmed' ||
        lower.contains('email not confirmed') ||
        lower.contains('not confirmed')) {
      return AppAuthException(
        type: AuthErrorType.emailNotVerified,
        message: 'Please verify your email address before signing in.',
        statusCode: status ?? 400,
      );
    }

    if (code == 'user_already_exists' ||
        code == 'email_exists' ||
        lower.contains('user already registered') ||
        lower.contains('already been registered') ||
        lower.contains('already exists')) {
      return AppAuthException(
        type: AuthErrorType.emailAlreadyExists,
        message: 'An account with this email already exists. Sign in instead.',
        statusCode: status ?? 422,
      );
    }

    if (code == 'weak_password' ||
        lower.contains('password should be') ||
        lower.contains('weak password')) {
      return AppAuthException(
        type: AuthErrorType.weakPassword,
        message: 'Password must be at least 6 characters.',
        statusCode: status ?? 422,
      );
    }

    if (code == 'refresh_token_not_found' ||
        code == 'invalid_grant' ||
        code == 'session_not_found' ||
        code == 'session_expired' ||
        code == 'user_not_found' ||
        code == 'user_banned' ||
        code == 'bad_jwt' ||
        lower.contains('refresh_token_not_found') ||
        lower.contains('invalid refresh token') ||
        lower.contains('jwt expired') ||
        lower.contains('session_not_found') ||
        status == 401) {
      return AppAuthException(
        type: AuthErrorType.sessionExpired,
        message: 'Your session has expired. Please sign in again.',
        statusCode: status ?? 401,
      );
    }

    if (status == 429 ||
        code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit' ||
        lower.contains('rate limit') ||
        lower.contains('too many requests')) {
      return AppAuthException(
        type: AuthErrorType.rateLimited,
        message: 'Too many attempts. Please wait a moment and try again.',
        statusCode: 429,
      );
    }

    if (status == 403) {
      return const AppAuthException(
        type: AuthErrorType.unauthorizedRole,
        message: 'Access denied for the Citizen App.',
        statusCode: 403,
      );
    }

    if (status == 404) {
      return const AppAuthException(
        type: AuthErrorType.unknown,
        message: 'Account record not found.',
        statusCode: 404,
      );
    }

    if (status == 422 || status == 400) {
      return AppAuthException(
        type: AuthErrorType.validationError,
        message: 'Please check your entered details and try again.',
        statusCode: status,
      );
    }

    if (status != null && status >= 500) {
      return AppAuthException(
        type: AuthErrorType.serverError,
        message: 'Service temporarily unavailable. Please try again shortly.',
        statusCode: status,
      );
    }

    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('timeout') ||
        lower.contains('clientexception') ||
        lower.contains('network')) {
      return const AppAuthException(
        type: AuthErrorType.networkError,
        message: 'No internet connection. Check your network and try again.',
      );
    }

    return AppAuthException(
      type: AuthErrorType.unknown,
      message: 'Authentication failed. Please try again.',
      statusCode: status,
    );
  }

  static AppAuthException _fromPostgrestException(PostgrestException error) {
    final status = int.tryParse(error.code ?? '');
    if (status == 401) {
      return const AppAuthException(
        type: AuthErrorType.sessionExpired,
        message: 'Your session has expired. Please sign in again.',
        statusCode: 401,
      );
    }
    if (status == 403) {
      return const AppAuthException(
        type: AuthErrorType.unauthorizedRole,
        message: 'Access denied for this profile.',
        statusCode: 403,
      );
    }
    return const AppAuthException(
      type: AuthErrorType.serverError,
      message: 'Unable to sync profile right now. Please try again.',
    );
  }
}
