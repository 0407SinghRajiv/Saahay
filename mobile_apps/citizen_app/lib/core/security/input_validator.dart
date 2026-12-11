import '../constants/app_constants.dart';

/// Password strength breakdown used by registration UI and validation.
class PasswordStrength {
  const PasswordStrength({
    required this.score,
    required this.label,
    required this.hasMinLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasDigit,
    required this.hasSpecialChar,
  });

  /// Score from 0 (empty/very weak) to 4 (strong).
  final int score;
  final String label;
  final bool hasMinLength;
  final bool hasUppercase;
  final bool hasLowercase;
  final bool hasDigit;
  final bool hasSpecialChar;
}

/// Client-side input validation and sanitization matching SAHAAY website rules
/// and OWASP mobile input-validation guidelines.
///
/// Note: Server-side validation and parameterized Supabase queries remain the
/// primary enforcement boundary; client validation improves UX and blocks
/// obviously malformed or oversized payloads before network transmission.
abstract final class InputValidator {
  static const int maxEmailLength = 254;
  static const int maxNameLength = 80;
  static const int maxShopNameLength = 120;
  static const int maxPhoneLength = 20;
  static const int minLoginPasswordLength = 6;
  static const int minRegisterPasswordLength = 8;
  static const int maxPasswordLength = 128;

  static final RegExp _emailRegex = RegExp(
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$",
  );

  static final RegExp _indianMobileRegex = RegExp(r'^(?:\+?91)?[6-9]\d{9}$');
  static final RegExp _controlCharsRegex = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _nameAllowedRegex = RegExp(r"^[a-zA-Z\s.'-]+$");

  /// Removes ASCII control characters and trims surrounding whitespace.
  static String sanitizeText(String input) {
    return input.replaceAll(_controlCharsRegex, '').trim();
  }

  /// Normalizes a mobile number to 10-digit format when possible, or `+91...`.
  static String normalizePhoneDigits(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  /// Mirrors `normalizeAuthEmail` in `frontend/src/services/supabaseClient.js`:
  /// - Emails are trimmed & lowercased.
  /// - Mobile numbers map to `<10-digit-phone>@sahaay.citizen.in`.
  static String normalizeAuthEmail(String identifier) {
    final trimmed = sanitizeText(identifier);
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('@')) {
      return trimmed.toLowerCase();
    }
    final cleanPhone = normalizePhoneDigits(trimmed);
    return '$cleanPhone@${AppConfigPhoneDomain.domain}';
  }

  static bool isValidEmail(String value) {
    final clean = sanitizeText(value);
    if (clean.isEmpty || clean.length > maxEmailLength) return false;
    return _emailRegex.hasMatch(clean);
  }

  static bool isValidIndianMobile(String value) {
    final clean = sanitizeText(value).replaceAll(RegExp(r'[\s()-]'), '');
    if (clean.isEmpty || clean.length > maxPhoneLength) return false;
    return _indianMobileRegex.hasMatch(clean);
  }

