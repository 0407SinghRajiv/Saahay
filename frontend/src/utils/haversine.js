/**
 * Calculates haversine distance between two sets of lat/long coordinates in kilometers.
 */
export const haversineDistance = (lat1, lon1, lat2, lon2) => {
  const R = 6371; // Radius of Earth in kilometers
  const dLat = ((lat2 - lat1) * Math.PI) / 180;
  const dLon = ((lon2 - lon1) * Math.PI) / 180;
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos((lat1 * Math.PI) / 180) *
      Math.cos((lat2 * Math.PI) / 180) *
      Math.sin(dLon / 2) *
      Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
};

/**
 * Finds the nearest taluka object from a list based on user latitude and longitude.
 */
export const findNearestTaluka = (userLat, userLong, talukas) => {
  if (!talukas || talukas.length === 0) return null;

  let minDistance = Infinity;
  let nearest = talukas[0];

  for (const t of talukas) {
    const dist = haversineDistance(userLat, userLong, t.lat, t.long);
    if (dist < minDistance) {
      minDistance = dist;
      nearest = t;
    }
  }

  return { taluka: nearest, distanceKm: roundToOneDecimal(minDistance) };
};

const roundToOneDecimal = (val) => Math.round(val * 10) / 10;
