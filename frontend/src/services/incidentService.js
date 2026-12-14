import { supabase, supabaseAdmin } from './supabaseClient';

export const INCIDENT_EVIDENCE_BUCKET = 'incident-evidence';

const getClient = async () => {
  try {
    const {
      data: { session }
    } = await supabase.auth.getSession();
    if (session?.user) {
      return supabase;
    }
  } catch {
    // Fallback to admin client for Authority command desk
  }
  return supabaseAdmin || supabase;
};

const resolveEvidenceSignedUrl = async (photoPath) => {
  if (!photoPath) return '';
  if (photoPath.startsWith('http://') || photoPath.startsWith('https://')) {
    return photoPath;
  }

  const client = supabaseAdmin || supabase;
  if (!client) return '';

  try {
    const { data, error } = await client.storage
      .from(INCIDENT_EVIDENCE_BUCKET)
      .createSignedUrl(photoPath, 3600);
    if (!error && data?.signedUrl) {
      return data.signedUrl;
    }
  } catch (err) {
    console.warn('Could not generate signed URL for incident evidence:', err);
  }
  return '';
};

export const normalizeIncidentRecord = async (record) => {
  if (!record) return null;
  const photoUrl = await resolveEvidenceSignedUrl(record.photo_path);
  const talukaName = record.taluka || 'Chiplun';

  return {
    ...record,
    id: record.id,
    reference_id: record.reference_id || record.id,
    taluka: talukaName,
    talukaId: talukaName.toLowerCase(),
    title: record.title || record.category || 'Citizen Incident Report',
    description: record.description || '',
    category: record.category || 'Waterlogging',
    location: record.location || '',
    severity: record.severity || 'Moderate',
    status: record.status || 'pending_review',
    submitted_by: record.submitted_by || 'Citizen Reporter',
    photo_url: photoUrl,
    photo_path: record.photo_path || '',
    lat: record.latitude,
    long: record.longitude,
    latitude: record.latitude,
    longitude: record.longitude,
    location_accuracy_meters: record.location_accuracy_meters,
    is_geo_verified: Boolean(record.is_geo_verified),
    photo_captured_at: record.photo_captured_at,
    timestamp: record.created_at || new Date().toISOString(),
    verified_by: record.verified_by || null,
    auditRemarks: record.authority_notes || null,
    authority_notes: record.authority_notes || null
  };
};

export const fetchSupabaseIncidents = async (taluka = '') => {
  const client = supabaseAdmin || supabase;
  if (!client) {
    throw new Error('Supabase client not configured.');
  }

  let query = client
    .from('incidents')
    .select('*')
    .order('created_at', { ascending: false });

  if (taluka && taluka.toLowerCase() !== 'all') {
    query = query.ilike('taluka', taluka);
  }

  const { data, error } = await query;
  if (error) {
    throw error;
  }

  return Promise.all((data || []).map(normalizeIncidentRecord));
};

export const verifySupabaseIncident = async (
  incidentId,
  status = 'verified',
  severity = null,
  notes = '',
  verifiedBy = 'District Disaster Management Authority'
) => {
  const client = await getClient();
  if (!client) {
    throw new Error('Supabase client not configured.');
  }

  const payload = {
    status,
    verified_by: verifiedBy,
    verified_at: new Date().toISOString(),
    updated_at: new Date().toISOString()
  };

  if (severity) {
    payload.severity = severity;
  }
  if (notes !== undefined && notes !== null) {
    payload.authority_notes = notes;
  }

  let { data, error } = await client
    .from('incidents')
    .update(payload)
    .eq('id', incidentId)
    .select()
    .maybeSingle();

  if (error && supabaseAdmin && client !== supabaseAdmin) {
    const adminRes = await supabaseAdmin
      .from('incidents')
      .update(payload)
      .eq('id', incidentId)
      .select()
      .maybeSingle();
    data = adminRes.data;
    error = adminRes.error;
  }

  if (error) {
    throw error;
  }

  return {
    success: true,
    photo: data ? await normalizeIncidentRecord(data) : null
  };
};
