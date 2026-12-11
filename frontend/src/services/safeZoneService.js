import { supabase, supabaseAdmin } from './supabaseClient.js';
import { INITIAL_SHELTERS } from './mockData.js';

const STORAGE_CACHE_KEY = 'sahaay_safe_zones_cache';

/**
 * Normalizes a raw Supabase safe_zones database record with backward-compatible aliases
 * for existing MapView, SafeZoneList, and CitizenApp components.
 */
export const normalizeSafeZoneRecord = (raw) => {
  if (!raw) return null;

  const capacity = Number(raw.capacity ?? raw.total_capacity ?? 100);
  const occupancy = Number(raw.current_occupancy ?? raw.occupied_beds ?? 0);
  const available = Math.max(0, capacity - occupancy);

  // Normalize facilities array
  let facList = [];
  if (Array.isArray(raw.facilities)) {
    facList = raw.facilities;
  } else if (typeof raw.facilities === 'string') {
    try {
      facList = JSON.parse(raw.facilities);
    } catch {
      facList = raw.facilities.split(',').map(s => s.trim()).filter(Boolean);
    }
  }

  const hasMedical = raw.has_medical ?? facList.some(f => /medical|first aid|health|doctor/i.test(f));
  const hasFoodWater = raw.has_food_water ?? facList.some(f => /food|water|ration|kitchen|meal/i.test(f));
  const hasPower = raw.has_power_backup ?? facList.some(f => /power|generator|electricity|backup/i.test(f));

  const lat = Number(raw.latitude ?? raw.lat ?? 17.534);
  const lng = Number(raw.longitude ?? raw.long ?? 73.528);

  const contact = raw.contact_number || raw.emergency_contact || raw.contact || '+91 94220 12345';
  const talukaName = raw.taluka || 'Chiplun';
  const zoneType = raw.zone_type || raw.type || 'Emergency Shelter';
  const status = raw.status || (occupancy >= capacity ? 'Full' : 'Active');
  const priority = raw.priority || 'Medium';

  return {
    id: String(raw.id),
    name: raw.name || 'Emergency Safe Zone',
    description: raw.description || '',
    zone_type: zoneType,
    type: zoneType, // backward compatible
    address: raw.address || '',
    latitude: lat,
    longitude: lng,
    lat: lat, // backward compatible
    long: lng, // backward compatible
    capacity: capacity,
    total_capacity: capacity, // backward compatible
    current_occupancy: occupancy,
    occupied_beds: occupancy, // backward compatible
    available_beds: available, // backward compatible
    priority: priority,
    status: status,
    facilities: facList,
    has_medical: hasMedical,
    has_food_water: hasFoodWater,
    has_power_backup: hasPower,
    contact_number: contact,
    contact: contact, // backward compatible
    emergency_contact: contact, // backward compatible
    taluka: talukaName,
    talukaId: talukaName.toLowerCase(),
    elevation_meters: raw.elevation_meters || 38,
    created_by: raw.created_by || null,
    created_at: raw.created_at || new Date().toISOString(),
    updated_at: raw.updated_at || new Date().toISOString()
  };
};

/**
 * Validates Safe Zone payload before submission.
 */
export const validateSafeZonePayload = (data) => {
  const errors = [];

  if (!data.name || !data.name.trim()) {
    errors.push('Safe Zone Name is required.');
  }

  if (!data.zone_type && !data.type) {
    errors.push('Zone Type is required.');
  }

  const lat = Number(data.latitude ?? data.lat);
  const lng = Number(data.longitude ?? data.long);

  if (isNaN(lat) || isNaN(lng) || (lat === 0 && lng === 0)) {
    errors.push('Please select the Safe Zone location on the map.');
  } else {
    if (lat < -90 || lat > 90) {
      errors.push('Latitude must be between -90 and 90.');
    }
    if (lng < -180 || lng > 180) {
      errors.push('Longitude must be between -180 and 180.');
    }
  }

  const cap = Number(data.capacity ?? data.total_capacity ?? 100);
  if (isNaN(cap) || cap <= 0) {
    errors.push('Capacity must be a valid positive number.');
  }

  const occ = Number(data.current_occupancy ?? data.occupiedBeds ?? data.occupied_beds ?? 0);
  if (isNaN(occ) || occ < 0) {
    errors.push('Current occupancy cannot be negative.');
  } else if (occ > cap) {
    errors.push('Current occupancy must not exceed capacity.');
  }

  if (data.contact_number && data.contact_number.trim().length > 0) {
    const digitsOnly = data.contact_number.replace(/\D/g, '');
    if (digitsOnly.length < 6) {
      errors.push('Contact number must be at least 6 digits.');
    }
  }

  return {
    isValid: errors.length === 0,
    errors
  };
};

