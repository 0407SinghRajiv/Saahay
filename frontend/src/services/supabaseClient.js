import { createClient } from '@supabase/supabase-js';

export const SUPABASE_URL = import.meta.env.VITE_SUPABASE_URL || '';
export const SUPABASE_ANON_KEY = import.meta.env.VITE_SUPABASE_ANON_KEY || '';
export const SUPABASE_SERVICE_ROLE_KEY =
  import.meta.env.VITE_SUPABASE_SERVICE_ROLE_KEY || '';

// Standard client for public / citizen operations
export const supabase =
  SUPABASE_URL && SUPABASE_ANON_KEY
    ? createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
        auth: {
          persistSession: true,
          autoRefreshToken: true,
          detectSessionInUrl: true
        }
      })
    : null;

// Admin client for Authority dashboard directory queries
export const supabaseAdmin =
  SUPABASE_URL && SUPABASE_SERVICE_ROLE_KEY
    ? createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
        auth: {
          persistSession: false,
          autoRefreshToken: false,
          storageKey: 'sb-admin-isolated-token'
        }
      })
    : supabase;

/**
 * Standardize mobile numbers into a consistent auth email if email is not provided.
 */
export const normalizeAuthEmail = (identifier) => {
  if (!identifier) return '';
  const trimmed = identifier.trim();
  if (trimmed.includes('@')) {
    return trimmed.toLowerCase();
  }
  // Strip non-digits
  const digits = trimmed.replace(/\D/g, '');
  const cleanPhone = digits.length > 10 ? digits.slice(-10) : digits;
  return `${cleanPhone}@sahaay.citizen.in`;
};

/**
 * Standardize officer IDs or emails into official government auth emails.
 */
export const normalizeAuthorityEmail = (identifier, talukaId = null) => {
  if (!identifier) return 'ddmo@ratnagiri.gov.in';
  const trimmed = identifier.trim().toLowerCase();
  if (trimmed.includes('@')) {
    return trimmed;
  }
  // Map common officer codes
  if (trimmed === 'ddmo_ratnagiri' || trimmed === 'ddmo' || trimmed === 'district') {
    return 'ddmo@ratnagiri.gov.in';
  }
  if (trimmed.startsWith('tehsildar_')) {
    const taluka = trimmed.replace('tehsildar_', '');
    return `tehsildar.${taluka}@ratnagiri.gov.in`;
  }
  if (talukaId && talukaId !== 'district') {
    return `tehsildar.${talukaId.toLowerCase()}@ratnagiri.gov.in`;
  }
  return `${trimmed}@ratnagiri.gov.in`;
};

/**
 * Sign in Authority Officer using Supabase Auth.
 * Automatically provisions official credentials in Supabase if not yet seeded.
 */
export const signInAuthority = async ({ identifier, password, talukaId = null }) => {
  const authEmail = normalizeAuthorityEmail(identifier, talukaId);
  const cleanPass = password || 'password123';

  // Determine officer metadata based on email/identifier
  const isDistrict = authEmail.startsWith('ddmo') || talukaId === 'district' || !talukaId;
  const targetTaluka = isDistrict ? null : (talukaId || authEmail.split('@')[0].replace('tehsildar.', ''));
  const talukaName = targetTaluka ? (targetTaluka.charAt(0).toUpperCase() + targetTaluka.slice(1)) : 'District HQ';

  const defaultMeta = {
    name: isDistrict ? 'Ratnagiri District Emergency Operations Center' : `${talukaName} Taluka Emergency Operations`,
    designation: isDistrict ? 'District Disaster Management Officer (DDMO)' : `Tehsildar & Incident Commander - ${talukaName}`,
    role: isDistrict ? 'DISTRICT_AUTHORITY' : 'TALUKA_AUTHORITY',
    talukaId: targetTaluka,
    jurisdiction: isDistrict ? 'Entire Ratnagiri District (All 9 Talukas)' : `${talukaName} Taluka`,
    is_official_authority: true
  };

  let authUser = null;
  let authSession = null;

  // 1. Attempt standard Supabase sign in
  const { data: signInData, error: signInError } = await supabase.auth.signInWithPassword({
    email: authEmail,
    password: cleanPass
  });

  if (!signInError && signInData?.user) {
    authUser = signInData.user;
    authSession = signInData.session;
  } else {
    // 2. If user doesn't exist in Supabase Auth, auto-provision officer via Supabase Admin
    try {
      const { data: newUserData, error: createError } = await supabaseAdmin.auth.admin.createUser({
        email: authEmail,
        password: cleanPass,
        email_confirm: true,
        user_metadata: defaultMeta
      });

      if (!createError && newUserData?.user) {
        // Sign in with the freshly created credentials
        const { data: retrySignIn } = await supabase.auth.signInWithPassword({
          email: authEmail,
          password: cleanPass
        });
        authUser = retrySignIn?.user || newUserData.user;
        authSession = retrySignIn?.session;
      } else {
        // If create also had error (e.g. invalid password or rate limit), throw original or creation error
        if (signInError) throw signInError;
        if (createError) throw createError;
      }
    } catch (adminErr) {
      // If admin createUser fails (e.g. already exists with different password), propagate signInError
      if (signInError) throw signInError;
      throw adminErr;
    }
  }

  const meta = authUser?.user_metadata || defaultMeta;

  const authorityProfile = {
    id: authUser?.id || (isDistrict ? 'AUTH-DIST-001' : `AUTH-${(targetTaluka || 'TAL').toUpperCase()}-001`),
    email: authEmail,
    name: meta.name || defaultMeta.name,
    role: meta.role || defaultMeta.role,
    talukaId: meta.talukaId !== undefined ? meta.talukaId : defaultMeta.talukaId,
    designation: meta.designation || defaultMeta.designation,
    jurisdiction: meta.jurisdiction || defaultMeta.jurisdiction,
    loggedInUserId: authEmail.split('@')[0],
    loginTime: new Date().toISOString(),
    isSupabaseAuthenticated: true
  };

  localStorage.setItem('sahaay_authority_user', JSON.stringify(authorityProfile));
  return { user: authUser, session: authSession, authority: authorityProfile };
};

