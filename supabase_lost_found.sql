-- =====================================================================
-- SAHAAY — LOST & FOUND REAL-TIME DATABASE & STORAGE SCHEMA
-- =====================================================================
-- Run this script in the Supabase Dashboard -> SQL Editor
-- This script provisions the 'lost_found' table, indexes, RLS policies,
-- and configures the 'lost-found-images' Supabase Storage bucket.
-- =====================================================================

-- 1. CREATE TABLE: lost_found
CREATE TABLE IF NOT EXISTS public.lost_found (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('LOST', 'FOUND')),
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    category TEXT NOT NULL,
    location TEXT NOT NULL,
    incident_date DATE NOT NULL DEFAULT CURRENT_DATE,
    contact_name TEXT,
    contact_phone TEXT,
    contact_preference TEXT DEFAULT 'Phone Call',
    image_url TEXT,
    image_path TEXT,
    status TEXT NOT NULL DEFAULT 'OPEN' CHECK (status IN ('OPEN', 'RESOLVED', 'CLOSED')),
    remarks TEXT,
    taluka TEXT DEFAULT 'Chiplun',
    client_request_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.lost_found
    ADD COLUMN IF NOT EXISTS client_request_id TEXT;

-- 2. CREATE INDEXES FOR RAPID SEARCH & FILTERING
CREATE INDEX IF NOT EXISTS idx_lost_found_user_id ON public.lost_found(user_id);
CREATE INDEX IF NOT EXISTS idx_lost_found_user_created ON public.lost_found(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_lost_found_type ON public.lost_found(type);
CREATE INDEX IF NOT EXISTS idx_lost_found_category ON public.lost_found(category);
CREATE INDEX IF NOT EXISTS idx_lost_found_status ON public.lost_found(status);
CREATE INDEX IF NOT EXISTS idx_lost_found_taluka ON public.lost_found(taluka);
CREATE INDEX IF NOT EXISTS idx_lost_found_type_status_created ON public.lost_found(type, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_lost_found_taluka_created ON public.lost_found(taluka, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_lost_found_created_at ON public.lost_found(created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_lost_found_user_client_req
    ON public.lost_found(user_id, client_request_id)
    WHERE client_request_id IS NOT NULL;

-- 3. ENABLE ROW LEVEL SECURITY (RLS)
ALTER TABLE public.lost_found ENABLE ROW LEVEL SECURITY;

-- 4. RLS POLICIES FOR lost_found TABLE

-- Policy A: Everyone (citizens, public, authorities) can view all lost & found complaints
DROP POLICY IF EXISTS "Public can view lost and found" ON public.lost_found;
CREATE POLICY "Public can view lost and found"
ON public.lost_found
FOR SELECT
USING (true);

-- Policy B: Authenticated citizens can create their own complaints
DROP POLICY IF EXISTS "Citizens can insert own complaints" ON public.lost_found;
CREATE POLICY "Citizens can insert own complaints"
ON public.lost_found
FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = user_id);

-- Policy C: Citizens can update only their own complaints, OR authorized Authority officers
DROP POLICY IF EXISTS "Citizens can update own or authority can update" ON public.lost_found;
CREATE POLICY "Citizens can update own or authority can update"
ON public.lost_found
FOR UPDATE
TO authenticated
USING (
    auth.uid() = user_id
    OR (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
)
WITH CHECK (
    auth.uid() = user_id
    OR (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
);

-- Policy D: Citizens can delete ONLY their own complaints
DROP POLICY IF EXISTS "Citizens can delete own complaints only" ON public.lost_found;
CREATE POLICY "Citizens can delete own complaints only"
ON public.lost_found
FOR DELETE
TO authenticated
USING (auth.uid() = user_id);


-- 5. SUPABASE STORAGE BUCKET CONFIGURATION ('lost-found-images')
-- Ensure storage bucket exists and is set to public read access
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'lost-found-images',
    'lost-found-images',
    true,
    5242880, -- 5 MB limit
    ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp'];

-- Storage Object RLS Policies
-- Allow anyone to view images from the public lost-found-images bucket
DROP POLICY IF EXISTS "Public can view lost-found images" ON storage.objects;
CREATE POLICY "Public can view lost-found images"
ON storage.objects
FOR SELECT
USING (bucket_id = 'lost-found-images');

-- Allow authenticated citizens to upload photos to lost-found-images
DROP POLICY IF EXISTS "Authenticated users can upload lost-found images" ON storage.objects;
CREATE POLICY "Authenticated users can upload lost-found images"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'lost-found-images');

-- Allow citizens to delete their own uploaded photos
DROP POLICY IF EXISTS "Users can delete own lost-found images" ON storage.objects;
CREATE POLICY "Users can delete own lost-found images"
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'lost-found-images'
    AND (
        -- User ID is embedded in storage path: lost-found/{user_id}/...
        (storage.foldername(name))[2] = auth.uid()::text
        OR auth.uid()::text = (storage.foldername(name))[1]
    )
);

-- 6. AUTOMATIC UPDATED_AT TRIGGER
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_set_updated_at ON public.lost_found;
CREATE TRIGGER trigger_set_updated_at
BEFORE UPDATE ON public.lost_found
FOR EACH ROW
EXECUTE FUNCTION public.handle_updated_at();
