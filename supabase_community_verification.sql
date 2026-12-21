-- =====================================================================
-- SAHAAY — COMMUNITY INCIDENT VERIFICATION & RESPONSE MIGRATION
-- =====================================================================
-- Run this idempotent additive migration in Supabase Dashboard -> SQL Editor
-- AFTER `supabase_incidents.sql` and `supabase_incident_notifications.sql`.
--
-- Reuses existing tables (NO duplicate tables created):
--   - public.incidents              (adds `community_verification_status`, `cannot_confirm_count`)
--   - public.incident_confirmations (extends `vote_type` to include `'cannot_confirm'`,
--                                    enforces 1 response per user, blocks self-confirmation,
--                                    supports updating previous response)
--   - public.citizen_notifications  (unchanged; already provisioned with RLS & Realtime)
--
-- Adds ONE tiny config table:
--   - public.incident_verification_config (single source of truth for threshold = 3)
--
-- Status preservation guarantee:
--   - Existing `incidents.status` ('community_reported', 'pending_verification', 'verified',
--     'in_progress', 'resolved', 'rejected') is kept 100% intact for backwards compatibility
--     with existing Authority App workflows.
--   - Additive `incidents.community_verification_status` tracks:
--       1. 'community_unverified'  -> Community Unverified
--       2. 'community_confirmed'   -> Community Confirmed (threshold reached)
--       3. 'officially_verified'   -> Officially Verified (authority role ONLY)
-- =====================================================================

-- 1. SINGLE SOURCE OF TRUTH: VERIFICATION THRESHOLD CONFIG
CREATE TABLE IF NOT EXISTS public.incident_verification_config (
    config_key TEXT PRIMARY KEY,
    int_value INTEGER NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO public.incident_verification_config (config_key, int_value, description)
VALUES (
    'community_confirm_threshold',
    3,
    'Minimum distinct citizen confirmations required to move an incident from community_unverified to community_confirmed.'
)
ON CONFLICT (config_key) DO NOTHING;

-- 2. ADDITIVE COLUMNS ON public.incidents
ALTER TABLE public.incidents
    ADD COLUMN IF NOT EXISTS cannot_confirm_count INTEGER NOT NULL DEFAULT 0;

ALTER TABLE public.incidents
    ADD COLUMN IF NOT EXISTS community_verification_status TEXT NOT NULL DEFAULT 'community_unverified';

ALTER TABLE public.incidents DROP CONSTRAINT IF EXISTS incidents_community_verification_status_check;
ALTER TABLE public.incidents ADD CONSTRAINT incidents_community_verification_status_check CHECK (
    community_verification_status IN (
        'community_unverified',
        'community_confirmed',
        'officially_verified'
    )
);

-- Backfill existing verified rows cleanly without disturbing other statuses
UPDATE public.incidents
SET community_verification_status = 'officially_verified'
WHERE status = 'verified'
  AND community_verification_status <> 'officially_verified';

CREATE INDEX IF NOT EXISTS idx_incidents_community_verif_status
    ON public.incidents(community_verification_status, created_at DESC);

-- 3. EXTEND EXISTING public.incident_confirmations TO SUPPORT 'cannot_confirm'
ALTER TABLE public.incident_confirmations DROP CONSTRAINT IF EXISTS incident_confirmations_vote_type_check;
ALTER TABLE public.incident_confirmations ADD CONSTRAINT incident_confirmations_vote_type_check CHECK (
    vote_type IN ('confirm', 'cannot_confirm', 'inaccurate', 'worsened')
);

-- Ensure 1 response per authenticated user per incident (idempotent safety check)
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'public.incident_confirmations'::regclass
          AND contype = 'u'
          AND conname = 'incident_confirmations_incident_id_user_id_key'
    ) THEN
        ALTER TABLE public.incident_confirmations
            ADD CONSTRAINT incident_confirmations_incident_id_user_id_key
            UNIQUE (incident_id, user_id);
    END IF;