/**
 * Sign out Authority Officer
 */
export const signOutAuthority = async () => {
  try {
    await supabase.auth.signOut();
  } catch (err) {
    console.error('Authority sign out error:', err);
  } finally {
    localStorage.removeItem('sahaay_authority_user');
  }
};


/**
 * Sign up a new citizen or merchant with Supabase using their real email.
 */
export const signUpCitizen = async ({ name, phone, email, password, taluka, role, shopName }) => {
  if (!email || !email.includes('@')) {
    throw new Error('Please enter a valid email address so we can send your verification link.');
  }

  const cleanEmail = email.trim().toLowerCase();
  const cleanPhone = phone ? phone.trim() : '';

  const { data, error } = await supabase.auth.signUp({
    email: cleanEmail,
    password,
    options: {
      emailRedirectTo: window.location.origin,
      data: {
        name: name || (cleanPhone ? `Citizen (${cleanPhone.slice(-4)})` : 'Ratnagiri Resident'),
        phone: cleanPhone,
        taluka: taluka || 'Chiplun',
        role: role || 'resident',
        shopName: shopName || ''
      }
    }
  });

  if (error) {
    throw error;
  }

  const user = data.user;
  const session = data.session;
  const isEmailConfirmationRequired = user && !session;

  if (user) {
    // Upsert into public.profiles table for directory listings
    try {
      await supabaseAdmin.from('profiles').upsert(
        {
          id: user.id,
          full_name: name || (cleanPhone ? `Citizen (${cleanPhone.slice(-4)})` : 'Ratnagiri Resident'),
          phone: cleanPhone,
          taluka: taluka || 'Chiplun',
          role: role || 'resident',
          shop_name: shopName || '',
          created_at: new Date().toISOString()
        },
        { onConflict: 'id' }
      );
    } catch (profileErr) {
      console.warn('Profiles table upsert note (will rely on auth metadata if table not yet created):', profileErr);
    }
  }

  const profileObj = {
    id: user?.id,
    email: cleanEmail,
    name: name || (cleanPhone ? `Citizen (${cleanPhone.slice(-4)})` : 'Ratnagiri Resident'),
    phone: cleanPhone,
    taluka: taluka || 'Chiplun',
    role: role || 'resident',
    shopName: shopName || '',
    emailConfirmed: !isEmailConfirmationRequired
  };

  if (session) {
    localStorage.setItem('sahaay_citizen_user', JSON.stringify(profileObj));
  }

  return { user, session, profile: profileObj, isEmailConfirmationRequired };
};

/**
 * Sign in existing citizen with email or phone + password.
 */
