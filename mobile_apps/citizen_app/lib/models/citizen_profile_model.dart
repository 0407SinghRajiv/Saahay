/// Model representing a registered citizen profile.
class CitizenProfile {
  const CitizenProfile({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.role,
    required this.taluka,
    required this.emergencyContact,
  });

  final String id;
  final String fullName;
  final String phone;
  final String email;
  final String role;
  final String taluka;
  final String emergencyContact;

  CitizenProfile copyWith({
    String? fullName,
    String? phone,
    String? email,
    String? role,
    String? taluka,
    String? emergencyContact,
  }) {
    return CitizenProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      role: role ?? this.role,
      taluka: taluka ?? this.taluka,
      emergencyContact: emergencyContact ?? this.emergencyContact,
    );
  }
}
