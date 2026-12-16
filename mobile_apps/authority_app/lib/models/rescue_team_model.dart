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

  Map<String, dynamic> toJson() => {
        'id': id,
        'unitName': unitName,
        'agency': agency,
        'assignedTaluka': assignedTaluka,
        'personnelCount': personnelCount,
        'boatsCount': boatsCount,
        'status': status,
      };

  factory RescueTeam.fromJson(Map<String, dynamic> json) {
    return RescueTeam(
      id: (json['id'] ?? '').toString(),
      unitName: (json['unitName'] ?? json['unit_name'] ?? json['name'] ?? 'Rescue Unit')
          .toString(),
      agency: (json['agency'] ?? 'NDRF / SDRF').toString(),
      assignedTaluka:
          (json['assignedTaluka'] ?? json['taluka'] ?? 'Chiplun').toString(),
      personnelCount:
          (json['personnelCount'] as num?)?.toInt() ??
          (json['personnel_count'] as num?)?.toInt() ??
          0,
      boatsCount:
          (json['boatsCount'] as num?)?.toInt() ??
          (json['boats_count'] as num?)?.toInt() ??
          0,
      status: (json['status'] ?? 'Standby').toString(),
    );
  }
}