/**
 * Resolves the appropriate Supabase client.
 * Uses authenticated supabase client if an active session exists,
 * otherwise falls back to supabaseAdmin for administrative operations.
 */
const getClient = async () => {
  try {
    const { data: { session } } = await supabase.auth.getSession();
    if (session?.user) {
      return { client: supabase, user: session.user };
    }
  } catch (err) {
    console.warn('Auth session check note:', err);
  }
  return { client: supabaseAdmin, user: null };
};

/**
 * Fetches all Safe Zones from Supabase with optional filters.
 */
export const fetchSafeZones = async ({ taluka = '', status = '', isCitizen = false } = {}) => {
  try {
    let query = supabase
      .from('safe_zones')
      .select('*')
      .order('created_at', { ascending: false });

    // Citizens only see active or non-closed safe zones
    if (isCitizen) {
      query = query.neq('status', 'Closed').neq('status', 'CLOSED');
    }

    if (taluka && taluka.toLowerCase() !== 'all') {
      query = query.ilike('taluka', taluka);
    }

    if (status && status.toLowerCase() !== 'all') {
      query = query.ilike('status', status);
    }

    const { data, error } = await query;

    if (error) {
      // If table has not yet been created in Supabase (PGRST205)
      if (error.code === 'PGRST205' || error.message?.includes('does not exist')) {
        console.warn('Supabase safe_zones table not yet created. Using initial district shelter cache.');
        return getFallbackSafeZones(taluka, isCitizen);
      }
      throw error;
    }

    if (data && data.length > 0) {
      const normalized = data.map(normalizeSafeZoneRecord);
      try {
        localStorage.setItem(STORAGE_CACHE_KEY, JSON.stringify(normalized));
      } catch {}
      return normalized;
    }

    // If Supabase returned empty table, check cached or fallback
    return getFallbackSafeZones(taluka, isCitizen);
  } catch (err) {
    console.error('Error fetching safe zones from Supabase:', err);
    return getFallbackSafeZones(taluka, isCitizen);
  }
};

/**
 * Helper to retrieve local fallback safe zones when database is seeding or offline.
 */
const getFallbackSafeZones = (taluka = '', isCitizen = false) => {
  let list = [];
  try {
    const cached = localStorage.getItem(STORAGE_CACHE_KEY);
    if (cached) {
      list = JSON.parse(cached);
    }
  } catch {}

  if (!list || list.length === 0) {
    list = INITIAL_SHELTERS.map(normalizeSafeZoneRecord);
  }

  if (isCitizen) {
    list = list.filter(s => s.status !== 'Closed' && s.status !== 'CLOSED');
  }

  if (taluka && taluka.toLowerCase() !== 'all') {
    const tLow = taluka.toLowerCase();
    list = list.filter(s => s.taluka.toLowerCase() === tLow || s.talukaId === tLow);
  }

  return list;
};

/**
 * Creates a new Safe Zone in Supabase.
 */
