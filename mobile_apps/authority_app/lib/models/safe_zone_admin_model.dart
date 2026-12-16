/// Model representing a relief shelter managed by disaster authorities.
class SafeZoneAdmin {
  const SafeZoneAdmin({
    required this.id,
    required this.name,
    required this.taluka,
    required this.totalCapacity,
    required this.occupiedBeds,
    required this.isOperational,
    required this.inChargeName,
  });

  final String id;
  final String name;
  final String taluka;
  final int totalCapacity;
  final int occupiedBeds;
  final bool isOperational;
  final String inChargeName;

  int get availableBeds => (totalCapacity - occupiedBeds).clamp(0, totalCapacity);

  SafeZoneAdmin copyWith({int? occupiedBeds, bool? isOperational}) {
    return SafeZoneAdmin(
      id: id,
      name: name,
      taluka: taluka,
      totalCapacity: totalCapacity,
      occupiedBeds: occupiedBeds ?? this.occupiedBeds,
      isOperational: isOperational ?? this.isOperational,
      inChargeName: inChargeName,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'taluka': taluka,
        'totalCapacity': totalCapacity,
        'occupiedBeds': occupiedBeds,
        'isOperational': isOperational,
        'inChargeName': inChargeName,
      };

  factory SafeZoneAdmin.fromJson(Map<String, dynamic> json) {
    final statusRaw = (json['status'] ?? 'Active').toString().toLowerCase();
    final isOp = json['isOperational'] is bool
        ? json['isOperational'] as bool
        : (statusRaw != 'closed' && statusRaw != 'inactive');
    return SafeZoneAdmin(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Relief Shelter').toString(),
      taluka: (json['taluka'] ?? 'Chiplun').toString(),
      totalCapacity:
          (json['totalCapacity'] as num?)?.toInt() ??
          (json['total_capacity'] as num?)?.toInt() ??
          (json['capacity'] as num?)?.toInt() ??
          100,
      occupiedBeds:
          (json['occupiedBeds'] as num?)?.toInt() ??
          (json['occupied_beds'] as num?)?.toInt() ??
          (json['current_occupancy'] as num?)?.toInt() ??
          0,
      isOperational: isOp,
      inChargeName:
          (json['inChargeName'] ?? json['in_charge'] ?? json['contact'] ?? 'Officer on Duty')
              .toString(),
    );
  }
}
