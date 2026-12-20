-- =====================================================================
-- SAHAAY — TALUKA-BASED COMMUNITY INCIDENT NOTIFICATIONS & FCM QUEUE
-- =====================================================================
-- Run this idempotent additive migration in Supabase Dashboard -> SQL Editor
-- AFTER `supabase_incidents.sql`.
--
-- Provisions:
--   1. public.taluka_boundaries       (coordinate -> taluka polygon/centroid lookup)
--   2. public.citizen_notifications   (persistent per-citizen alert inbox, strict RLS)
--   3. public.citizen_device_tokens   (per-user FCM push token registration, strict RLS)
--   4. public.fcm_dispatch_queue      (retryable server-side FCM outbox, service_role only)
--   5. Pure PL/pgSQL point-in-polygon + Haversine taluka resolver (no PostGIS required)
--   6. AFTER INSERT/UPDATE transactional trigger on public.incidents that:
--        - resolves affected taluka from incident GPS coordinates (NOT reporter profile)
--        - notifies ONLY registered citizens in the affected taluka
--        - fires ONLY for `community_reported` disaster reports and verified hazards
--        - NEVER fires for `pending_verification` civic complaints (potholes, streetlights)
--   7. Supabase Realtime publication for public.citizen_notifications
-- =====================================================================

-- 1. TALUKA BOUNDARIES (Data-driven; populate official GeoJSON polygons or centroids)
CREATE TABLE IF NOT EXISTS public.taluka_boundaries (
    taluka_id TEXT PRIMARY KEY,
    taluka_name TEXT UNIQUE NOT NULL,
    centroid_lat DOUBLE PRECISION,
    centroid_lng DOUBLE PRECISION,
    boundary_geojson JSONB,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. CITIZEN NOTIFICATIONS (Persistent per-recipient inbox)
CREATE TABLE IF NOT EXISTS public.citizen_notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    incident_id UUID NOT NULL REFERENCES public.incidents(id) ON DELETE CASCADE,
    recipient_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    taluka TEXT NOT NULL,
    title TEXT NOT NULL,
    message TEXT NOT NULL,
    incident_category TEXT NOT NULL,
    severity TEXT NOT NULL DEFAULT 'Moderate',
    priority TEXT NOT NULL DEFAULT 'community_alert' CHECK (
        priority IN ('emergency_alert', 'community_alert', 'authority_update')
    ),
    status_snapshot TEXT NOT NULL DEFAULT 'community_reported',
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    is_read BOOLEAN NOT NULL DEFAULT false,
    read_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (incident_id, recipient_user_id)
);

CREATE INDEX IF NOT EXISTS idx_citizen_notifications_recipient_created
    ON public.citizen_notifications(recipient_user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_citizen_notifications_unread
    ON public.citizen_notifications(recipient_user_id, is_read)
    WHERE is_read = false;
CREATE INDEX IF NOT EXISTS idx_citizen_notifications_incident
    ON public.citizen_notifications(incident_id);
CREATE INDEX IF NOT EXISTS idx_citizen_notifications_taluka
    ON public.citizen_notifications(taluka, created_at DESC);

-- 3. DEVICE PUSH TOKENS (Firebase Cloud Messaging)
CREATE TABLE IF NOT EXISTS public.citizen_device_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    fcm_token TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'android' CHECK (
        platform IN ('android', 'ios', 'web')
    ),
    taluka TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, fcm_token)
);

CREATE INDEX IF NOT EXISTS idx_citizen_device_tokens_user
    ON public.citizen_device_tokens(user_id);