export const createSafeZone = async (safeZoneData) => {
  const validation = validateSafeZonePayload(safeZoneData);
  if (!validation.isValid) {
    throw new Error(validation.errors[0]);
  }

  const { client, user } = await getClient();

  const lat = parseFloat(safeZoneData.latitude ?? safeZoneData.lat);
  const lng = parseFloat(safeZoneData.longitude ?? safeZoneData.long);
  const capacity = parseInt(safeZoneData.capacity ?? safeZoneData.total_capacity, 10) || 100;
  const occupancy = parseInt(safeZoneData.current_occupancy ?? safeZoneData.occupiedBeds ?? 0, 10) || 0;

  // Facilities list formatting
  let facilities = safeZoneData.facilities || [];
  if (typeof facilities === 'string') {
    facilities = facilities.split(',').map(f => f.trim()).filter(Boolean);
  }
  if (!Array.isArray(facilities) || facilities.length === 0) {
    facilities = ['Water', 'Food', 'Medical', 'Shelter'];
    if (safeZoneData.has_medical) facilities.push('Medical Ward');
    if (safeZoneData.has_food_water) facilities.push('Food & Water');
    if (safeZoneData.has_power_backup) facilities.push('Power Generator');
    facilities = [...new Set(facilities)];
  }

  const payload = {
    name: safeZoneData.name.trim(),
    description: (safeZoneData.description || '').trim(),
    zone_type: safeZoneData.zone_type || safeZoneData.type || 'Emergency Shelter',
    address: (safeZoneData.address || '').trim(),
    latitude: lat,
    longitude: lng,
    capacity: capacity,
    current_occupancy: occupancy,
    priority: safeZoneData.priority || 'Medium',
    status: safeZoneData.status || (occupancy >= capacity ? 'Full' : 'Active'),
    facilities: facilities,
    contact_number: safeZoneData.contact_number || safeZoneData.emergencyContact || safeZoneData.contact || '+91 94220 12345',
    taluka: safeZoneData.taluka || 'Chiplun',
    created_by: user?.id || null,
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString()
  };

  const { data, error } = await client
    .from('safe_zones')
    .insert([payload])
    .select()
    .single();

  if (error) {
    console.error('Supabase DB Insert Error for safe_zones:', error);
    // If table doesn't exist, provide clear message
    if (error.code === 'PGRST205' || error.message?.includes('does not exist')) {
      throw new Error("Supabase table 'safe_zones' is not yet created. Please run supabase_safe_zones.sql in Supabase SQL Editor.");
    }
    throw new Error(`Failed to create Safe Zone: ${error.message}`);
  }

  const normalized = normalizeSafeZoneRecord(data);

  // Update local cache
  try {
    const cached = JSON.parse(localStorage.getItem(STORAGE_CACHE_KEY) || '[]');
    cached.unshift(normalized);
    localStorage.setItem(STORAGE_CACHE_KEY, JSON.stringify(cached));
  } catch {}

  return { success: true, safeZone: normalized, message: 'Safe Zone created successfully.' };
};

/**
 * Updates an existing Safe Zone in Supabase.
 */
export const updateSafeZone = async (id, updateData) => {
  const { client } = await getClient();

  const payload = {
    updated_at: new Date().toISOString()
  };

  if (updateData.name !== undefined) payload.name = updateData.name.trim();
  if (updateData.description !== undefined) payload.description = updateData.description.trim();
  if (updateData.zone_type !== undefined) payload.zone_type = updateData.zone_type;
  if (updateData.type !== undefined) payload.zone_type = updateData.type;
  if (updateData.address !== undefined) payload.address = updateData.address.trim();
  if (updateData.taluka !== undefined) payload.taluka = updateData.taluka;

  if (updateData.latitude !== undefined || updateData.lat !== undefined) {
    payload.latitude = parseFloat(updateData.latitude ?? updateData.lat);
  }
  if (updateData.longitude !== undefined || updateData.long !== undefined) {
    payload.longitude = parseFloat(updateData.longitude ?? updateData.long);
  }

  if (updateData.capacity !== undefined || updateData.total_capacity !== undefined) {
    payload.capacity = parseInt(updateData.capacity ?? updateData.total_capacity, 10);
  }

  if (updateData.current_occupancy !== undefined || updateData.occupiedBeds !== undefined || updateData.occupied_beds !== undefined) {
    payload.current_occupancy = parseInt(updateData.current_occupancy ?? updateData.occupiedBeds ?? updateData.occupied_beds, 10);
  }

  if (updateData.priority !== undefined) payload.priority = updateData.priority;
  if (updateData.status !== undefined) payload.status = updateData.status;

  if (updateData.facilities !== undefined) {
    let fac = updateData.facilities;
    if (typeof fac === 'string') {
      fac = fac.split(',').map(s => s.trim()).filter(Boolean);
    }
    payload.facilities = fac;
  }

  if (updateData.contact_number !== undefined || updateData.emergencyContact !== undefined || updateData.contact !== undefined) {
    payload.contact_number = updateData.contact_number || updateData.emergencyContact || updateData.contact;
  }

  const { data, error } = await client
    .from('safe_zones')
    .update(payload)
    .eq('id', id)
    .select()
    .single();

  if (error) {
    console.error('Supabase DB Update Error for safe_zones:', error);
    throw new Error(`Failed to update Safe Zone: ${error.message}`);
  }

  const normalized = normalizeSafeZoneRecord(data);

  // Update local cache
  try {
    const cached = JSON.parse(localStorage.getItem(STORAGE_CACHE_KEY) || '[]');
    const idx = cached.findIndex(s => s.id === id);
    if (idx !== -1) {
      cached[idx] = normalized;
      localStorage.setItem(STORAGE_CACHE_KEY, JSON.stringify(cached));
    }
  } catch {}

  return { success: true, safeZone: normalized, message: 'Safe Zone updated successfully.' };
};

