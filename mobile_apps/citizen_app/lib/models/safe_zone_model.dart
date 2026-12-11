/// Model representing an emergency relief shelter / safe zone.
class SafeZone {
  const SafeZone({
    required this.id,
    required this.name,
    required this.taluka,
    required this.address,
    required this.distanceKm,
    required this.elevationMeters,
    required this.totalCapacity,
    required this.occupiedBeds,
    required this.facilities,
    required this.contactNumber,
  });

  final String id;
  final String name;
  final String taluka;
  final String address;
  final double distanceKm;
  final int elevationMeters;
  final int totalCapacity;
  final int occupiedBeds;
  final List<String> facilities;
  final String contactNumber;

  int get availableBeds => (totalCapacity - occupiedBeds).clamp(0, totalCapacity);
  double get occupancyRatio =>
      totalCapacity == 0 ? 0 : (occupiedBeds / totalCapacity).clamp(0.0, 1.0);
}
