/// Model representing an emergency relief shelter / safe zone from `public.safe_zones`.
class SafeZone {
  const SafeZone({
    required this.id,
    required this.name,
    required this.taluka,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.totalCapacity,
    required this.occupiedBeds,
    required this.facilities,
    required this.contactNumber,
    this.description = '',
    this.zoneType = 'Emergency Shelter',
    this.priority = 'Medium',
    this.status = 'Active',
    this.elevationMeters = 38,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String taluka;
  final String address;
  final double latitude;
  final double longitude;
  final int totalCapacity;
  final int occupiedBeds;
  final List<String> facilities;
  final String contactNumber;
  final String description;
  final String zoneType;
  final String priority;
  final String status;
  final int elevationMeters;

  /// Geographical distance from the citizen's current GPS location in km.
  /// Remains `null` when GPS coordinates are unavailable (never fabricated).
  final double? distanceKm;

  int get availableBeds => (totalCapacity - occupiedBeds).clamp(0, totalCapacity);
  double get occupancyRatio =>
      totalCapacity == 0 ? 0 : (occupiedBeds / totalCapacity).clamp(0.0, 1.0);

  bool get isClosed => status.toLowerCase() == 'closed';
  bool get isFull =>
      status.toLowerCase() == 'full' || availableBeds == 0;
  bool get isTemporarilyUnavailable =>
      status.toLowerCase().contains('unavailable');

  SafeZone copyWithDistance(double? km) {
    return SafeZone(
      id: id,
      name: name,
      taluka: taluka,
      address: address,
      latitude: latitude,
      longitude: longitude,
      totalCapacity: totalCapacity,
      occupiedBeds: occupiedBeds,
      facilities: facilities,
      contactNumber: contactNumber,
      description: description,
      zoneType: zoneType,
      priority: priority,
      status: status,
      elevationMeters: elevationMeters,
      distanceKm: km,
    );
  }

  /// Parses a row from Supabase `public.safe_zones` matching `safeZoneService.js`.
  factory SafeZone.fromSupabase(Map<String, dynamic> raw) {
    final capacity = _asInt(raw['capacity'] ?? raw['total_capacity'], 100);
    final occupied =
        _asInt(raw['current_occupancy'] ?? raw['occupied_beds'], 0);
    final lat = _asDouble(raw['latitude'] ?? raw['lat'], 0.0);
    final lng = _asDouble(raw['longitude'] ?? raw['long'], 0.0);

    final rawFacilities = raw['facilities'];
    final facilities = <String>[];
    if (rawFacilities is List) {
      for (final item in rawFacilities) {
        final s = item?.toString().trim() ?? '';
        if (s.isNotEmpty) facilities.add(s);
      }
    } else if (rawFacilities is String && rawFacilities.trim().isNotEmpty) {
      for (final part in rawFacilities.split(',')) {
        final s = part.trim();
        if (s.isNotEmpty) facilities.add(s);
      }
    }

    final rawStatus = (raw['status'] ?? '').toString().trim();
    final resolvedStatus = rawStatus.isNotEmpty
        ? rawStatus
        : (occupied >= capacity ? 'Full' : 'Active');

    return SafeZone(
      id: (raw['id'] ?? '').toString(),
      name: (raw['name'] ?? 'Emergency Safe Zone').toString(),
      description: (raw['description'] ?? '').toString(),
      zoneType:
          (raw['zone_type'] ?? raw['type'] ?? 'Emergency Shelter').toString(),
      address: (raw['address'] ?? '').toString(),
      latitude: lat,
      longitude: lng,
      totalCapacity: capacity,
      occupiedBeds: occupied,
      priority: (raw['priority'] ?? 'Medium').toString(),
      status: resolvedStatus,
      facilities: facilities,
      contactNumber: (raw['contact_number'] ??
              raw['emergency_contact'] ??
              raw['contact'] ??
              '')
          .toString(),
      taluka: (raw['taluka'] ?? 'Chiplun').toString(),
      elevationMeters: _asInt(raw['elevation_meters'], 38),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'zone_type': zoneType,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'capacity': totalCapacity,
        'current_occupancy': occupiedBeds,
        'priority': priority,
        'status': status,
        'facilities': facilities,
        'contact_number': contactNumber,
        'taluka': taluka,
        'elevation_meters': elevationMeters,
      };
}

int _asInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

double _asDouble(dynamic value, double fallback) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}