  static String? validateEmail(String? value) {
    final clean = sanitizeText(value ?? '');
    if (clean.isEmpty) {
      return 'Email address is required.';
    }
    if (clean.length > maxEmailLength) {
      return 'Email address must not exceed $maxEmailLength characters.';
    }
    if (!isValidEmail(clean)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validateMobile(String? value) {
    final clean = sanitizeText(value ?? '');
    if (clean.isEmpty) {
      return 'Mobile number is required.';
    }
    if (clean.length > maxPhoneLength) {
      return 'Mobile number is too long.';
    }
    if (!isValidIndianMobile(clean)) {
      return 'Enter a valid 10-digit Indian mobile number (e.g. 98XXXXXXXX).';
    }
    return null;
  }

  static String? validateLoginIdentifier(String? value) {
    final clean = sanitizeText(value ?? '');
    if (clean.isEmpty) {
      return 'Email address or mobile number is required.';
    }
    if (clean.length > maxEmailLength) {
      return 'Input exceeds maximum allowed length.';
    }
    if (clean.contains('@')) {
      return validateEmail(clean);
    }
    if (!isValidIndianMobile(clean)) {
      return 'Enter a valid email address or 10-digit mobile number.';
    }
    return null;
  }

  static String? validateFullName(String? value) {
    final clean = sanitizeText(value ?? '');
    if (clean.isEmpty) {
      return 'Full name is required.';
    }
    if (clean.length < 2) {
      return 'Full name must be at least 2 characters.';
    }
    if (clean.length > maxNameLength) {
      return 'Full name must not exceed $maxNameLength characters.';
    }
    if (!_nameAllowedRegex.hasMatch(clean)) {
      return 'Full name may only contain letters, spaces, periods, hyphens, or apostrophes.';
    }
    return null;
  }

  static String? validateShopName(String? value, {required bool required}) {
    final clean = sanitizeText(value ?? '');
    if (!required && clean.isEmpty) return null;
    if (required && clean.isEmpty) {
      return 'Shop / Business name is required for merchants.';
    }
    if (clean.length < 2) {
      return 'Shop name must be at least 2 characters.';
    }
    if (clean.length > maxShopNameLength) {
      return 'Shop name must not exceed $maxShopNameLength characters.';
    }
    return null;
  }

  static String? validateTaluka(String? value) {
    final clean = sanitizeText(value ?? '');
    if (clean.isEmpty || !AppConstants.talukas.contains(clean)) {
      return 'Please select a valid Ratnagiri district taluka.';
    }
    return null;
  }

  static String? validateLoginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required.';
    }
    if (value.length > maxPasswordLength) {
      return 'Password exceeds maximum allowed length.';
    }
    if (value.length < minLoginPasswordLength) {
      return 'Password must be at least $minLoginPasswordLength characters.';
    }
    return null;
  }

  static String? validateRegistrationPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required.';
    }
    if (value.length > maxPasswordLength) {
      return 'Password must not exceed $maxPasswordLength characters.';
    }
    if (value.length < minRegisterPasswordLength) {
      return 'Password must be at least $minRegisterPasswordLength characters.';
    }
    if (!RegExp(r'[A-Z]').hasMatch(value)) {
      return 'Password must include at least one uppercase letter.';
    }
    if (!RegExp(r'[a-z]').hasMatch(value)) {
      return 'Password must include at least one lowercase letter.';
    }
    if (!RegExp(r'[0-9]').hasMatch(value)) {
      return 'Password must include at least one number.';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password.';
    }
    if (value != password) {
      return 'Passwords do not match.';
    }
    return null;
  }

  static PasswordStrength evaluatePasswordStrength(String password) {
    if (password.isEmpty) {
      return const PasswordStrength(
        score: 0,
        label: 'Enter a password',
        hasMinLength: false,
        hasUppercase: false,
        hasLowercase: false,
        hasDigit: false,
        hasSpecialChar: false,
      );
    }

    final hasMinLength = password.length >= minRegisterPasswordLength;
    final hasUppercase = RegExp(r'[A-Z]').hasMatch(password);
    final hasLowercase = RegExp(r'[a-z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    final hasSpecialChar = RegExp(r'[!@#$%^&*(),.?":{}|<>_\-+=]').hasMatch(password);

    var points = 0;
    if (hasMinLength) points++;
    if (hasUppercase && hasLowercase) points++;
    if (hasDigit) points++;
    if (hasSpecialChar || password.length >= 12) points++;

    final label = switch (points) {
      0 || 1 => 'Weak',
      2 => 'Fair',
      3 => 'Good',
      _ => 'Strong',
    };

    return PasswordStrength(
      score: points,
      label: label,
      hasMinLength: hasMinLength,
      hasUppercase: hasUppercase,
      hasLowercase: hasLowercase,
      hasDigit: hasDigit,
      hasSpecialChar: hasSpecialChar,
    );
  }
}

/// Internal constant namespace keeping domain reference clean.
abstract final class AppConfigPhoneDomain {
  static const String domain = AppConstants.citizenPhoneEmailDomain;
}
