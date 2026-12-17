import { supabase, supabaseAdmin } from './supabaseClient';

export const INCIDENT_EVIDENCE_BUCKET = 'incident-evidence';

export const uploadIncidentEvidencePhoto = async (file, userId = 'web-citizen') => {
  if (!file) return { photoPath: '', photoUrl: '' };
  const client = supabaseAdmin || supabase;
  if (!client) return { photoPath: '', photoUrl: '' };

  try {
    const extRaw = String(file.name || '').split('.').pop()?.toLowerCase() || 'jpg';
    const ext = ['png', 'jpeg', 'jpg', 'webp'].includes(extRaw) ? extRaw : 'jpg';
    const safeUid = String(userId || 'anon').replace(/[^a-zA-Z0-9_-]/g, '_');
    const storagePath = `citizen/${safeUid}/${Date.now()}_${Math.random().toString(36).slice(2, 8)}.${ext}`;
    const { error } = await client.storage
      .from(INCIDENT_EVIDENCE_BUCKET)
      .upload(storagePath, file, {
        cacheControl: '3600',
        upsert: false,
        contentType: file.type || `image/${ext === 'jpg' ? 'jpeg' : ext}`
      });
    if (error) {
      console.warn('Supabase incident photo upload warning:', error.message);
      return { photoPath: '', photoUrl: '' };
    }
    const { data: pub } = client.storage.from(INCIDENT_EVIDENCE_BUCKET).getPublicUrl(storagePath);
    return {
      photoPath: storagePath,
      photoUrl: pub?.publicUrl || (await resolveEvidenceSignedUrl(storagePath)) || ''
    };
  } catch (err) {
    console.warn('Incident evidence upload exception:', err);
    return { photoPath: '', photoUrl: '' };
  }
};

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

  const createdAtMs = record.created_at ? new Date(record.created_at).getTime() : Date.now();
  const anchorMs = new Date(
    record.last_revalidated_at || record.verified_at || record.created_at || Date.now()
  ).getTime();
  const ageHours = Number.isFinite(anchorMs) ? (Date.now() - anchorMs) / 3600000 : 0;
  const stLower = String(record.status || 'pending_verification').toLowerCase();
  const computedStale =
    !['resolved', 'rejected'].includes(stLower) &&
    (Boolean(record.stale_flagged_at) ||
      (stLower === 'community_reported' && ageHours >= 12) ||
      ((stLower === 'verified' || stLower === 'in_progress') && ageHours >= 24));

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
    status: record.status || 'pending_verification',
    risk_classification: record.risk_classification || 'general_infrastructure',
    threat_to_safety: Boolean(record.threat_to_safety),
    immediate_public_awareness: Boolean(record.immediate_public_awareness),
    classification_rule_key: record.classification_rule_key || '',
    authority_notified: Boolean(record.authority_notified),
    official_warning: Boolean(record.official_warning),
    escalated_alert_id: record.escalated_alert_id || null,
    confirm_count: Number(record.confirm_count || 0),
    inaccurate_count: Number(record.inaccurate_count || 0),
    worsened_count: Number(record.worsened_count || 0),
    duplicate_of_id: record.duplicate_of_id || null,
    stale_flagged_at: record.stale_flagged_at || null,
    last_revalidated_at: record.last_revalidated_at || null,
    stale_reason: record.stale_reason || (computedStale ? 'Needs revalidation due to age' : null),
    is_stale: Boolean(record.is_stale ?? computedStale),
    verification_history: Array.isArray(record.verification_history) ? record.verification_history : [],
    submitted_by: record.submitted_by || 'Citizen Reporter',
    photo_url: photoUrl,
    photo_path: record.photo_path || '',
    lat: record.latitude ?? record.lat,
    long: record.longitude ?? record.long,
    latitude: record.latitude ?? record.lat,
    longitude: record.longitude ?? record.long,
    location_accuracy_meters: record.location_accuracy_meters,
    is_geo_verified: Boolean(record.is_geo_verified),
    photo_captured_at: record.photo_captured_at,
    timestamp: record.created_at || (Number.isFinite(createdAtMs) ? new Date(createdAtMs).toISOString() : new Date().toISOString()),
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

export const fetchPublicMapIncidentsSupabase = async (taluka = '') => {
  const client = supabase || supabaseAdmin;
  if (!client) return [];
  let query = client
    .from('incidents')
    .select('*')
    .in('status', ['community_reported', 'verified', 'in_progress', 'resolved'])
    .order('created_at', { ascending: false })
    .limit(60);

  if (taluka && taluka.toLowerCase() !== 'all') {
    query = query.ilike('taluka', taluka);
  }
  const { data, error } = await query;
  if (error) throw error;
  return Promise.all((data || []).map(normalizeIncidentRecord));
};

export const confirmSupabaseIncident = async (incidentId, userId, voteType, note = '') => {
  const client = await getClient();
  if (!client) throw new Error('Supabase client not configured.');
  const { error } = await client.from('incident_confirmations').insert({
    incident_id: incidentId,
    user_id: userId,
    vote_type: voteType,
    note
  });
  if (error) {
    if (error.code === '23505') {
      throw new Error('You have already submitted feedback for this report.');
    }
    throw error;
  }
  return { success: true };
};

export const subscribeToPublicIncidents = (onChange) => {
  const client = supabase || supabaseAdmin;
  if (!client) return () => {};
  try {
    const channel = client
      .channel('web-public-incidents')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'incidents' }, () => onChange?.())
      .on('postgres_changes', { event: '*', schema: 'public', table: 'incident_confirmations' }, () => onChange?.())
      .subscribe();
    return () => {
      client.removeChannel(channel);
    };
  } catch {
    return () => {};
  }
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

  const normalizedStatus = status === 'escalate' ? 'verified' : status === 'revalidate' ? 'verified' : status;
  const payload = {
    status: normalizedStatus,
    verified_by: verifiedBy,
    verified_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
    stale_flagged_at: null,
    last_revalidated_at: new Date().toISOString()
  };

  if (status === 'escalate') {
    payload.official_warning = true;
  }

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
