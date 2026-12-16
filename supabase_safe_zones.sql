-- =====================================================================
-- SAHAAY — SAFE ZONE & RELIEF SHELTER REAL-TIME DATABASE SCHEMA
-- =====================================================================
-- Run this script in the Supabase Dashboard -> SQL Editor
-- This provisions the 'safe_zones' table, indexes, Row Level Security (RLS)
-- policies, auto updated_at trigger, Realtime publication, and initial seed data.
-- =====================================================================

-- 1. CREATE TABLE: safe_zones
CREATE TABLE IF NOT EXISTS public.safe_zones (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT,
    zone_type TEXT NOT NULL DEFAULT 'Emergency Shelter',
    address TEXT,
    latitude DOUBLE PRECISION NOT NULL,
    longitude DOUBLE PRECISION NOT NULL,
    capacity INTEGER NOT NULL DEFAULT 100 CHECK (capacity > 0),
    current_occupancy INTEGER NOT NULL DEFAULT 0 CHECK (current_occupancy >= 0 AND current_occupancy <= capacity),
    priority TEXT NOT NULL DEFAULT 'Medium' CHECK (priority IN ('High', 'Medium', 'Low')),
    status TEXT NOT NULL DEFAULT 'Active' CHECK (status IN ('Active', 'Temporarily Unavailable', 'Closed', 'Full')),
    facilities JSONB NOT NULL DEFAULT '["Water", "Food", "Medical", "Toilet", "Shelter"]'::jsonb,
    contact_number TEXT,
    taluka TEXT NOT NULL DEFAULT 'Chiplun',
    created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. CREATE INDEXES FOR RAPID SPATIAL & STATUS FILTERING
CREATE INDEX IF NOT EXISTS idx_safe_zones_taluka ON public.safe_zones(taluka);
CREATE INDEX IF NOT EXISTS idx_safe_zones_status ON public.safe_zones(status);
CREATE INDEX IF NOT EXISTS idx_safe_zones_status_taluka_created ON public.safe_zones(status, taluka, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_safe_zones_priority ON public.safe_zones(priority);
CREATE INDEX IF NOT EXISTS idx_safe_zones_type ON public.safe_zones(zone_type);
CREATE INDEX IF NOT EXISTS idx_safe_zones_lat_long ON public.safe_zones(latitude, longitude);
CREATE INDEX IF NOT EXISTS idx_safe_zones_created_at ON public.safe_zones(created_at DESC);

-- 3. ENABLE ROW LEVEL SECURITY (RLS)
ALTER TABLE public.safe_zones ENABLE ROW LEVEL SECURITY;

-- 4. RLS POLICIES FOR safe_zones TABLE

-- Policy A: Citizens and public can view active safe zones (Authorities can view all including Closed)
DROP POLICY IF EXISTS "Public and citizens can view active safe zones" ON public.safe_zones;
CREATE POLICY "Public and citizens can view active safe zones"
ON public.safe_zones
FOR SELECT
USING (
    status != 'Closed'
    OR (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
);

-- Policy B: Only authenticated Authorities can create new safe zones
DROP POLICY IF EXISTS "Authorities can insert safe zones" ON public.safe_zones;
CREATE POLICY "Authorities can insert safe zones"
ON public.safe_zones
FOR INSERT
TO authenticated
WITH CHECK (
    (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
);

-- Policy C: Only authenticated Authorities can update safe zones
DROP POLICY IF EXISTS "Authorities can update safe zones" ON public.safe_zones;
CREATE POLICY "Authorities can update safe zones"
ON public.safe_zones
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

-- Policy D: Only authenticated Authorities can delete safe zones
DROP POLICY IF EXISTS "Authorities can delete safe zones" ON public.safe_zones;
CREATE POLICY "Authorities can delete safe zones"
ON public.safe_zones
FOR DELETE
TO authenticated
USING (
    (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
    OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY')
);

-- 5. AUTOMATIC UPDATED_AT TRIGGER
CREATE OR REPLACE FUNCTION public.handle_safe_zones_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_set_safe_zones_updated_at ON public.safe_zones;
CREATE TRIGGER trigger_set_safe_zones_updated_at
BEFORE UPDATE ON public.safe_zones
FOR EACH ROW
EXECUTE FUNCTION public.handle_safe_zones_updated_at();

-- 6. ENABLE REALTIME BROADCASTING FOR SAFE ZONES
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.safe_zones;
  END IF;
EXCEPTION WHEN OTHERS THEN
  -- Realtime publication already exists or permission restricted
  NULL;
END $$;

-- 7. SEED INITIAL REAL SAFE ZONES FOR RATNAGIRI DISTRICT TALUKAS
INSERT INTO public.safe_zones (
    name,
    description,
    zone_type,
    address,
    latitude,
    longitude,
    capacity,
    current_occupancy,
    priority,
    status,
    facilities,
    contact_number,
    taluka
) VALUES
(
    'Chiplun Municipal High School Disaster Wing',
    'Elevated disaster evacuation center with 3-storey RCC construction above maximum flood mark.',
    'School Shelter',
    'Shivaji Nagar Ground, Opp. Court, Chiplun',
    17.5342,
    73.5281,
    250,
    64,
    'High',
    'Active',
    '["Water", "Food", "Medical", "Toilet", "Shelter", "Power Generator"]'::jsonb,
    '+91 94220 54321',
    'Chiplun'
),
(
    'Khed Government Polytechnic Relief Camp',
    'Technical institute campus outside flood basin with high clearance and helipad access.',
    'Evacuation Center',
    'NH-66 Bypass Road, Khed',
    17.7251,
    73.4023,
    300,
    45,
    'High',
    'Active',
    '["Water", "Food", "Medical", "Toilet", "Shelter", "Ambulance"]'::jsonb,
    '+91 98231 11234',
    'Khed'
),
(
    'Ratnagiri Municipal Indoor Stadium Safe Complex',
    'District sports complex equipped with large bedding halls, commercial kitchen, and triage ward.',
    'Community Shelter',
    'Collectorate Road, Kuwarbav, Ratnagiri',
    16.9953,
    73.3104,
    400,
    90,
    'High',
    'Active',
    '["Water", "Food", "Medical", "Toilet", "Shelter", "Bedding", "Generator"]'::jsonb,
    '+91 94224 88765',
    'Ratnagiri'
),
(
    'Guhagar Coastal Multi-Purpose Cyclone Shelter',
    'Cyclone-resistant elevated shelter built 12 meters above coastal high tide line.',
    'Relief Camp',
    'Near Tehsil Office, Guhagar Port Road, Guhagar',
    17.4862,
    73.1956,
    180,
    30,
    'Medium',
    'Active',
    '["Water", "Food", "Medical", "Toilet", "Shelter"]'::jsonb,
    '+91 94211 44332',
    'Guhagar'
),
(
    'Dapoli Dr. Balasaheb Sawant Agro Campus Shelter',
    'Hilltop agricultural university auditorium repurposed for emergency community shelter.',
    'Emergency Shelter',
    'University Road, Dapoli',
    17.7618,
    73.1895,
    220,
    20,
    'Medium',
    'Active',
    '["Water", "Food", "Medical", "Shelter", "Childcare"]'::jsonb,
    '+91 94200 99881',
    'Dapoli'
)
ON CONFLICT DO NOTHING;
