enum SosTicketStatus { pending, dispatched, resolved }

/// Model representing an incoming SOS distress request for authority triage.
class SosTicket {
  const SosTicket({
    required this.id,
    required this.citizenName,
    required this.phone,
    required this.taluka,
    required this.locationNote,
    required this.emergencyType,
    required this.peopleCount,
    required this.receivedAtLabel,
    required this.status,
  });

  final String id;
  final String citizenName;
  final String phone;
  final String taluka;
  final String locationNote;
  final String emergencyType;
  final int peopleCount;
  final String receivedAtLabel;
  final SosTicketStatus status;

  SosTicket copyWith({SosTicketStatus? status}) {
    return SosTicket(
      id: id,
      citizenName: citizenName,
      phone: phone,
      taluka: taluka,
      locationNote: locationNote,
      emergencyType: emergencyType,
      peopleCount: peopleCount,
      receivedAtLabel: receivedAtLabel,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'citizenName': citizenName,
        'phone': phone,
        'taluka': taluka,
        'locationNote': locationNote,
        'emergencyType': emergencyType,
        'peopleCount': peopleCount,
        'receivedAtLabel': receivedAtLabel,
        'status': status.name,
      };

  factory SosTicket.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? 'PENDING').toString().toUpperCase();
    final status = switch (rawStatus) {
      'DISPATCHED' => SosTicketStatus.dispatched,
      'RESOLVED' => SosTicketStatus.resolved,
      _ => SosTicketStatus.pending,
    };
    return SosTicket(
      id: (json['id'] ?? '').toString(),
      citizenName:
          (json['citizenName'] ?? json['contact_name'] ?? 'Citizen').toString(),
      phone:
          (json['phone'] ?? json['contact_phone'] ?? 'Unavailable').toString(),
      taluka: (json['taluka'] ?? 'Chiplun').toString(),
      locationNote:
          (json['locationNote'] ?? json['address_description'] ?? '')
              .toString(),
      emergencyType:
          (json['emergencyType'] ?? json['water_level'] ?? 'SOS Distress')
              .toString(),
      peopleCount:
          (json['peopleCount'] as num?)?.toInt() ??
          (json['victim_count'] as num?)?.toInt() ??
          1,
      receivedAtLabel:
          (json['receivedAtLabel'] ?? json['created_at'] ?? 'Recent')
              .toString(),
      status: status,
    );
  }
}
