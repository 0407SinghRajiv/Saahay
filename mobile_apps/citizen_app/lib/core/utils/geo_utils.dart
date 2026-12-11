import 'dart:math' as math;

/// Metadata for each of the 9 monitored Ratnagiri District talukas,
/// matching `backend/ml_service.py` and `frontend/src/services/mockData.js`.
class TalukaCoordinate {
  const TalukaCoordinate({
    required this.id,
    required this.name,
    required this.lat,
    required this.long,
    required this.riverBasin,
  });

  final String id;
  final String name;
  final double lat;
  final double long;
  final String riverBasin;
}

/// Geographic helpers ported from `frontend/src/utils/haversine.js`
/// and `frontend/src/utils/townMap.js`.
abstract final class GeoUtils {
  static const List<TalukaCoordinate> talukas = [
    TalukaCoordinate(
      id: 'ratnagiri',
      name: 'Ratnagiri',
      lat: 16.99,
      long: 73.30,
      riverBasin: 'Bhatye / Kajali Basin',
    ),
    TalukaCoordinate(
      id: 'chiplun',
      name: 'Chiplun',
      lat: 17.53,
      long: 73.52,
      riverBasin: 'Vashishti River Basin',
    ),
    TalukaCoordinate(
      id: 'khed',
      name: 'Khed',
      lat: 17.72,
      long: 73.39,
      riverBasin: 'Jagbudi River Basin',
    ),
    TalukaCoordinate(
      id: 'sangameshwar',
      name: 'Sangameshwar',
      lat: 17.19,
      long: 73.58,
      riverBasin: 'Shastri / Sonvi Basin',
    ),
    TalukaCoordinate(
      id: 'lanja',
      name: 'Lanja',
      lat: 16.84,
      long: 73.55,
      riverBasin: 'Muchkundi Basin',
    ),
    TalukaCoordinate(
      id: 'rajapur',
      name: 'Rajapur',
      lat: 16.65,
      long: 73.51,
      riverBasin: 'Kodavali Basin',
    ),
    TalukaCoordinate(
      id: 'guhagar',
      name: 'Guhagar',
      lat: 17.48,
      long: 73.19,
      riverBasin: 'Coastal Lowlands',
    ),
    TalukaCoordinate(
      id: 'dapoli',
      name: 'Dapoli',
      lat: 17.75,
      long: 73.18,
      riverBasin: 'Jog River Basin',
    ),
    TalukaCoordinate(
      id: 'mandangad',
      name: 'Mandangad',
      lat: 17.98,
      long: 73.25,
      riverBasin: 'Savitri Estuary',
    ),
  ];

  static const Map<String, String> townToTaluka = {
    'lote': 'Khed',
    'lote midc': 'Khed',
    'dhamandevi': 'Khed',
    'songaon': 'Khed',
    'bharne': 'Khed',
    'khed': 'Khed',
    'alore': 'Khed',
    'bhelsai': 'Khed',
    'ambadas': 'Khed',
    'chirani': 'Khed',
    'ghanekhunt': 'Khed',
    'sukadwadi': 'Khed',
    'kotwali': 'Khed',
    'parshuram': 'Chiplun',
    'savarda': 'Chiplun',
    'dervan': 'Chiplun',
    'chiplun': 'Chiplun',
    'kherdi': 'Chiplun',
    'govalkot': 'Chiplun',
    'kaluste': 'Chiplun',
    'bhile': 'Chiplun',
    'sawatsada': 'Chiplun',
    'rampur': 'Chiplun',
    'ganpatipule': 'Ratnagiri',
    'malgund': 'Ratnagiri',
    'pawas': 'Ratnagiri',
    'ratnagiri': 'Ratnagiri',
    'jaigad': 'Ratnagiri',
    'hathkhamba': 'Ratnagiri',
    'mirjole': 'Ratnagiri',
    'shirgaon': 'Ratnagiri',
    'harnai': 'Dapoli',
    'anjarle': 'Dapoli',
    'dabhol': 'Dapoli',
    'dapoli': 'Dapoli',
    'murud': 'Dapoli',
    'karde': 'Dapoli',
    'burondi': 'Dapoli',
    'velneshwar': 'Guhagar',
    'hedvi': 'Guhagar',
    'guhagar': 'Guhagar',
    'palshet': 'Guhagar',
    'abloli': 'Guhagar',
    'devrukh': 'Sangameshwar',
    'sangameshwar': 'Sangameshwar',
    'makhjan': 'Sangameshwar',
    'aravali': 'Sangameshwar',
    'dingni': 'Sangameshwar',
    'lanja': 'Lanja',
    'waked': 'Lanja',
    'korle': 'Lanja',
    'veravali': 'Lanja',
    'rajapur': 'Rajapur',
    'pachal': 'Rajapur',
    'jaitapur': 'Rajapur',
    'nate': 'Rajapur',
    'mandangad': 'Mandangad',
    'bankot': 'Mandangad',
    'vesavi': 'Mandangad',
    'mhapral': 'Mandangad',
  };

  static TalukaCoordinate findTaluka(String nameOrId) {
    final q = nameOrId.trim().toLowerCase();
    for (final t in talukas) {
      if (t.id == q || t.name.toLowerCase() == q) return t;
    }
    return talukas[1]; // Chiplun default
  }

  static String? lookupTalukaByTown(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return null;
    if (townToTaluka.containsKey(q)) return townToTaluka[q];
    for (final entry in townToTaluka.entries) {
      if (q.contains(entry.key)) return entry.value;
    }
    for (final t in talukas) {
      if (q.contains(t.name.toLowerCase())) return t.name;
    }
    return null;
  }

  static double haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  static ({TalukaCoordinate taluka, double distanceKm}) findNearestTaluka(
    double lat,
    double long,
  ) {
    var nearest = talukas.first;
    var minDist = double.infinity;
    for (final t in talukas) {
      final d = haversineKm(lat, long, t.lat, t.long);
      if (d < minDist) {
        minDist = d;
        nearest = t;
      }
    }
    return (
      taluka: nearest,
      distanceKm: (minDist * 10).roundToDouble() / 10,
    );
  }

  static double _toRad(double deg) => deg * math.pi / 180.0;
}
