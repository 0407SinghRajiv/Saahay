-- =====================================================================
-- SAHAAY — RISK-BASED INCIDENT REPORTING, VERIFICATION & MAP WORKFLOW
-- =====================================================================
-- Run this script in the Supabase Dashboard -> SQL Editor.
-- Idempotent migration provisioning:
--   1. public.incident_classification_rules (configurable admin rules)
--   2. public.incidents (risk classification, instant vs gated workflow,
--      duplicate linking, community confirmation counters, stale flags)
--   3. public.incident_evidence (geo-tagged camera evidence metadata)
--   4. public.incident_confirmations (1-per-user confirm/inaccurate/worsened)
--   5. public.incident_verification_history (immutable authority audit log)
--   6. Private storage bucket 'incident-evidence' + ownership/authority RLS
--   7. PostgreSQL BEFORE INSERT/UPDATE triggers for backend-enforced
--      classification, spoof-proofing, duplicate detection, and audit trail
--   8. Realtime broadcasting for incidents, confirmations & rules
--   9. Role immutability & own-profile update hardening on public.profiles
-- =====================================================================

-- 0. HELPER: AUTHORIZED OFFICER CHECK
CREATE OR REPLACE FUNCTION public.is_sahaay_authority()
RETURNS BOOLEAN AS $$
BEGIN
    RETURN (
        auth.role() = 'service_role'
        OR (auth.jwt() -> 'user_metadata' ->> 'is_official_authority') = 'true'
        OR (auth.jwt() -> 'user_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY', 'AUTHORITY')
        OR (auth.jwt() -> 'app_metadata' ->> 'role') IN ('DISTRICT_AUTHORITY', 'TALUKA_AUTHORITY', 'AUTHORITY')
    );
END;
$$ LANGUAGE plpgsql STABLE;

-- 1. CREATE TABLE: public.incident_classification_rules
CREATE TABLE IF NOT EXISTS public.incident_classification_rules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    rule_key TEXT UNIQUE NOT NULL,
    category_pattern TEXT NOT NULL,
    min_severity TEXT NOT NULL DEFAULT 'Low' CHECK (
        min_severity IN ('Low', 'Moderate', 'High', 'Critical', 'Severe')
    ),
    requires_safety_threat BOOLEAN NOT NULL DEFAULT false,
    requires_public_awareness BOOLEAN NOT NULL DEFAULT false,
    risk_classification TEXT NOT NULL CHECK (
        risk_classification IN ('critical_disaster', 'hazardous_infrastructure', 'general_infrastructure')
    ),
    initial_status TEXT NOT NULL CHECK (
        initial_status IN ('community_reported', 'pending_verification')
    ),
    public_map_visible BOOLEAN NOT NULL DEFAULT false,
    notify_authority_immediately BOOLEAN NOT NULL DEFAULT false,
    priority_rank INTEGER NOT NULL DEFAULT 100,
    is_active BOOLEAN NOT NULL DEFAULT true,
    description TEXT NOT NULL DEFAULT '',
    updated_by TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Seed & synchronize centralized classification rules