-- 4. RETRYABLE FCM DISPATCH QUEUE (Service-role / Edge Function worker only)
CREATE TABLE IF NOT EXISTS public.fcm_dispatch_queue (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    notification_id UUID UNIQUE NOT NULL REFERENCES public.citizen_notifications(id) ON DELETE CASCADE,
    recipient_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    incident_id UUID NOT NULL REFERENCES public.incidents(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (
        status IN ('pending', 'processing', 'sent', 'failed')
    ),
    attempt_count INTEGER NOT NULL DEFAULT 0,
    last_error TEXT,
    next_retry_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_fcm_dispatch_pending
    ON public.fcm_dispatch_queue(status, next_retry_at ASC)
    WHERE status = 'pending';

-- 5. PURE PL/PGSQL POINT-IN-POLYGON & TALUKA COORDINATE RESOLVER
CREATE OR REPLACE FUNCTION public.sahaay_point_in_ring(
    p_lat DOUBLE PRECISION,
    p_lng DOUBLE PRECISION,
    p_ring JSONB
)
RETURNS BOOLEAN AS $$
DECLARE
    n INTEGER;
    i INTEGER;
    j INTEGER;
    inside BOOLEAN := false;
    xi DOUBLE PRECISION;
    yi DOUBLE PRECISION;
    xj DOUBLE PRECISION;
    yj DOUBLE PRECISION;
BEGIN
    IF p_ring IS NULL OR jsonb_typeof(p_ring) <> 'array' THEN
        RETURN false;
    END IF;
    n := jsonb_array_length(p_ring);
    IF n < 3 THEN
        RETURN false;
    END IF;
    j := n - 1;
    FOR i IN 0..(n - 1) LOOP
        -- GeoJSON coordinate order is [longitude, latitude]
        xi := (p_ring -> i ->> 0)::DOUBLE PRECISION;
        yi := (p_ring -> i ->> 1)::DOUBLE PRECISION;
        xj := (p_ring -> j ->> 0)::DOUBLE PRECISION;
        yj := (p_ring -> j ->> 1)::DOUBLE PRECISION;
        IF ((yi > p_lat) <> (yj > p_lat))
           AND (p_lng < (xj - xi) * (p_lat - yi) / NULLIF(yj - yi, 0) + xi)
        THEN
            inside := NOT inside;
        END IF;
        j := i;
    END LOOP;
    RETURN inside;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

CREATE OR REPLACE FUNCTION public.sahaay_point_in_geojson(
    p_lat DOUBLE PRECISION,
    p_lng DOUBLE PRECISION,
    p_geom JSONB
)
RETURNS BOOLEAN AS $$
DECLARE
    geom_type TEXT;
    coords JSONB;
    poly JSONB;
    ring_idx INTEGER;
    in_outer BOOLEAN;
    in_hole BOOLEAN;
BEGIN
    IF p_geom IS NULL OR jsonb_typeof(p_geom) <> 'object' THEN
        RETURN false;
    END IF;
    geom_type := lower(coalesce(p_geom ->> 'type', ''));
    coords := p_geom -> 'coordinates';
    IF coords IS NULL OR jsonb_typeof(coords) <> 'array' THEN
        RETURN false;
    END IF;

    IF geom_type = 'polygon' THEN
        IF jsonb_array_length(coords) = 0 THEN
            RETURN false;
        END IF;
        in_outer := public.sahaay_point_in_ring(p_lat, p_lng, coords -> 0);
        IF NOT in_outer THEN
            RETURN false;
        END IF;
        FOR ring_idx IN 1..(jsonb_array_length(coords) - 1) LOOP
            in_hole := public.sahaay_point_in_ring(p_lat, p_lng, coords -> ring_idx);
            IF in_hole THEN
                RETURN false;
            END IF;
        END LOOP;
        RETURN true;
    ELSIF geom_type = 'multipolygon' THEN
        FOR poly IN SELECT jsonb_array_elements(coords) LOOP
            IF jsonb_array_length(poly) > 0
               AND public.sahaay_point_in_ring(p_lat, p_lng, poly -> 0)
            THEN
                in_hole := false;
                FOR ring_idx IN 1..(jsonb_array_length(poly) - 1) LOOP
                    IF public.sahaay_point_in_ring(p_lat, p_lng, poly -> ring_idx) THEN
                        in_hole := true;
                        EXIT;
                    END IF;
                END LOOP;
                IF NOT in_hole THEN
                    RETURN true;
                END IF;
            END IF;
        END LOOP;
    END IF;

    RETURN false;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

CREATE OR REPLACE FUNCTION public.sahaay_haversine_km(
    lat1 DOUBLE PRECISION,
    lon1 DOUBLE PRECISION,
    lat2 DOUBLE PRECISION,
    lon2 DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION AS $$
DECLARE
    r CONSTANT DOUBLE PRECISION := 6371.0;
    dlat DOUBLE PRECISION := radians(lat2 - lat1);
    dlon DOUBLE PRECISION := radians(lon2 - lon1);
    a DOUBLE PRECISION;
BEGIN
    a := sin(dlat / 2)^2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(dlon / 2)^2;
    RETURN r * 2 * atan2(sqrt(a), sqrt(greatest(0.0, 1.0 - a)));
END;
$$ LANGUAGE plpgsql IMMUTABLE;

CREATE OR REPLACE FUNCTION public.resolve_taluka_from_coordinates(
    p_lat DOUBLE PRECISION,
    p_lng DOUBLE PRECISION,
    p_fallback_taluka TEXT DEFAULT NULL
)
RETURNS TEXT AS $$
DECLARE
    matched_taluka TEXT;
BEGIN
    IF p_lat IS NULL OR p_lng IS NULL OR (p_lat = 0 AND p_lng = 0) THEN
        RETURN NULLIF(trim(coalesce(p_fallback_taluka, '')), '');
    END IF;

    -- 1. Authoritative boundary polygon containment check (if GeoJSON polygons are populated)
    SELECT tb.taluka_name
    INTO matched_taluka
    FROM public.taluka_boundaries tb
    WHERE tb.boundary_geojson IS NOT NULL
      AND public.sahaay_point_in_geojson(p_lat, p_lng, tb.boundary_geojson)
    LIMIT 1;

    IF matched_taluka IS NOT NULL THEN
        RETURN matched_taluka;
    END IF;

    -- 2. Nearest centroid lookup from DB table (never trusting reporter profile taluka blindly)
    SELECT tb.taluka_name
    INTO matched_taluka
    FROM public.taluka_boundaries tb
    WHERE tb.centroid_lat IS NOT NULL
      AND tb.centroid_lng IS NOT NULL
    ORDER BY public.sahaay_haversine_km(p_lat, p_lng, tb.centroid_lat, tb.centroid_lng) ASC
    LIMIT 1;

    IF matched_taluka IS NOT NULL THEN
        RETURN matched_taluka;
    END IF;

    -- 3. Fallback only when taluka_boundaries has not been seeded yet
    RETURN NULLIF(trim(coalesce(p_fallback_taluka, '')), '');
END;
$$ LANGUAGE plpgsql STABLE;

-- 6. GUARD: PREVENT CLIENTS FROM MUTATING NOTIFICATION FIELDS OTHER THAN READ STATUS
CREATE OR REPLACE FUNCTION public.guard_citizen_notification_update()
RETURNS TRIGGER AS $$
BEGIN
    IF auth.role() <> 'service_role' THEN
        IF NEW.incident_id IS DISTINCT FROM OLD.incident_id
           OR NEW.recipient_user_id IS DISTINCT FROM OLD.recipient_user_id
           OR NEW.taluka IS DISTINCT FROM OLD.taluka
           OR NEW.title IS DISTINCT FROM OLD.title
           OR NEW.message IS DISTINCT FROM OLD.message
           OR NEW.incident_category IS DISTINCT FROM OLD.incident_category
           OR NEW.priority IS DISTINCT FROM OLD.priority
        THEN
            RAISE EXCEPTION 'Only read status may be updated by citizens.';
        END IF;
        IF NEW.is_read = true AND OLD.is_read = false THEN
            NEW.read_at := coalesce(NEW.read_at, now());
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_guard_citizen_notification_update ON public.citizen_notifications;
CREATE TRIGGER trigger_guard_citizen_notification_update
BEFORE UPDATE ON public.citizen_notifications
FOR EACH ROW
EXECUTE FUNCTION public.guard_citizen_notification_update();

-- 7. TRANSACTIONAL TALUKA-BASED FAN-OUT TRIGGER ON public.incidents
CREATE OR REPLACE FUNCTION public.fanout_incident_citizen_notifications()
RETURNS TRIGGER AS $$
DECLARE
    should_notify BOOLEAN := false;
    affected_taluka TEXT;
    notif_title TEXT;
    notif_message TEXT;
    notif_priority TEXT;
    profile_row RECORD;
    inserted_notif_id UUID;
BEGIN
    -- Strictly require valid GPS coordinates before creating location-based alerts
    IF NEW.latitude IS NULL OR NEW.longitude IS NULL OR (NEW.latitude = 0 AND NEW.longitude = 0) THEN
        RETURN NEW;
    END IF;

    -- Module 5 priority rule:
    --   - INSERT: notify immediately ONLY for `community_reported` disaster reports.
    --   - UPDATE: notify when authority verifies an active/flood hazard.
    --   - NEVER notify for `pending_verification` or `rejected` civic complaints (potholes, streetlights).
    IF TG_OP = 'INSERT' AND NEW.status = 'community_reported' THEN
        should_notify := true;
        notif_priority := 'community_alert';
        notif_title := format('%s Reported in %s (Unverified)', NEW.category, coalesce(NEW.taluka, 'your area'));
        notif_message := format(
            'Citizen Report – Unverified: %s near %s. Open the map to inspect the exact location and stay cautious.',
            coalesce(NULLIF(trim(NEW.title), ''), NEW.category),
            coalesce(NULLIF(trim(NEW.location), ''), 'reported GPS location')
        );
    ELSIF TG_OP = 'UPDATE'
          AND NEW.status = 'verified'
          AND OLD.status IS DISTINCT FROM 'verified'
          AND (
              coalesce(NEW.is_flood_related, false) = true
              OR NEW.risk_classification = 'critical_disaster'
              OR coalesce(NEW.immediate_public_awareness, false) = true
          )
    THEN
        should_notify := true;
        notif_priority := 'emergency_alert';
        notif_title := format('Verified Alert: %s in %s', NEW.category, coalesce(NEW.taluka, 'your area'));
        notif_message := format(
            'Authority verified %s near %s. Open the map for exact location and response details.',
            coalesce(NULLIF(trim(NEW.title), ''), NEW.category),
            coalesce(NULLIF(trim(NEW.location), ''), 'reported GPS location')
        );
    END IF;

    IF NOT should_notify THEN
        RETURN NEW;
    END IF;

    -- Determine affected taluka strictly from incident GPS coordinates, not reporter profile
    affected_taluka := public.resolve_taluka_from_coordinates(
        NEW.latitude,
        NEW.longitude,
        NEW.taluka
    );
    IF affected_taluka IS NULL OR trim(affected_taluka) = '' THEN
        RETURN NEW;
    END IF;

    -- Keep notification title synchronized with coordinate-resolved taluka
    IF TG_OP = 'INSERT' THEN
        notif_title := format('%s Reported in %s (Unverified)', NEW.category, affected_taluka);
    ELSE
        notif_title := format('Verified Alert: %s in %s', NEW.category, affected_taluka);
    END IF;

    -- Fan out strictly to registered citizen profiles belonging to the affected taluka
    FOR profile_row IN
        SELECT p.id
        FROM public.profiles p
        WHERE lower(trim(coalesce(p.taluka, ''))) = lower(trim(affected_taluka))
          AND lower(coalesce(p.role, 'resident')) NOT IN (
              'district_authority', 'taluka_authority', 'authority', 'admin'
          )
    LOOP
        inserted_notif_id := NULL;
        INSERT INTO public.citizen_notifications (
            incident_id,
            recipient_user_id,
            taluka,
            title,
            message,
            incident_category,
            severity,
            priority,
            status_snapshot,
            latitude,
            longitude,
            is_read
        ) VALUES (
            NEW.id,
            profile_row.id,
            affected_taluka,
            notif_title,
            notif_message,
            NEW.category,
            coalesce(NEW.severity, 'Moderate'),
            notif_priority,
            NEW.status,
            NEW.latitude,
            NEW.longitude,
            false
        )
        ON CONFLICT (incident_id, recipient_user_id) DO NOTHING
        RETURNING id INTO inserted_notif_id;

        IF inserted_notif_id IS NOT NULL THEN
            INSERT INTO public.fcm_dispatch_queue (
                notification_id,
                recipient_user_id,
                incident_id,
                status
            ) VALUES (
                inserted_notif_id,
                profile_row.id,
                NEW.id,
                'pending'
            )
            ON CONFLICT (notification_id) DO NOTHING;
        END IF;
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_fanout_incident_citizen_notifications ON public.incidents;
CREATE TRIGGER trigger_fanout_incident_citizen_notifications
AFTER INSERT OR UPDATE OF status ON public.incidents
FOR EACH ROW
EXECUTE FUNCTION public.fanout_incident_citizen_notifications();

-- 8. ROW LEVEL SECURITY (RLS)
ALTER TABLE public.taluka_boundaries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.citizen_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.citizen_device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fcm_dispatch_queue ENABLE ROW LEVEL SECURITY;

-- Taluka boundaries: read-only for authenticated users; write restricted to service_role/authority
DROP POLICY IF EXISTS "Authenticated users read taluka boundaries" ON public.taluka_boundaries;
CREATE POLICY "Authenticated users read taluka boundaries"
ON public.taluka_boundaries
FOR SELECT
TO authenticated
USING (true);

DROP POLICY IF EXISTS "Authorities manage taluka boundaries" ON public.taluka_boundaries;
CREATE POLICY "Authorities manage taluka boundaries"
ON public.taluka_boundaries
FOR ALL
TO authenticated
USING (public.is_sahaay_authority())
WITH CHECK (public.is_sahaay_authority());

-- Citizen notifications: recipients can ONLY read and mark-read their own rows.
-- NO client INSERT or DELETE policy — recipients cannot be spoofed from Flutter!
DROP POLICY IF EXISTS "Citizens view own notifications" ON public.citizen_notifications;
CREATE POLICY "Citizens view own notifications"
ON public.citizen_notifications
FOR SELECT
TO authenticated
USING (auth.uid() = recipient_user_id);

DROP POLICY IF EXISTS "Citizens mark own notifications read" ON public.citizen_notifications;
CREATE POLICY "Citizens mark own notifications read"
ON public.citizen_notifications
FOR UPDATE
TO authenticated
USING (auth.uid() = recipient_user_id)
WITH CHECK (auth.uid() = recipient_user_id);

-- Device push tokens: users manage ONLY their own FCM tokens
DROP POLICY IF EXISTS "Citizens manage own device tokens" ON public.citizen_device_tokens;
CREATE POLICY "Citizens manage own device tokens"
ON public.citizen_device_tokens
FOR ALL
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

-- FCM dispatch queue: no client policies (service_role / Edge Function worker only)

-- 9. ENABLE SUPABASE REALTIME FOR CITIZEN NOTIFICATIONS
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.citizen_notifications;
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;