EXCEPTION WHEN duplicate_table OR duplicate_object THEN
    NULL;
END $$;

-- 4. GUARD: BLOCK CITIZENS FROM SPOOFING VERIFICATION STATUS OR COUNTS ON public.incidents
CREATE OR REPLACE FUNCTION public.guard_incident_community_verification()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        -- Citizens can NEVER self-assign community_confirmed or officially_verified on insert
        IF auth.role() <> 'service_role' AND NOT public.is_sahaay_authority() THEN
            NEW.community_verification_status := 'community_unverified';
            NEW.cannot_confirm_count := 0;
        ELSIF NEW.status = 'verified' THEN
            NEW.community_verification_status := 'officially_verified';
        ELSE
            NEW.community_verification_status := coalesce(NEW.community_verification_status, 'community_unverified');
        END IF;
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        -- Authority transitioning status to verified grants officially_verified
        IF NEW.status = 'verified' AND (OLD.status IS DISTINCT FROM 'verified') THEN
            IF public.is_sahaay_authority() OR auth.role() = 'service_role' THEN
                NEW.community_verification_status := 'officially_verified';
            ELSE
                RAISE EXCEPTION 'Only authorized authorities may assign officially_verified status.';
            END IF;
        -- Block non-authority clients from forging officially_verified directly
        ELSIF NEW.community_verification_status = 'officially_verified'
              AND OLD.community_verification_status IS DISTINCT FROM 'officially_verified'
              AND NOT public.is_sahaay_authority()
              AND auth.role() <> 'service_role'
        THEN
            RAISE EXCEPTION 'Only authorized authorities may assign officially_verified status.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_guard_incident_community_verification ON public.incidents;
CREATE TRIGGER trigger_guard_incident_community_verification
BEFORE INSERT OR UPDATE ON public.incidents
FOR EACH ROW
EXECUTE FUNCTION public.guard_incident_community_verification();

-- 5. GUARD: PREVENT REPORTER FROM RESPONDING/CONFIRMING THEIR OWN INCIDENT
CREATE OR REPLACE FUNCTION public.guard_incident_confirmation_actor()
RETURNS TRIGGER AS $$
DECLARE
    reporter_id UUID;
    inc_status TEXT;
BEGIN
    SELECT i.user_id, i.status
    INTO reporter_id, inc_status
    FROM public.incidents i
    WHERE i.id = NEW.incident_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Incident not found.';
    END IF;

    IF inc_status NOT IN ('community_reported', 'verified', 'in_progress') THEN
        RAISE EXCEPTION 'Community verification is not available for incidents in status %.', inc_status;
    END IF;

    IF reporter_id = NEW.user_id THEN
        RAISE EXCEPTION 'The original reporter cannot confirm or respond to their own incident.';
    END IF;

    NEW.updated_at := now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_guard_incident_confirmation_actor ON public.incident_confirmations;
CREATE TRIGGER trigger_guard_incident_confirmation_actor
BEFORE INSERT OR UPDATE ON public.incident_confirmations
FOR EACH ROW
EXECUTE FUNCTION public.guard_incident_confirmation_actor();

-- 6. RECOMPUTE DISTINCT RESPONSE COUNTS & APPLY CONFIGURABLE THRESHOLD
CREATE OR REPLACE FUNCTION public.refresh_incident_confirmation_counts()
RETURNS TRIGGER AS $$
DECLARE
    target_incident_id UUID;
    v_confirm INTEGER;
    v_cannot_confirm INTEGER;
    v_inaccurate INTEGER;
    v_worsened INTEGER;
    v_threshold INTEGER := 3;
    v_status TEXT;
    v_comm_status TEXT;
