import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_constants.dart';
import '../errors/auth_exception.dart';

/// Server-authoritative Citizen Role enforcement.
///
/// Matches the website's role model (`frontend/src/services/supabaseClient.js`
/// & `supabase_lost_found.sql` / `supabase_safe_zones.sql`):
/// - Citizen roles: `resident`, `shopkeeper`, `volunteer`
/// - Authority roles (blocked in Citizen App): `DISTRICT_AUTHORITY`,
///   `TALUKA_AUTHORITY`, `AUTHORITY`, or `is_official_authority == true`.
abstract final class RoleGuard {
  static const Set<String> allowedCitizenRoles = {
    'resident',
    'shopkeeper',
    'volunteer',
  };

  static const Set<String> blockedAuthorityRoles = {
    'district_authority',
    'taluka_authority',
    'authority',
    'admin',
    'super_admin',
  };

  /// Ensures a registration request can ONLY assign a valid citizen role.
  /// Never allows privileged or authority roles during citizen signup.
  static String sanitizeCitizenRegistrationRole(String requestedRole) {
    final normalized = requestedRole.trim().toLowerCase();
    if (AppConstants.citizenRoles.contains(normalized)) {
      return normalized;
    }
    throw const AppAuthException(
      type: AuthErrorType.unauthorizedRole,
      message: 'Selected account role is not permitted for Citizen registration.',
      statusCode: 403,
    );
  }

  /// Verifies that the authenticated server user and database profile belong
  /// strictly to a Citizen account and NOT an Authority/Official account.
  ///
  /// Returns the verified canonical citizen role (`resident`, `shopkeeper`, or
  /// `volunteer`), or throws [AppAuthException] with [AuthErrorType.unauthorizedRole].
  static String verifyCitizenAuthorization({
    required User user,
    Map<String, dynamic>? dbProfile,
  }) {
    final userMeta = user.userMetadata ?? const <String, dynamic>{};
    final appMeta = user.appMetadata;

    final isOfficialFlag =
        _isTruthy(userMeta['is_official_authority']) ||
        _isTruthy(appMeta['is_official_authority']);

    if (isOfficialFlag) {
      throw const AppAuthException(
        type: AuthErrorType.unauthorizedRole,
        message:
            'This account is registered as an Authority officer. Please sign in using the SAHAAY Authority App.',
        statusCode: 403,
      );
    }

    // Collect every server-returned role field so an authority role in ANY
    // authoritative source (app_metadata, public.profiles, user_metadata)
    // blocks access.
    final serverRoles = <String?>[
      appMeta['role']?.toString(),
      dbProfile?['role']?.toString(),
      userMeta['role']?.toString(),
    ];

    for (final raw in serverRoles) {
      if (raw == null || raw.trim().isEmpty) continue;
      final normalized = raw.trim().toLowerCase();
      if (blockedAuthorityRoles.contains(normalized) ||
          normalized.contains('authority')) {
        throw const AppAuthException(
          type: AuthErrorType.unauthorizedRole,
          message:
              'Authority accounts are not permitted in the Citizen App. Please use the SAHAAY Authority App.',
          statusCode: 403,
        );
      }
    }

    // Resolve primary citizen role from trusted server sources:
    // app_metadata -> public.profiles -> user_metadata -> default 'resident'.
    final resolved = _firstNonEmpty(serverRoles)?.toLowerCase() ?? 'resident';
    if (!allowedCitizenRoles.contains(resolved)) {
      throw const AppAuthException(
        type: AuthErrorType.unauthorizedRole,
        message:
            'Your account role is not authorized for the SAHAAY Citizen App.',
        statusCode: 403,
      );
    }

    return resolved;
  }

  static bool _isTruthy(Object? value) {
    if (value is bool) return value;
    if (value is String) return value.trim().toLowerCase() == 'true';
    return false;
  }

  static String? _firstNonEmpty(List<String?> values) {
    for (final val in values) {
      if (val != null && val.trim().isNotEmpty) {
        return val.trim();
      }
    }
    return null;
  }
}
