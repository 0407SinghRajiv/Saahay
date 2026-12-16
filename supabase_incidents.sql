-- =====================================================================
-- SAHAAY — INCIDENT REPORTING, GEO-TAGGED EVIDENCE & PROFILE SECURITY
-- =====================================================================
-- Run this script in the Supabase Dashboard -> SQL Editor.
-- Idempotent migration provisioning:
--   1. public.incidents (citizen incident reports + authority verification)
--   2. public.incident_evidence (geo-tagged camera evidence metadata)
--   3. Private storage bucket 'incident-evidence' + ownership/authority RLS
--   4. Realtime broadcasting for incidents
--   5. Role immutability & own-profile update hardening on public.profiles
-- =====================================================================

-- 1. CREATE TABLE: public.incidents
CREATE TABLE IF NOT EXISTS public.incidents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    reference_id TEXT UNIQUE NOT NULL DEFAULT ('INC-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category TEXT NOT NULL CHECK (
        category IN (
            'Waterlogging',
            'Road Blocked',
            'Landslide',
            'Bridge Damage',
            'Power Outage',
            'Potholes'
        )
    ),
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    severity TEXT NOT NULL DEFAULT 'Moderate' CHECK (
        severity IN ('Low', 'Moderate', 'High', 'Critical', 'Severe')
    ),
    taluka TEXT NOT NULL DEFAULT 'Chiplun',
    location TEXT NOT NULL,
    supporting_info TEXT NOT NULL DEFAULT '',
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    location_accuracy_meters DOUBLE PRECISION,
    is_geo_verified BOOLEAN NOT NULL DEFAULT false,
    photo_path TEXT,
    photo_captured_at TIMESTAMPTZ,
    submitted_by TEXT,
    status TEXT NOT NULL DEFAULT 'pending_review' CHECK (
        status IN ('pending_review', 'verified', 'in_progress', 'resolved', 'rejected')
    ),
    authority_notes TEXT,
    verified_by TEXT,
    verified_at TIMESTAMPTZ,
    client_request_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.incidents
    ADD COLUMN IF NOT EXISTS client_request_id TEXT;

