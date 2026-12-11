/// Model representing an authenticated disaster management authority officer.
class AuthorityProfile {
  const AuthorityProfile({
    required this.officerId,
    required this.name,
    required this.designation,
    required this.role,
    required this.jurisdiction,
    required this.controlRoomPhone,
  });

  final String officerId;
  final String name;
  final String designation;
  final String role;
  final String jurisdiction;
  final String controlRoomPhone;

  AuthorityProfile copyWith({
    String? name,
    String? role,
    String? jurisdiction,
  }) {
    return AuthorityProfile(
      officerId: officerId,
      name: name ?? this.name,
      designation: designation,
      role: role ?? this.role,
      jurisdiction: jurisdiction ?? this.jurisdiction,
      controlRoomPhone: controlRoomPhone,
    );
  }
}
