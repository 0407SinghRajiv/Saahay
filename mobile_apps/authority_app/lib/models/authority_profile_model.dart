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

  Map<String, dynamic> toJson() => {
        'officerId': officerId,
        'name': name,
        'designation': designation,
        'role': role,
        'jurisdiction': jurisdiction,
        'controlRoomPhone': controlRoomPhone,
      };

  factory AuthorityProfile.fromJson(Map<String, dynamic> json) {
    return AuthorityProfile(
      officerId: (json['officerId'] ?? 'AUTH-DIST-001').toString(),
      name: (json['name'] ?? 'Authority Officer').toString(),
      designation: (json['designation'] ?? 'Disaster Management Officer').toString(),
      role: (json['role'] ?? 'DISTRICT_AUTHORITY').toString(),
      jurisdiction: (json['jurisdiction'] ?? 'All District (Ratnagiri)').toString(),
      controlRoomPhone: (json['controlRoomPhone'] ?? '1077').toString(),
    );
  }
}