-- 2. CREATE TABLE: public.incident_evidence
CREATE TABLE IF NOT EXISTS public.incident_evidence (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    incident_id UUID NOT NULL REFERENCES public.incidents(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    storage_path TEXT NOT NULL,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    location_accuracy_meters DOUBLE PRECISION,
    captured_at TIMESTAMPTZ NOT NULL,
    is_geo_verified BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 3. INDEXES
CREATE INDEX IF NOT EXISTS idx_incidents_user_id ON public.incidents(user_id);
CREATE INDEX IF NOT EXISTS idx_incidents_user_created ON public.incidents(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_incidents_taluka ON public.incidents(taluka);
CREATE INDEX IF NOT EXISTS idx_incidents_taluka_status_created ON public.incidents(taluka, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_incidents_category ON public.incidents(category);
CREATE INDEX IF NOT EXISTS idx_incidents_status ON public.incidents(status);
CREATE INDEX IF NOT EXISTS idx_incidents_status_created ON public.incidents(status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_incidents_created_at ON public.incidents(created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_incidents_user_client_req
    ON public.incidents(user_id, client_request_id)
    WHERE client_request_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_incident_evidence_incident_id ON public.incident_evidence(incident_id);
CREATE INDEX IF NOT EXISTS idx_incident_evidence_user_id ON public.incident_evidence(user_id);

-- 4. ENABLE ROW LEVEL SECURITY (RLS)
ALTER TABLE public.incidents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incident_evidence ENABLE ROW LEVEL SECURITY;

-- Helper expression notes:
-- Authority check matches existing supabase_lost_found.sql & supabase_safe_zones.sql:
--   (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
--   OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')

-- 5. RLS POLICIES FOR public.incidents
-- Citizens can view ONLY their own private incidents; Authorities can view all
DROP POLICY IF EXISTS "Citizens view own incidents and authorities view all" ON public.incidents;
CREATE POLICY "Citizens view own incidents and authorities view all"
ON public.incidents
FOR SELECT
TO authenticated
USING (
    auth.uid() = user_id
    OR (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
);

-- Citizens can insert ONLY their own pending_review incidents without authority fields
DROP POLICY IF EXISTS "Citizens insert own incident reports" ON public.incidents;
CREATE POLICY "Citizens insert own incident reports"
ON public.incidents
FOR INSERT
TO authenticated
WITH CHECK (
    auth.uid() = user_id
    AND status = 'pending_review'
    AND verified_by IS NULL
    AND verified_at IS NULL
    AND authority_notes IS NULL
);

-- ONLY Authorities can update incident verification/status/notes
DROP POLICY IF EXISTS "Authorities can update incidents" ON public.incidents;
CREATE POLICY "Authorities can update incidents"
ON public.incidents
FOR UPDATE
TO authenticated
USING (
    (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
)
WITH CHECK (
    (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
);

-- 6. RLS POLICIES FOR public.incident_evidence
DROP POLICY IF EXISTS "Citizens view own evidence and authorities view all" ON public.incident_evidence;
CREATE POLICY "Citizens view own evidence and authorities view all"
ON public.incident_evidence
FOR SELECT
TO authenticated
USING (
    auth.uid() = user_id
    OR (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
);

DROP POLICY IF EXISTS "Citizens insert own evidence" ON public.incident_evidence;
CREATE POLICY "Citizens insert own evidence"
ON public.incident_evidence
FOR INSERT
TO authenticated
WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (
        SELECT 1 FROM public.incidents i
        WHERE i.id = incident_id AND i.user_id = auth.uid()
    )
);

-- 7. UPDATED_AT TRIGGER FOR public.incidents
CREATE OR REPLACE FUNCTION public.handle_incidents_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_set_incidents_updated_at ON public.incidents;
CREATE TRIGGER trigger_set_incidents_updated_at
BEFORE UPDATE ON public.incidents
FOR EACH ROW
EXECUTE FUNCTION public.handle_incidents_updated_at();

-- 8. PRIVATE STORAGE BUCKET: 'incident-evidence'
-- Structure: incident-evidence/{user_id}/{incident_id}/incident_photo.jpg
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'incident-evidence',
    'incident-evidence',
    false, -- PRIVATE bucket: requires signed URLs or authorized policies
    5242880, -- 5 MB limit
    ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
    public = false,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp'];

DROP POLICY IF EXISTS "Citizens upload own incident evidence" ON storage.objects;
CREATE POLICY "Citizens upload own incident evidence"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'incident-evidence'
    AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS "Citizens and authorities view incident evidence" ON storage.objects;
CREATE POLICY "Citizens and authorities view incident evidence"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'incident-evidence'
    AND (
        (storage.foldername(name))[1] = auth.uid()::text
        OR (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
        OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
    )
);

DROP POLICY IF EXISTS "Citizens delete own incident evidence" ON storage.objects;
CREATE POLICY "Citizens delete own incident evidence"
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'incident-evidence'
    AND (storage.foldername(name))[1] = auth.uid()::text
);

-- 9. ENABLE REALTIME FOR public.incidents
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.incidents;
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;

-- 10. PROFILE ROLE IMMUTABILITY & SAFE PROFILE UPDATES (public.profiles)
-- Prevent citizens from escalating or mutating their own role via client updates.
CREATE OR REPLACE FUNCTION public.prevent_profile_role_tampering()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role THEN
        IF auth.role() <> 'service_role'
           AND (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') IS DISTINCT FROM 'true'
        THEN
            RAISE EXCEPTION 'Role changes are not permitted from client applications.';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_prevent_profile_role_tampering ON public.profiles;
CREATE TRIGGER trigger_prevent_profile_role_tampering
BEFORE UPDATE ON public.profiles
FOR EACH ROW
EXECUTE FUNCTION public.prevent_profile_role_tampering();

-- Allow authenticated users to update only their own profile row
DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile"
ON public.profiles
FOR UPDATE
TO authenticated
USING (auth.uid() = id)
WITH CHECK (auth.uid() = id);