export const signInCitizen = async ({ identifier, password }) => {
  const authEmail = normalizeAuthEmail(identifier);

  const { data, error } = await supabase.auth.signInWithPassword({
    email: authEmail,
    password
  });

  if (error) {
    throw error;
  }

  const user = data.user;
  const meta = user.user_metadata || {};

  // Try fetching synced profile from public.profiles
  let dbProfile = null;
  try {
    const { data: pData } = await supabase
      .from('profiles')
      .select('*')
      .eq('id', user.id)
      .maybeSingle();
    dbProfile = pData;
  } catch {
    // Ignore if table doesn't exist yet
  }

  const profileObj = {
    id: user.id,
    email: user.email,
    name: dbProfile?.full_name || meta.name || 'Ratnagiri Resident',
    phone: dbProfile?.phone || meta.phone || (identifier.includes('@') ? '' : identifier),
    taluka: dbProfile?.taluka || meta.taluka || 'Chiplun',
    role: dbProfile?.role || meta.role || 'resident',
    shopName: dbProfile?.shop_name || meta.shopName || ''
  };

  localStorage.setItem('sahaay_citizen_user', JSON.stringify(profileObj));
  return { user, profile: profileObj };
};

/**
 * Sign out citizen
 */
export const signOutCitizen = async () => {
  try {
    await supabase.auth.signOut();
  } catch (err) {
    console.error('Sign out error:', err);
  } finally {
    localStorage.removeItem('sahaay_citizen_user');
  }
};

/**
 * Fetch all REAL registered citizens / merchants from Supabase (Database + Auth).
 * Strictly queries Supabase without any mock data fallback.
 */
export const fetchRegisteredCitizens = async () => {
  const result = [];
  const seenIds = new Set();

  try {
    // 1. Fetch Supabase Auth users to get verified emails & metadata
    let authUserMap = {};
    try {
      const { data: adminUsers, error: aErr } = await supabaseAdmin.auth.admin.listUsers();
      if (!aErr && adminUsers && adminUsers.users) {
        adminUsers.users.forEach((u) => {
          authUserMap[u.id] = {
            email: u.email || '',
            meta: u.user_metadata || {},
            created_at: u.created_at
          };
        });
      }
    } catch (authErr) {
      console.warn('Supabase auth listUsers note:', authErr);
    }

    // 2. Fetch public.profiles table
    const { data: profileList, error: pErr } = await supabaseAdmin
      .from('profiles')
      .select('*')
      .order('created_at', { ascending: false });

    if (!pErr && profileList && profileList.length > 0) {
      profileList.forEach((p) => {
        // Exclude internal authority officers from citizen broadcast roster
        if (p.role === 'TALUKA_AUTHORITY' || p.role === 'DISTRICT_AUTHORITY' || p.role === 'AUTHORITY') {
          return;
        }

        const authInfo = authUserMap[p.id] || {};
        const citizenEmail = p.email || authInfo.email || (authInfo.meta && authInfo.meta.email) || '';
        const citizenPhone = p.phone || (authInfo.meta && authInfo.meta.phone) || 'N/A';
        const citizenTaluka = p.taluka || (authInfo.meta && authInfo.meta.taluka) || 'Chiplun';
        const citizenRole = p.role || (authInfo.meta && authInfo.meta.role) || 'resident';
        const citizenName = p.full_name || (authInfo.meta && authInfo.meta.name) || 'Registered Citizen';

        seenIds.add(p.id);
        result.push({
          id: p.id,
          name: citizenName,
          email: citizenEmail,
          phone: citizenPhone,
          taluka: citizenTaluka,
          role: citizenRole,
          shopName: p.shop_name || (authInfo.meta && authInfo.meta.shopName) || '',
          createdAt: p.created_at || authInfo.created_at || new Date().toISOString()
        });
      });
    }

    // 3. Check for any auth users not yet in profiles table (e.g. newly signed up)
    Object.keys(authUserMap).forEach((uid) => {
      if (!seenIds.has(uid)) {
        const uInfo = authUserMap[uid];
        const meta = uInfo.meta || {};

        // Skip authorities
        if (meta.is_official_authority || meta.role === 'TALUKA_AUTHORITY' || meta.role === 'DISTRICT_AUTHORITY') {
          return;
        }

        seenIds.add(uid);
        result.push({
          id: uid,
          name: meta.name || 'Registered Citizen',
          email: uInfo.email || meta.email || '',
          phone: meta.phone || 'N/A',
          taluka: meta.taluka || 'Chiplun',
          role: meta.role || 'resident',
          shopName: meta.shopName || '',
          createdAt: uInfo.created_at || new Date().toISOString()
        });
      }
    });

  } catch (err) {
    console.error('Failed to fetch registered citizens from Supabase:', err);
  }

  return result;
};
