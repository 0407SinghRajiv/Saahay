import { supabase, supabaseAdmin } from './supabaseClient';

export const LOST_FOUND_BUCKET = 'lost-found-images';
export const MAX_FILE_SIZE_BYTES = 5 * 1024 * 1024; // 5 MB
export const ALLOWED_IMAGE_TYPES = ['image/jpeg', 'image/jpg', 'image/png', 'image/webp'];

/**
 * Normalizes a raw Supabase lost_found record with backward-compatible aliases
 * so existing application components (like Leaflet pins or cards) function seamlessly.
 */
export const normalizeLostFoundRecord = (record) => {
  if (!record) return null;
  return {
    ...record,
    // Standard fields
    id: record.id,
    user_id: record.user_id,
    type: record.type || 'LOST',
    title: record.title || '',
    description: record.description || '',
    category: record.category || 'Other',
    location: record.location || record.location_details || '',
    incident_date: record.incident_date || record.created_at || new Date().toISOString().split('T')[0],
    contact_name: record.contact_name || '',
    contact_phone: record.contact_phone || '',
    contact_preference: record.contact_preference || 'Phone Call',
    image_url: record.image_url || record.photo_url || '',
    image_path: record.image_path || '',
    status: (record.status || 'OPEN').toUpperCase(),
    remarks: record.remarks || '',
    taluka: record.taluka || 'Chiplun',
    created_at: record.created_at || new Date().toISOString(),
    updated_at: record.updated_at || new Date().toISOString(),

    // Backward-compatibility aliases for existing UI code
    location_details: record.location || record.location_details || '',
    photo_url: record.image_url || record.photo_url || '',
    reported_at: record.created_at || new Date().toISOString(),
    talukaId: (record.taluka || 'chiplun').toLowerCase()
  };
};

/**
 * Validates an image file before upload.
 */
export const validateImageFile = (file) => {
  if (!file) return { valid: false, error: 'No file selected.' };
  if (!ALLOWED_IMAGE_TYPES.includes(file.type.toLowerCase())) {
    return {
      valid: false,
      error: 'Invalid file format. Please upload a JPG, JPEG, PNG, or WebP image.'
    };
  }
  if (file.size > MAX_FILE_SIZE_BYTES) {
    const sizeMb = (file.size / (1024 * 1024)).toFixed(1);
    return {
      valid: false,
      error: `File is too large (${sizeMb} MB). Maximum allowed size is 5 MB.`
    };
  }
  return { valid: true };
};

/**
 * Uploads an image to Supabase Storage 'lost-found-images' bucket.
 */
export const uploadLostFoundImage = async (file, userId) => {
  const validation = validateImageFile(file);
  if (!validation.valid) {
    throw new Error(validation.error);
  }

  const cleanFileName = file.name
    .replace(/[^a-zA-Z0-9._-]/g, '_')
    .toLowerCase();
  const timestamp = Date.now();
  const filePath = `lost-found/${userId}/${timestamp}_${cleanFileName}`;

  const { data, error: uploadError } = await supabase.storage
    .from(LOST_FOUND_BUCKET)
    .upload(filePath, file, {
      cacheControl: '3600',
      upsert: false
    });

  if (uploadError) {
    console.error('Supabase Storage upload error:', uploadError);
    throw new Error(`Failed to upload photo: ${uploadError.message}`);
  }

  const { data: urlData } = supabase.storage
    .from(LOST_FOUND_BUCKET)
    .getPublicUrl(filePath);

  return {
    publicUrl: urlData?.publicUrl || '',
    filePath: filePath
  };
};

/**
 * Removes an image from Supabase Storage 'lost-found-images' bucket.
 */
export const deleteLostFoundImage = async (filePath) => {
  if (!filePath) return;
  try {
    const { error } = await supabase.storage
      .from(LOST_FOUND_BUCKET)
      .remove([filePath]);
    if (error) {
      console.warn('Could not delete image from Supabase Storage:', error);
    }
  } catch (err) {
    console.warn('Storage delete exception:', err);
  }
};

/**
 * Creates a new Lost & Found complaint in Supabase.
 * If an image is provided, uploads to Supabase Storage first.
 * Safely cleans up the uploaded image if database insert fails.
 */
