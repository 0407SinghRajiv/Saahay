/**
 * Comprehensive town/village to Taluka lookup dictionary for Ratnagiri District.
 */
export const TOWN_TO_TALUKA = {
  // KHED TALUKA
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

  // CHIPLUN TALUKA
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

  // RATNAGIRI TALUKA
  'ganpatipule': 'Ratnagiri',
  'malgund': 'Ratnagiri',
  'pawas': 'Ratnagiri',
  'ratnagiri': 'Ratnagiri',
  'jaigad': 'Ratnagiri',
  'hathkhamba': 'Ratnagiri',
  'mirjole': 'Ratnagiri',
  'shirgaon': 'Ratnagiri',

  // DAPOLI TALUKA
  'harnai': 'Dapoli',
  'anjarle': 'Dapoli',
  'dabhol': 'Dapoli',
  'dapoli': 'Dapoli',
  'murud': 'Dapoli',
  'karde': 'Dapoli',
  'burondi': 'Dapoli',

  // GUHAGAR TALUKA
  'velneshwar': 'Guhagar',
  'hedvi': 'Guhagar',
  'guhagar': 'Guhagar',
  'palshet': 'Guhagar',
  'abloli': 'Guhagar',

  // SANGAMESHWAR TALUKA
  'devrukh': 'Sangameshwar',
  'sangameshwar': 'Sangameshwar',
  'makhjan': 'Sangameshwar',
  'aravali': 'Sangameshwar',
  'dingni': 'Sangameshwar',

  // LANJA TALUKA
  'lanja': 'Lanja',
  'waked': 'Lanja',
  'korle': 'Lanja',
  'veravali': 'Lanja',

  // RAJAPUR TALUKA
  'rajapur': 'Rajapur',
  'pachal': 'Rajapur',
  'jaitapur': 'Rajapur',
  'nate': 'Rajapur',

  // MANDANGAD TALUKA
  'mandangad': 'Mandangad',
  'bankot': 'Mandangad',
  'vesavi': 'Mandangad',
  'mhapral': 'Mandangad'
};

/**
 * Given a town, village, or query string, returns the governing Taluka name if found.
 */
export const lookupTalukaByTown = (query) => {
  if (!query || typeof query !== 'string') return null;
  const q = query.trim().toLowerCase();

  // Direct key lookup
  if (TOWN_TO_TALUKA[q]) {
    return TOWN_TO_TALUKA[q];
  }

  // Partial substring search across known towns
  for (const [town, taluka] of Object.entries(TOWN_TO_TALUKA)) {
    if (q.includes(town) || town.includes(q)) {
      return taluka;
    }
  }

  return null;
};