BEGIN
    target_incident_id := coalesce(NEW.incident_id, OLD.incident_id);

    SELECT coalesce(int_value, 3)
    INTO v_threshold
    FROM public.incident_verification_config
    WHERE config_key = 'community_confirm_threshold'
    LIMIT 1;

    IF v_threshold < 1 THEN
        v_threshold := 3;
    END IF;

    SELECT
        count(DISTINCT user_id) FILTER (WHERE vote_type = 'confirm'),
        count(DISTINCT user_id) FILTER (WHERE vote_type = 'cannot_confirm'),
        count(DISTINCT user_id) FILTER (WHERE vote_type = 'inaccurate'),
        count(DISTINCT user_id) FILTER (WHERE vote_type = 'worsened')
    INTO v_confirm, v_cannot_confirm, v_inaccurate, v_worsened
    FROM public.incident_confirmations
    WHERE incident_id = target_incident_id;

    SELECT status, community_verification_status
    INTO v_status, v_comm_status
    FROM public.incidents
    WHERE id = target_incident_id;

    -- Never auto-assign officially_verified, never auto-hide/delete,
    -- and never treat cannot_confirm as proof an incident is false.
    UPDATE public.incidents
    SET
        confirm_count = v_confirm,
        cannot_confirm_count = v_cannot_confirm,
        inaccurate_count = v_inaccurate,
        worsened_count = v_worsened,
        community_verification_status = CASE
            WHEN v_status = 'verified' OR v_comm_status = 'officially_verified' THEN 'officially_verified'
            WHEN v_confirm >= v_threshold THEN 'community_confirmed'
            ELSE 'community_unverified'
        END,
        stale_flagged_at = CASE
            WHEN v_inaccurate >= 2 THEN coalesce(stale_flagged_at, now())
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

-- 7. HARDEN RLS ON public.incident_confirmations AND CONFIG TABLE
ALTER TABLE public.incident_verification_config ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users read verification config" ON public.incident_verification_config;
CREATE POLICY "Authenticated users read verification config"
ON public.incident_verification_config
FOR SELECT
TO authenticated
USING (true);

DROP POLICY IF EXISTS "Authorities manage verification config" ON public.incident_verification_config;
CREATE POLICY "Authorities manage verification config"
ON public.incident_verification_config
FOR ALL
TO authenticated
USING (public.is_sahaay_authority())
WITH CHECK (public.is_sahaay_authority());

-- Restrict SELECT so citizens only see their own response (not other citizens' user IDs).
-- Aggregate counts are read safely from public.incidents.
DROP POLICY IF EXISTS "Authenticated users read incident confirmations" ON public.incident_confirmations;
DROP POLICY IF EXISTS "Users read own incident confirmation and authorities read all" ON public.incident_confirmations;
CREATE POLICY "Users read own incident confirmation and authorities read all"
ON public.incident_confirmations
FOR SELECT
TO authenticated
USING (auth.uid() = user_id OR public.is_sahaay_authority());

DROP POLICY IF EXISTS "Users insert own incident confirmation" ON public.incident_confirmations;
CREATE POLICY "Users insert own incident confirmation"
ON public.incident_confirmations
FOR INSERT
TO authenticated
WITH CHECK (
    auth.uid() = user_id
    AND vote_type IN ('confirm', 'cannot_confirm', 'inaccurate', 'worsened')
    AND EXISTS (
        SELECT 1 FROM public.incidents i
        WHERE i.id = incident_id
          AND i.user_id <> auth.uid()
          AND i.status IN ('community_reported', 'verified', 'in_progress')
    )
);

DROP POLICY IF EXISTS "Users update own incident confirmation" ON public.incident_confirmations;
CREATE POLICY "Users update own incident confirmation"
ON public.incident_confirmations
FOR UPDATE
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (
    auth.uid() = user_id
    AND vote_type IN ('confirm', 'cannot_confirm', 'inaccurate', 'worsened')
    AND EXISTS (
        SELECT 1 FROM public.incidents i
        WHERE i.id = incident_id
          AND i.user_id <> auth.uid()
          AND i.status IN ('community_reported', 'verified', 'in_progress')
    )
);