/**
 * Adjusts occupancy of a Safe Zone by a delta (+5, -5, etc.)
 */
export const updateSafeZoneOccupancy = async (id, delta, newStatus = null) => {
  const { client } = await getClient();

  // First fetch the current record
  const { data: current, error: fetchErr } = await client
    .from('safe_zones')
    .select('*')
    .eq('id', id)
    .single();

  if (fetchErr) {
    throw new Error(`Failed to fetch safe zone: ${fetchErr.message}`);
  }

  const capacity = current.capacity || 100;
  const currentOcc = current.current_occupancy || 0;
  const nextOcc = Math.max(0, Math.min(capacity, currentOcc + delta));

  let status = newStatus || current.status;
  if (!newStatus) {
    if (nextOcc >= capacity && status === 'Active') {
      status = 'Full';
    } else if (nextOcc < capacity && status === 'Full') {
      status = 'Active';
    }
  }

  const { data, error } = await client
    .from('safe_zones')
    .update({
      current_occupancy: nextOcc,
      status: status,
      updated_at: new Date().toISOString()
    })
    .eq('id', id)
    .select()
    .single();

  if (error) {
    throw new Error(`Failed to update occupancy: ${error.message}`);
  }

  return { success: true, safeZone: normalizeSafeZoneRecord(data) };
};

/**
 * Deletes a Safe Zone from Supabase.
 */
export const deleteSafeZone = async (id) => {
  const { client } = await getClient();

  const { error } = await client
    .from('safe_zones')
    .delete()
    .eq('id', id);

  if (error) {
    console.error('Supabase DB Delete Error on safe_zones:', error);
    throw new Error(`Failed to delete Safe Zone: ${error.message}`);
  }

  // Remove from local cache
  try {
    const cached = JSON.parse(localStorage.getItem(STORAGE_CACHE_KEY) || '[]');
    const filtered = cached.filter(s => s.id !== id);
    localStorage.setItem(STORAGE_CACHE_KEY, JSON.stringify(filtered));
  } catch {}

  return { success: true, message: 'Safe Zone deleted successfully.' };
};

/**
 * Subscribes to Realtime updates on safe_zones table.
 * Calls onUpdate() callback whenever an INSERT, UPDATE, or DELETE occurs.
 */
export const subscribeToSafeZones = (onUpdate) => {
  try {
    const channel = supabase
      .channel('public:safe_zones')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'safe_zones' },
        (payload) => {
          if (onUpdate && typeof onUpdate === 'function') {
            onUpdate(payload);
          }
        }
      )
      .subscribe();

    return () => {
      supabase.removeChannel(channel);
    };
  } catch (err) {
    console.warn('Realtime subscription setup notice:', err);
    return () => {};
  }
};
