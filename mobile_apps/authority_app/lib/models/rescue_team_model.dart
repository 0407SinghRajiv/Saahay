/// Model representing a rescue unit / force asset.
class RescueTeam {
  const RescueTeam({
    required this.id,
    required this.unitName,
    required this.agency,
    required this.assignedTaluka,
    required this.personnelCount,
    required this.boatsCount,
    required this.status,
  });

  final String id;
  final String unitName;
  final String agency; // NDRF, SDRF, Coastal Police, Medical
  final String assignedTaluka;
  final int personnelCount;
  final int boatsCount;
  final String status; // Standby, Deployed, En Route

  RescueTeam copyWith({String? assignedTaluka, String? status}) {
    return RescueTeam(
      id: id,
      unitName: unitName,
      agency: agency,
      assignedTaluka: assignedTaluka ?? this.assignedTaluka,
      personnelCount: personnelCount,
      boatsCount: boatsCount,
      status: status ?? this.status,
    );
  }
}
