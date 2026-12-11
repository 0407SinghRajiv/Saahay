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
}
