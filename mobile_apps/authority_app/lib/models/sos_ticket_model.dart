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
}
