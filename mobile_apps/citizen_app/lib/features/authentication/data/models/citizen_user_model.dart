import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../models/citizen_profile_model.dart';

/// Authenticated SAHAAY Citizen domain user model.
class CitizenUser {
  const CitizenUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.phone,
    required this.taluka,
    required this.role,
    this.shopName = '',
    this.emailConfirmed = false,
  });

  final String id;
  final String email;
  final String fullName;
  final String phone;
  final String taluka;
  final String role;
  final String shopName;
  final bool emailConfirmed;

  /// Human-readable display label for the citizen role.
  String get roleDisplayLabel => switch (role.toLowerCase()) {
        'shopkeeper' => 'Merchant / Shopkeeper',
        'volunteer' => 'Volunteer',
        _ => 'Resident',
      };

  /// Maps to the existing [CitizenProfile] model used by Citizen App screens.
  CitizenProfile toCitizenProfile() {
    return CitizenProfile(
      id: id,
      fullName: fullName,
      phone: phone.isEmpty ? 'Not provided' : phone,
      email: email,
      role: roleDisplayLabel,
      taluka: taluka,
      emergencyContact: '112 / 1077',
    );
  }

  /// Constructs a [CitizenUser] from verified Supabase Auth user and optional
  /// `public.profiles` row, mirroring `frontend/src/services/supabaseClient.js`.
  factory CitizenUser.fromSupabase({
    required User user,
    required String verifiedRole,
    Map<String, dynamic>? dbProfile,
    String fallbackPhone = '',
  }) {
    final meta = user.userMetadata ?? const <String, dynamic>{};

    final dbName = dbProfile?['full_name']?.toString().trim();
    final metaName = meta['name']?.toString().trim();
    final resolvedName = (dbName != null && dbName.isNotEmpty)
        ? dbName
        : (metaName != null && metaName.isNotEmpty
            ? metaName
            : 'Ratnagiri Resident');

    final dbPhone = dbProfile?['phone']?.toString().trim();
    final metaPhone = meta['phone']?.toString().trim();
    final resolvedPhone = (dbPhone != null && dbPhone.isNotEmpty)
        ? dbPhone
        : (metaPhone != null && metaPhone.isNotEmpty ? metaPhone : fallbackPhone);

    final dbTaluka = dbProfile?['taluka']?.toString().trim();
    final metaTaluka = meta['taluka']?.toString().trim();
    final resolvedTaluka = (dbTaluka != null && dbTaluka.isNotEmpty)
        ? dbTaluka
        : (metaTaluka != null && metaTaluka.isNotEmpty ? metaTaluka : 'Chiplun');

    final dbShop = dbProfile?['shop_name']?.toString().trim();
    final metaShop = meta['shopName']?.toString().trim();
    final resolvedShop = (dbShop != null && dbShop.isNotEmpty)
        ? dbShop
        : (metaShop ?? '');

    return CitizenUser(
      id: user.id,
      email: user.email ?? '',
      fullName: resolvedName,
      phone: resolvedPhone,
      taluka: resolvedTaluka,
      role: verifiedRole,
      shopName: resolvedShop,
      emailConfirmed: user.emailConfirmedAt != null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'fullName': fullName,
        'phone': phone,
        'taluka': taluka,
        'role': role,
        'shopName': shopName,
        'emailConfirmed': emailConfirmed,
      };

  factory CitizenUser.fromJson(Map<String, dynamic> json) {
    return CitizenUser(
      id: (json['id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      fullName: (json['fullName'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      taluka: (json['taluka'] ?? 'Chiplun').toString(),
      role: (json['role'] ?? 'resident').toString(),
      shopName: (json['shopName'] ?? '').toString(),
      emailConfirmed: json['emailConfirmed'] == true,
    );
  }
}