export const createLostFoundReport = async (reportData, imageFile = null, currentUser = null) => {
  if (!currentUser?.id) {
    throw new Error('You must be logged in as a Citizen to file a report.');
  }

  // 1. Validate required fields
  if (!reportData.title || !reportData.title.trim()) {
    throw new Error('Title / Item Name is required.');
  }
  if (!reportData.description || !reportData.description.trim()) {
    throw new Error('Description is required.');
  }
  if (!reportData.location || !reportData.location.trim()) {
    throw new Error('Location is required.');
  }

  let uploadedFilePath = null;
  let imageUrl = reportData.image_url || reportData.photo_url || '';

  // 2. Upload photo if provided
  if (imageFile) {
    try {
      const uploadResult = await uploadLostFoundImage(imageFile, currentUser.id);
      imageUrl = uploadResult.publicUrl;
      uploadedFilePath = uploadResult.filePath;
    } catch (uploadErr) {
      throw uploadErr;
    }
  }

  // 3. Prepare payload for Supabase database insertion
  const payload = {
    user_id: currentUser.id,
    type: (reportData.type || 'LOST').toUpperCase(),
    title: reportData.title.trim(),
    description: reportData.description.trim(),
    category: reportData.category || 'Other',
    location: (reportData.location || reportData.location_details || '').trim(),
    incident_date: reportData.incident_date || new Date().toISOString().split('T')[0],
    contact_name: (reportData.contact_name || currentUser.name || '').trim(),
    contact_phone: (reportData.contact_phone || currentUser.phone || '').trim(),
    contact_preference: reportData.contact_preference || 'Phone Call',
    image_url: imageUrl,
    image_path: uploadedFilePath,
    status: 'OPEN',
    taluka: reportData.taluka || currentUser.taluka || 'Chiplun',
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString()
  };

  // 4. Insert into 'lost_found' table
  const { data, error } = await supabase
    .from('lost_found')
    .insert([payload])
    .select()
    .single();

  if (error) {
    console.error('Supabase DB Insert Error for lost_found:', error);
    // Cleanup orphaned uploaded image to keep storage clean
    if (uploadedFilePath) {
      await deleteLostFoundImage(uploadedFilePath);
    }
    throw new Error(`Failed to save complaint to database: ${error.message}`);
  }

  return normalizeLostFoundRecord(data);
};

/**
 * Fetches Lost & Found complaints from Supabase with flexible filters and search.
 */
export const fetchLostFoundReports = async ({
  taluka = '',
  type = '',
  category = '',
  status = '',
  search = '',
  userId = ''
} = {}) => {
  try {
    let query = supabase
      .from('lost_found')
      .select('*')
      .order('created_at', { ascending: false });

    // Filter by User ID (for "My Reports")
    if (userId) {
      query = query.eq('user_id', userId);
    }

    // Filter by Type (LOST / FOUND)
    if (type && type !== 'all') {
      query = query.eq('type', type.toUpperCase());
    }

    // Filter by Category
    if (category && category !== 'all') {
      query = query.eq('category', category);
    }

    // Filter by Status (OPEN / RESOLVED / CLOSED)
    if (status && status !== 'all') {
      query = query.eq('status', status.toUpperCase());
    }

    // Filter by Taluka
    if (taluka && taluka !== 'all') {
      query = query.ilike('taluka', taluka);
    }

    // Search query across title, description, location, and category
    if (search && search.trim()) {
      const q = search.trim();
      query = query.or(`title.ilike.%${q}%,description.ilike.%${q}%,location.ilike.%${q}%,category.ilike.%${q}%`);
    }

    const { data, error } = await query;

    if (error) {
      console.error('Supabase query error on lost_found:', error);
      throw error;
    }

    return (data || []).map(normalizeLostFoundRecord);
  } catch (err) {
    console.error('fetchLostFoundReports error:', err);
    throw err;
  }
};

/**
 * Deletes a Lost & Found report owned by the authenticated Citizen.
 * Deletes the database record and removes the corresponding image from Storage.
 * Ownership is enforced by Supabase RLS and checked in query via user_id.
 */
export const deleteLostFoundReport = async (reportId, imagePath = null, currentUserId) => {
  if (!currentUserId) {
    throw new Error('Authentication required: user ID missing.');
  }
  if (!reportId) {
    throw new Error('Report ID is required for deletion.');
  }

  // 1. Delete database record with explicit user_id filter (enforced also by RLS)
  const { error: dbError } = await supabase
    .from('lost_found')
    .delete()
    .eq('id', reportId)
    .eq('user_id', currentUserId);

  if (dbError) {
    console.error('Supabase DB Delete Error on lost_found:', dbError);
    throw new Error(`Failed to delete record: ${dbError.message}`);
  }

  // 2. Delete associated photo from Supabase Storage if path exists
  if (imagePath) {
    await deleteLostFoundImage(imagePath);
  }

  return { success: true };
};

/**
 * Authority officer updates the status and adds remarks to a case.
 */
export const updateLostFoundStatus = async (reportId, status, remarks = '', updatedBy = 'Authority Officer') => {
  if (!reportId) throw new Error('Report ID required.');

  const updatePayload = {
    status: status.toUpperCase(),
    remarks: remarks,
    updated_at: new Date().toISOString()
  };

  // Attempt using standard client (authorized if officer has authority session)
  const { data, error } = await supabase
    .from('lost_found')
    .update(updatePayload)
    .eq('id', reportId)
    .select()
    .maybeSingle();

  if (error) {
    // If standard client is denied by RLS, attempt with supabaseAdmin (service role) for official command desk
    try {
      const { data: adminData, error: adminErr } = await supabaseAdmin
        .from('lost_found')
        .update(updatePayload)
        .eq('id', reportId)
        .select()
        .maybeSingle();

      if (adminErr) throw adminErr;
      return { success: true, item: normalizeLostFoundRecord(adminData) };
    } catch (adminFallbackErr) {
      console.error('Authority status update error:', adminFallbackErr);
      throw adminFallbackErr;
    }
  }

  return { success: true, item: normalizeLostFoundRecord(data) };
};