INSERT INTO public.incident_classification_rules (
    rule_key, category_pattern, min_severity, requires_safety_threat,
    requires_public_awareness, risk_classification, initial_status,
    public_map_visible, notify_authority_immediately, priority_rank, description
) VALUES
    ('rule_flood', 'Flood', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 8, 'Flood emergency requires immediate citizen map visibility.'),
    ('rule_flash_flood', 'Flash Flood', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 9, 'Flash flood requires immediate citizen map visibility.'),
    ('rule_rising_river_water', 'Rising River Water', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 10, 'Rising river water requires immediate citizen map visibility.'),
    ('rule_rising_floodwater', 'Rising Floodwater', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 10, 'Rising floodwater requires immediate unverified citizen map awareness.'),
    ('rule_river_overflow', 'River Overflow', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 11, 'River overflow or bank breach requires instant community visibility.'),
    ('rule_water_entering_residential', 'Water Entering Residential Areas', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 12, 'Floodwater entering residential areas requires immediate visibility.'),
    ('rule_residential_flooding', 'Residential Flooding', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 12, 'Floodwater entering homes requires immediate visibility and authority alert.'),
    ('rule_flooding_near_bridges', 'Flooding Near Bridges', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 13, 'Flooding near bridges or riverbanks requires immediate routing hazard visibility.'),
    ('rule_severe_waterlogging', 'Severe Waterlogging', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 14, 'Severe waterlogging disrupting transport or homes.'),
    ('rule_submerged_bridges', 'Submerged Bridges', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 15, 'Submerged or unsafe bridges require instant routing hazard marker.'),
    ('rule_flood_road_blockage', 'Flood-Related Road Blockage', 'Low', false, false, 'critical_disaster', 'community_reported', true, true, 16, 'Flooded/blocked evacuation corridors require immediate public visibility.'),
    ('rule_landslide', 'Landslide', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 60, 'Landslides follow citizen verification and authority approval unless accompanied by flood emergency.'),
    ('rule_bridge_damage', 'Bridge Damage', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 61, 'Bridge structural damage follows citizen verification and authority approval.'),
    ('rule_road_blocked_minor', 'Road Blocked', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 62, 'Non-flood road blockage awaits citizen verification and authority approval.'),
    ('rule_power_outage_minor', 'Power Outage', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 63, 'Non-flood power outage awaits citizen verification and authority approval.'),
    ('rule_potholes', 'Potholes', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 80, 'Road surface potholes require citizen verification and authority approval before map publication.'),
    ('rule_waterlogging_minor', 'Waterlogging', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 70, 'Minor waterlogging awaits verification unless description indicates flood emergency.'),
    ('rule_waterlogging_high', 'Waterlogging', 'High', false, false, 'critical_disaster', 'community_reported', true, true, 25, 'High/Critical/Severe waterlogging becomes immediately visible on citizen map.'),
    ('rule_road_blocked_high', 'Road Blocked', 'High', false, false, 'general_infrastructure', 'pending_verification', false, false, 62, 'Non-flood road blockage awaits citizen verification and authority approval.'),
    ('rule_power_outage_hazard', 'Power Outage', 'High', true, false, 'general_infrastructure', 'pending_verification', false, false, 63, 'Power outage awaits verification unless directly tied to active flood hazard.'),
    ('rule_fallen_electric_pole', 'Fallen Electric Pole', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 64, 'Infrastructure pole hazard awaits verification unless directly tied to flooding.'),
    ('rule_any_safety_threat_escalation', '*', 'High', true, true, 'general_infrastructure', 'pending_verification', false, false, 90, 'Disabled automatic escalation for non-flood categories.'),
    ('rule_broken_streetlights', 'Broken Streetlights', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 81, 'Streetlight maintenance awaits authority verification.'),
    ('rule_minor_road_damage', 'Minor Road Damage', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 82, 'Minor road damage awaits authority verification.'),
    ('rule_general_maintenance', 'General Maintenance', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 83, 'General civic maintenance awaits authority verification.'),
    ('rule_non_critical_obstruction', 'Non-Critical Obstruction', 'Low', false, false, 'general_infrastructure', 'pending_verification', false, false, 84, 'Minor non-critical obstructions await authority verification.')
ON CONFLICT (rule_key) DO UPDATE SET
    category_pattern = EXCLUDED.category_pattern,
    min_severity = EXCLUDED.min_severity,
    requires_safety_threat = EXCLUDED.requires_safety_threat,
    requires_public_awareness = EXCLUDED.requires_public_awareness,
    risk_classification = EXCLUDED.risk_classification,
    initial_status = EXCLUDED.initial_status,
    public_map_visible = EXCLUDED.public_map_visible,
    notify_authority_immediately = EXCLUDED.notify_authority_immediately,
    priority_rank = EXCLUDED.priority_rank,
    description = EXCLUDED.description,
    updated_at = now();

-- 2. CREATE / MIGRATE TABLE: public.incidents
CREATE TABLE IF NOT EXISTS public.incidents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    reference_id TEXT UNIQUE NOT NULL DEFAULT ('INC-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category TEXT NOT NULL,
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
    status TEXT NOT NULL DEFAULT 'pending_verification',
    risk_classification TEXT NOT NULL DEFAULT 'general_infrastructure',
    threat_to_safety BOOLEAN NOT NULL DEFAULT false,
    immediate_public_awareness BOOLEAN NOT NULL DEFAULT false,
    classification_rule_key TEXT,
    authority_notified BOOLEAN NOT NULL DEFAULT false,
    escalated_alert_id TEXT,
    confirm_count INTEGER NOT NULL DEFAULT 0,
    inaccurate_count INTEGER NOT NULL DEFAULT 0,
    worsened_count INTEGER NOT NULL DEFAULT 0,
    duplicate_of_id UUID REFERENCES public.incidents(id) ON DELETE SET NULL,
    stale_flagged_at TIMESTAMPTZ,
    last_revalidated_at TIMESTAMPTZ,
    authority_notes TEXT,
    verified_by TEXT,
    verified_at TIMESTAMPTZ,
    client_request_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Additive migrations for existing installations
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS client_request_id TEXT;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS risk_classification TEXT NOT NULL DEFAULT 'general_infrastructure';
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS threat_to_safety BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS immediate_public_awareness BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS classification_rule_key TEXT;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS authority_notified BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS escalated_alert_id TEXT;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS confirm_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS inaccurate_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS worsened_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS duplicate_of_id UUID REFERENCES public.incidents(id) ON DELETE SET NULL;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS stale_flagged_at TIMESTAMPTZ;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS last_revalidated_at TIMESTAMPTZ;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS is_flood_related BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS requires_citizen_verification BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE public.incidents ADD COLUMN IF NOT EXISTS requires_authority_approval BOOLEAN NOT NULL DEFAULT true;

-- Refresh category & status constraints cleanly while preserving legacy categories/statuses
ALTER TABLE public.incidents DROP CONSTRAINT IF EXISTS incidents_category_check;
ALTER TABLE public.incidents ADD CONSTRAINT incidents_category_check CHECK (
    category IN (
        'Flood',
        'Flash Flood',
        'Rising River Water',
        'Water Entering Residential Areas',
        'Flooding Near Bridges',
        'Waterlogging',
        'Road Blocked',
        'Landslide',
        'Bridge Damage',
        'Power Outage',
        'Potholes',
        'Rising Floodwater',
        'River Overflow',
        'Residential Flooding',
        'Severe Waterlogging',
        'Submerged Bridges',
        'Flood-Related Road Blockage',
        'Fallen Electric Pole',
        'Broken Streetlights',
        'Minor Road Damage',
        'General Maintenance',
        'Non-Critical Obstruction',
        'Other'
    )
);

ALTER TABLE public.incidents DROP CONSTRAINT IF EXISTS incidents_status_check;
ALTER TABLE public.incidents ADD CONSTRAINT incidents_status_check CHECK (
    status IN (
        'community_reported',
        'pending_verification',
        'pending_review',
        'verified',
        'in_progress',
        'resolved',
        'rejected'
    )
);

-- Migrate legacy pending_review rows seamlessly to pending_verification
UPDATE public.incidents
SET status = 'pending_verification'
WHERE status = 'pending_review';

-- 3. CREATE TABLE: public.incident_evidence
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

-- 4. CREATE TABLE: public.incident_confirmations (Community Feedback)
CREATE TABLE IF NOT EXISTS public.incident_confirmations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    incident_id UUID NOT NULL REFERENCES public.incidents(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    vote_type TEXT NOT NULL CHECK (vote_type IN ('confirm', 'inaccurate', 'worsened')),
    note TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (incident_id, user_id)
);

-- 5. CREATE TABLE: public.incident_verification_history (Immutable Audit Log)
CREATE TABLE IF NOT EXISTS public.incident_verification_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    incident_id UUID NOT NULL REFERENCES public.incidents(id) ON DELETE CASCADE,
    actor_id UUID,
    actor_name TEXT NOT NULL,
    actor_role TEXT NOT NULL,
    action TEXT NOT NULL,
    previous_status TEXT,
    new_status TEXT NOT NULL,
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 6. INDEXES
CREATE INDEX IF NOT EXISTS idx_incidents_user_id ON public.incidents(user_id);
CREATE INDEX IF NOT EXISTS idx_incidents_user_created ON public.incidents(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_incidents_taluka ON public.incidents(taluka);
CREATE INDEX IF NOT EXISTS idx_incidents_taluka_status_created ON public.incidents(taluka, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_incidents_category ON public.incidents(category);
CREATE INDEX IF NOT EXISTS idx_incidents_status ON public.incidents(status);
CREATE INDEX IF NOT EXISTS idx_incidents_status_created ON public.incidents(status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_incidents_public_map
    ON public.incidents(status, created_at DESC)
    WHERE status IN ('community_reported', 'verified', 'in_progress', 'resolved');
CREATE INDEX IF NOT EXISTS idx_incidents_geo_window
    ON public.incidents(category, created_at DESC)
    WHERE latitude IS NOT NULL AND longitude IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_incidents_created_at ON public.incidents(created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_incidents_user_client_req
    ON public.incidents(user_id, client_request_id)
    WHERE client_request_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_incident_evidence_incident_id ON public.incident_evidence(incident_id);
CREATE INDEX IF NOT EXISTS idx_incident_evidence_user_id ON public.incident_evidence(user_id);
CREATE INDEX IF NOT EXISTS idx_incident_confirmations_incident ON public.incident_confirmations(incident_id);
CREATE INDEX IF NOT EXISTS idx_incident_verification_history_incident ON public.incident_verification_history(incident_id, created_at DESC);

-- 7. HELPER TRIGGERS: SEVERITY RANK + BACKEND DB CLASSIFICATION + AUDIT + CONFIRMATIONS
CREATE OR REPLACE FUNCTION public.sahaay_severity_rank(sev TEXT)
RETURNS INTEGER AS $$
BEGIN
    RETURN CASE lower(coalesce(sev, 'moderate'))
        WHEN 'severe' THEN 5
        WHEN 'critical' THEN 4
        WHEN 'high' THEN 3
        WHEN 'moderate' THEN 2
        ELSE 1
    END;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

CREATE OR REPLACE FUNCTION public.classify_and_guard_incident_insert()
RETURNS TRIGGER AS $$
DECLARE
    matched_rule public.incident_classification_rules%ROWTYPE;
    req_sev_rank INTEGER;
    combined_text TEXT;
    is_flood_ctx BOOLEAN := false;
    is_non_flood_water BOOLEAN := false;
    dup_id UUID;
BEGIN
    -- Never accept pre-verified / pre-resolved citizen inserts
    NEW.verified_by := NULL;
    NEW.verified_at := NULL;
    NEW.authority_notes := NULL;
    NEW.escalated_alert_id := NULL;
    NEW.confirm_count := 0;
    NEW.inaccurate_count := 0;
    NEW.worsened_count := 0;

    -- Spatial-temporal duplicate detection (~250m within last 2 hours)
    IF NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL AND NEW.duplicate_of_id IS NULL THEN
        SELECT i.id
        INTO dup_id
        FROM public.incidents i
        WHERE lower(i.category) = lower(NEW.category)
          AND i.status IN ('community_reported', 'pending_verification', 'verified', 'in_progress')
          AND i.created_at >= (now() - interval '2 hours')
          AND i.latitude IS NOT NULL
          AND i.longitude IS NOT NULL
          AND abs(i.latitude - NEW.latitude) <= 0.0025
          AND abs(i.longitude - NEW.longitude) <= 0.0025
        ORDER BY i.created_at ASC
        LIMIT 1;

        IF dup_id IS NOT NULL THEN
            NEW.duplicate_of_id := dup_id;
        END IF;
    END IF;

    -- Trust centralized backend service_role classification if status is already assigned
    IF auth.role() = 'service_role' AND NEW.status IN ('community_reported', 'pending_verification') THEN
        RETURN NEW;
    END IF;

    combined_text := lower(coalesce(NEW.title, '') || ' ' || coalesce(NEW.description, '') || ' ' || coalesce(NEW.supporting_info, '') || ' ' || coalesce(NEW.category, ''));
    is_non_flood_water := combined_text ~ '(water pipe|pipe burst|water tank|drinking water|water bottle|tap water|pothole filled with water|stagnant water in pothole|sewage leak)';
    is_flood_ctx := (NOT is_non_flood_water) AND (
        lower(NEW.category) IN (
            'flood', 'flash flood', 'rising river water', 'rising floodwater',
            'river overflow', 'residential flooding', 'water entering residential areas',
            'flooding near bridges', 'submerged bridges', 'severe waterlogging',
            'flood-related road blockage'
        )
        OR combined_text ~ '(flash flood|river overflow|river bank|riverbank|rising river|river water.*rising|flood ?water.*rising|water level.*rising|inundat|submerged bridge|flooded road|water entering.*(house|home|building|residential|shop))'
    );

    req_sev_rank := public.sahaay_severity_rank(NEW.severity);

    IF is_flood_ctx AND NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL THEN
        NEW.is_flood_related := true;
        NEW.requires_citizen_verification := false;
        NEW.requires_authority_approval := false;
        NEW.risk_classification := 'critical_disaster';
        NEW.status := 'community_reported';
        NEW.classification_rule_key := 'flood_emergency_auto_publish';
        NEW.authority_notified := true;
        NEW.threat_to_safety := true;
        NEW.immediate_public_awareness := true;
        RETURN NEW;
    END IF;

    SELECT *
    INTO matched_rule
    FROM public.incident_classification_rules r
    WHERE r.is_active = true
      AND lower(r.category_pattern) = lower(NEW.category)
      AND req_sev_rank >= public.sahaay_severity_rank(r.min_severity)
    ORDER BY r.priority_rank ASC
    LIMIT 1;

    IF FOUND THEN
        NEW.risk_classification := matched_rule.risk_classification;
        NEW.status := matched_rule.initial_status;
        NEW.classification_rule_key := matched_rule.rule_key;
        NEW.authority_notified := matched_rule.notify_authority_immediately;
        NEW.is_flood_related := matched_rule.public_map_visible;
        NEW.requires_citizen_verification := NOT matched_rule.public_map_visible;
        NEW.requires_authority_approval := NOT matched_rule.public_map_visible;
        IF matched_rule.public_map_visible THEN
            NEW.immediate_public_awareness := true;
        END IF;
    ELSE
        NEW.is_flood_related := false;
        NEW.requires_citizen_verification := true;
        NEW.requires_authority_approval := true;
        NEW.risk_classification := 'general_infrastructure';
        NEW.status := 'pending_verification';
        NEW.classification_rule_key := 'fallback_general';
        NEW.authority_notified := false;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_classify_incident_insert ON public.incidents;
CREATE TRIGGER trigger_classify_incident_insert
BEFORE INSERT ON public.incidents
FOR EACH ROW
EXECUTE FUNCTION public.classify_and_guard_incident_insert();

CREATE OR REPLACE FUNCTION public.audit_incident_status_change()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at := now();

    IF NEW.status IS DISTINCT FROM OLD.status
       OR NEW.last_revalidated_at IS DISTINCT FROM OLD.last_revalidated_at
    THEN
        IF NEW.status IN ('verified', 'resolved') THEN
            NEW.stale_flagged_at := NULL;
            NEW.last_revalidated_at := now();
        END IF;

        INSERT INTO public.incident_verification_history (
            incident_id,
            actor_id,
            actor_name,
            actor_role,
            action,
            previous_status,
            new_status,
            notes
        ) VALUES (
            NEW.id,
            auth.uid(),
            coalesce(NEW.verified_by, auth.jwt() -> 'user_metadata' ->> 'name', 'Authority Officer'),
            coalesce(auth.jwt() -> 'user_metadata' ->> 'role', 'AUTHORITY'),
            CASE
                WHEN NEW.status = OLD.status AND NEW.last_revalidated_at IS DISTINCT FROM OLD.last_revalidated_at THEN 'revalidated'
                WHEN NEW.escalated_alert_id IS DISTINCT FROM OLD.escalated_alert_id THEN 'escalated'
                ELSE NEW.status
            END,
            OLD.status,
            NEW.status,
            coalesce(NEW.authority_notes, '')
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_audit_incident_update ON public.incidents;
CREATE TRIGGER trigger_audit_incident_update
BEFORE UPDATE ON public.incidents
FOR EACH ROW
EXECUTE FUNCTION public.audit_incident_status_change();

CREATE OR REPLACE FUNCTION public.refresh_incident_confirmation_counts()
RETURNS TRIGGER AS $$
DECLARE
    target_incident_id UUID;
BEGIN
    target_incident_id := coalesce(NEW.incident_id, OLD.incident_id);
    UPDATE public.incidents
    SET
        confirm_count = (SELECT count(*) FROM public.incident_confirmations WHERE incident_id = target_incident_id AND vote_type = 'confirm'),
        inaccurate_count = (SELECT count(*) FROM public.incident_confirmations WHERE incident_id = target_incident_id AND vote_type = 'inaccurate'),
        worsened_count = (SELECT count(*) FROM public.incident_confirmations WHERE incident_id = target_incident_id AND vote_type = 'worsened'),
        stale_flagged_at = CASE
            WHEN (SELECT count(*) FROM public.incident_confirmations WHERE incident_id = target_incident_id AND vote_type = 'inaccurate') >= 2
            THEN coalesce(stale_flagged_at, now())
            ELSE stale_flagged_at
        END
    WHERE id = target_incident_id;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_refresh_confirmation_counts ON public.incident_confirmations;
CREATE TRIGGER trigger_refresh_confirmation_counts
AFTER INSERT OR UPDATE OR DELETE ON public.incident_confirmations
FOR EACH ROW
EXECUTE FUNCTION public.refresh_incident_confirmation_counts();

-- Revalidation/stale sweeper helper callable via RPC or pg_cron
CREATE OR REPLACE FUNCTION public.flag_stale_incidents(
    community_ttl INTERVAL DEFAULT interval '12 hours',
    verified_ttl INTERVAL DEFAULT interval '24 hours'
)
RETURNS INTEGER AS $$
DECLARE
    affected INTEGER;
BEGIN
    UPDATE public.incidents
    SET stale_flagged_at = now()
    WHERE stale_flagged_at IS NULL
      AND (
          (status = 'community_reported' AND coalesce(last_revalidated_at, created_at) < now() - community_ttl)
          OR (status IN ('verified', 'in_progress') AND coalesce(last_revalidated_at, verified_at, created_at) < now() - verified_ttl)
      );
    GET DIAGNOSTICS affected = ROW_COUNT;
    RETURN affected;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 8. ENABLE ROW LEVEL SECURITY (RLS)
ALTER TABLE public.incident_classification_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incidents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incident_evidence ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incident_confirmations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incident_verification_history ENABLE ROW LEVEL SECURITY;

-- 9. RLS POLICIES
-- Classification rules: all authenticated can read; ONLY authority can insert/update/delete
DROP POLICY IF EXISTS "Authenticated users read classification rules" ON public.incident_classification_rules;
CREATE POLICY "Authenticated users read classification rules"
ON public.incident_classification_rules
FOR SELECT
TO authenticated
USING (true);

DROP POLICY IF EXISTS "Authorities manage classification rules" ON public.incident_classification_rules;
CREATE POLICY "Authorities manage classification rules"
ON public.incident_classification_rules
FOR ALL
TO authenticated
USING (public.is_sahaay_authority())
WITH CHECK (public.is_sahaay_authority());

-- Incidents: Citizens see own reports + public map reports (never pending_verification/rejected of others); Authorities see all
DROP POLICY IF EXISTS "Citizens view own incidents and authorities view all" ON public.incidents;
DROP POLICY IF EXISTS "Citizens view own or public map incidents and authorities view all" ON public.incidents;
CREATE POLICY "Citizens view own or public map incidents and authorities view all"
ON public.incidents
FOR SELECT
TO authenticated
USING (
    auth.uid() = user_id
    OR status IN ('community_reported', 'verified', 'in_progress', 'resolved')
    OR public.is_sahaay_authority()
);

-- Citizens can insert ONLY their own reports without spoofing authority verification fields
DROP POLICY IF EXISTS "Citizens insert own incident reports" ON public.incidents;
CREATE POLICY "Citizens insert own incident reports"
ON public.incidents
FOR INSERT
TO authenticated
WITH CHECK (
    auth.uid() = user_id
    AND status IN ('pending_verification', 'community_reported', 'pending_review')
    AND verified_by IS NULL
    AND verified_at IS NULL
    AND authority_notes IS NULL
);

-- ONLY Authorities can update incident verification/status/notes/revalidation
DROP POLICY IF EXISTS "Authorities can update incidents" ON public.incidents;
CREATE POLICY "Authorities can update incidents"
ON public.incidents
FOR UPDATE
TO authenticated
USING (public.is_sahaay_authority())
WITH CHECK (public.is_sahaay_authority());

-- Incident evidence RLS
DROP POLICY IF EXISTS "Citizens view own evidence and authorities view all" ON public.incident_evidence;
DROP POLICY IF EXISTS "Citizens view accessible evidence and authorities view all" ON public.incident_evidence;
CREATE POLICY "Citizens view accessible evidence and authorities view all"
ON public.incident_evidence
FOR SELECT
TO authenticated
USING (
    auth.uid() = user_id
    OR public.is_sahaay_authority()
    OR EXISTS (
        SELECT 1 FROM public.incidents i
        WHERE i.id = incident_id
          AND i.status IN ('community_reported', 'verified', 'in_progress', 'resolved')
    )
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

-- Community confirmations RLS: 1 vote per user per visible incident
DROP POLICY IF EXISTS "Authenticated users read incident confirmations" ON public.incident_confirmations;
CREATE POLICY "Authenticated users read incident confirmations"
ON public.incident_confirmations
FOR SELECT
TO authenticated
USING (true);

DROP POLICY IF EXISTS "Users insert own incident confirmation" ON public.incident_confirmations;
CREATE POLICY "Users insert own incident confirmation"
ON public.incident_confirmations
FOR INSERT
TO authenticated
WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (
        SELECT 1 FROM public.incidents i
        WHERE i.id = incident_id
          AND i.status IN ('community_reported', 'verified', 'in_progress')
    )
);

DROP POLICY IF EXISTS "Users update own incident confirmation" ON public.incident_confirmations;
CREATE POLICY "Users update own incident confirmation"
ON public.incident_confirmations
FOR UPDATE
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

-- Verification history RLS: readable by authorities and incident reporter; immutable from clients
DROP POLICY IF EXISTS "View verification history for own or public incidents" ON public.incident_verification_history;
CREATE POLICY "View verification history for own or public incidents"
ON public.incident_verification_history
FOR SELECT
TO authenticated
USING (
    public.is_sahaay_authority()
    OR EXISTS (
        SELECT 1 FROM public.incidents i
        WHERE i.id = incident_id
          AND (i.user_id = auth.uid() OR i.status IN ('community_reported', 'verified', 'in_progress', 'resolved'))
    )
);

-- 10. PRIVATE STORAGE BUCKET: 'incident-evidence'
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'incident-evidence',
    'incident-evidence',
    false,
    5242880,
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
        OR public.is_sahaay_authority()
        OR EXISTS (
            SELECT 1 FROM public.incidents i
            WHERE i.photo_path = name
              AND i.status IN ('community_reported', 'verified', 'in_progress', 'resolved')
        )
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

-- 11. ENABLE REALTIME FOR INCIDENTS, CONFIRMATIONS, AND RULES
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.incidents;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.incident_confirmations;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.incident_classification_rules;
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;

-- 12. PROFILE ROLE IMMUTABILITY & SAFE PROFILE UPDATES (public.profiles)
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

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile"
ON public.profiles
FOR UPDATE
TO authenticated
USING (auth.uid() = id)
WITH CHECK (auth.uid() = id);
