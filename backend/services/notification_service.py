"""
Taluka-Based Community Incident Notification & Coordinate Resolution Service.

Reuses existing `TALUKAS` coordinates from `ml_service.py` and optionally
loads the existing `TOWN_TO_TALUKA` dictionary from `frontend/src/utils/townMap.js`
(read-only) so no duplicate hardcoded taluka mappings are introduced.

Enforces:
- Coordinate-based affected-taluka resolution (never blindly trusting reporter profile).
- Strict alert priority: immediate community alerts ONLY for flood/active disaster
  reports (`community_reported`) or authority-verified hazards; NEVER for ordinary
  civic complaints (`pending_verification`: potholes, broken streetlights, etc.).
- Idempotent per `(incident_id, recipient_user_id)` notification persistence.
- Optional server-side FCM push hook when credentials are present in server env.
"""

from __future__ import annotations

import logging
import math
import os
import re
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional

import httpx

logger = logging.getLogger("sahaay.notifications")

# In-memory fallback stores for local/test environments when Supabase service_role is absent.
CITIZEN_NOTIFICATIONS_STORE: List[Dict[str, Any]] = []
CITIZEN_PROFILES_CACHE: List[Dict[str, Any]] = []
CITIZEN_DEVICE_TOKENS_STORE: Dict[str, List[Dict[str, Any]]] = {}

_AUTHORITY_ROLES = {"district_authority", "taluka_authority", "authority", "admin"}


def _haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


def _load_existing_town_map() -> Dict[str, str]:
    """Reads the existing TOWN_TO_TALUKA dictionary from frontend/src/utils/townMap.js."""
    candidates = [
        Path(__file__).resolve().parents[2] / "frontend" / "src" / "utils" / "townMap.js",
    ]
    for path in candidates:
        if not path.is_file():
            continue
        try:
            text = path.read_text(encoding="utf-8")
            pairs = re.findall(r"'([^']+)'\s*:\s*'([^']+)'", text)
            if pairs:
                return {k.strip().lower(): v.strip() for k, v in pairs}
        except Exception as exc:
            logger.debug("Unable to read townMap.js: %s", exc)
    return {}


_TOWN_TO_TALUKA: Dict[str, str] = _load_existing_town_map()


def _canonical_taluka_name(candidate: str, talukas: List[Dict[str, Any]]) -> Optional[str]:
    low = (candidate or "").strip().lower()
    if not low:
        return None
    for t in talukas:
        name = str(t.get("name") or "").strip()
        tid = str(t.get("id") or "").strip().lower()
        if low == name.lower() or low == tid:
            return name
    return None


def _point_in_ring(lat: float, lng: float, ring: List[Any]) -> bool:
    if not isinstance(ring, list) or len(ring) < 3:
        return False
    inside = False
    j = len(ring) - 1
    for i in range(len(ring)):
        pt_i = ring[i]
        pt_j = ring[j]
        if not (isinstance(pt_i, (list, tuple)) and isinstance(pt_j, (list, tuple)) and len(pt_i) >= 2 and len(pt_j) >= 2):
            j = i
            continue
        xi, yi = float(pt_i[0]), float(pt_i[1])
        xj, yj = float(pt_j[0]), float(pt_j[1])
        denom = yj - yi
        if ((yi > lat) != (yj > lat)) and (denom != 0.0) and (lng < (xj - xi) * (lat - yi) / denom + xi):
            inside = not inside
        j = i
    return inside


def _point_in_geojson(lat: float, lng: float, geom: Dict[str, Any]) -> bool:
    if not isinstance(geom, dict):
        return False
    gtype = str(geom.get("type") or "").lower()
    coords = geom.get("coordinates")
    if not isinstance(coords, list) or not coords:
        return False
    if gtype == "polygon":
        if not _point_in_ring(lat, lng, coords[0]):
            return False
        return not any(_point_in_ring(lat, lng, hole) for hole in coords[1:])
    if gtype == "multipolygon":
        for poly in coords:
            if isinstance(poly, list) and poly and _point_in_ring(lat, lng, poly[0]):
                if not any(_point_in_ring(lat, lng, hole) for hole in poly[1:]):
                    return True
    return False


def resolve_taluka_from_coordinates(
    *,
    lat: Optional[float],
    lon: Optional[float],
    talukas: List[Dict[str, Any]],
    reverse_geocode_data: Optional[Dict[str, Any]] = None,
    boundary_polygons: Optional[List[Dict[str, Any]]] = None,
    fallback_taluka: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Determines the affected taluka strictly from GPS coordinates and existing
    geographic data (polygons -> administrative reverse geocode -> nearest existing
    TALUKAS reference coordinate). Never blindly trusts the reporter profile taluka.
    """
    has_valid_coords = (
        lat is not None
        and lon is not None
        and math.isfinite(float(lat))
        and math.isfinite(float(lon))
        and not (float(lat) == 0.0 and float(lon) == 0.0)
        and -90.0 <= float(lat) <= 90.0
        and -180.0 <= float(lon) <= 180.0
    )

    if not has_valid_coords:
        canonical = _canonical_taluka_name(fallback_taluka or "", talukas) or (fallback_taluka or "")
        return {"taluka": canonical, "source": "fallback_no_coords", "distance_km": None}

    lat_f = float(lat)
    lon_f = float(lon)

    # 1. Authoritative boundary polygons if supplied (e.g. loaded from Supabase taluka_boundaries)
    if boundary_polygons:
        for row in boundary_polygons:
            geom = row.get("boundary_geojson") or row.get("geometry")
            name = _canonical_taluka_name(str(row.get("taluka_name") or row.get("name") or ""), talukas) or str(
                row.get("taluka_name") or row.get("name") or ""
            )
            if name and isinstance(geom, dict) and _point_in_geojson(lat_f, lon_f, geom):
                return {"taluka": name, "source": "boundary_polygon", "distance_km": None}

    # 2. Reverse-geocode administrative boundary lookup (reusing existing townMap.js & TALUKAS names)
    if isinstance(reverse_geocode_data, dict):
        address = reverse_geocode_data.get("address") or {}
        if isinstance(address, dict):
            # Prefer specific administrative keys first
            admin_parts = [
                str(address.get(k) or "")
                for k in ("county", "suburb", "town", "village", "city", "state_district")
            ]
            admin_parts.append(str(reverse_geocode_data.get("display_name") or ""))
            combined = " ".join(admin_parts).lower()

            for town, mapped_taluka in _TOWN_TO_TALUKA.items():
                if re.search(rf"\b{re.escape(town)}\b", combined):
                    canon = _canonical_taluka_name(mapped_taluka, talukas) or mapped_taluka
                    return {"taluka": canon, "source": "reverse_geocode_town", "distance_km": None}

            for t in talukas:
                t_name = str(t.get("name") or "").strip()
                if t_name and re.search(rf"\b{re.escape(t_name.lower())}\b", combined):
                    return {"taluka": t_name, "source": "reverse_geocode_admin", "distance_km": None}

    # 3. Nearest existing TALUKAS coordinate via Haversine distance
    best_taluka: Optional[str] = None
    best_dist = float("inf")
    for t in talukas:
        t_lat = t.get("lat")
        t_lon = t.get("long")
        t_name = str(t.get("name") or "").strip()
        if t_lat is None or t_lon is None or not t_name:
            continue
        dist = _haversine_km(lat_f, lon_f, float(t_lat), float(t_lon))
        if dist < best_dist:
            best_dist = dist
            best_taluka = t_name

    if best_taluka:
        return {
            "taluka": best_taluka,
            "source": "nearest_taluka_centroid",
            "distance_km": round(best_dist, 2),
        }

    canonical = _canonical_taluka_name(fallback_taluka or "", talukas) or (fallback_taluka or "")
    return {"taluka": canonical, "source": "fallback", "distance_km": None}


def is_incident_eligible_for_community_notification(incident: Dict[str, Any]) -> bool:
    """
    Module 5 priority enforcement:
    - Immediate community alerts ONLY for flood/active disaster reports (`community_reported`)
      or authority-verified hazard escalations.
    - Ordinary civic complaints (`pending_verification`, `rejected`) NEVER alert citizens.
    """
    status = str(incident.get("status") or "").strip().lower()
    if status == "community_reported":
        return True
    if status == "verified" and (
        incident.get("is_flood_related") is True
        or str(incident.get("risk_classification") or "").lower() == "critical_disaster"
        or incident.get("immediate_public_awareness") is True
    ):
        return True
    return False


def create_community_notifications_for_incident(
    *,
    incident: Dict[str, Any],
    affected_taluka: str,
    citizen_profiles: Optional[List[Dict[str, Any]]] = None,
) -> List[Dict[str, Any]]:
    """
    Creates idempotent persistent in-memory citizen notification records for registered
    citizens whose profile taluka matches `affected_taluka` (excluding authority accounts).
    """
    if not is_incident_eligible_for_community_notification(incident):
        return []

    target_taluka = (affected_taluka or "").strip()
    if not target_taluka:
        return []

    incident_id = str(incident.get("id") or "").strip()
    if not incident_id:
        return []

    status = str(incident.get("status") or "community_reported").lower()
    category = str(incident.get("category") or "Flood").strip()
    title_raw = str(incident.get("title") or category).strip()
    location_note = str(incident.get("location") or "reported GPS location").strip()
    severity = str(incident.get("severity") or "Moderate").strip()
    is_unverified = status == "community_reported"

    priority = "community_alert" if is_unverified else "emergency_alert"
    notif_title = (
        f"{category} Reported in {target_taluka} (Unverified)"
        if is_unverified
        else f"Verified Alert: {category} in {target_taluka}"
    )
    notif_message = (
        f"Citizen Report – Unverified: {title_raw} near {location_note}. "
        f"Open the map to inspect the exact location and stay cautious."
        if is_unverified
        else f"Authority verified {title_raw} near {location_note}. "
        f"Open the map for exact location and response details."
    )

    profiles = citizen_profiles if citizen_profiles is not None else CITIZEN_PROFILES_CACHE
    now_iso = datetime.now(timezone.utc).isoformat()
    created: List[Dict[str, Any]] = []

    existing_keys = {
        (str(n.get("incident_id")), str(n.get("recipient_user_id")))
        for n in CITIZEN_NOTIFICATIONS_STORE
    }

    for profile in profiles:
        user_id = str(profile.get("id") or profile.get("user_id") or "").strip()
        prof_taluka = str(profile.get("taluka") or "").strip()
        prof_role = str(profile.get("role") or "resident").strip().lower()
        if not user_id or prof_role in _AUTHORITY_ROLES:
            continue
        if prof_taluka.lower() != target_taluka.lower():
            continue
        if (incident_id, user_id) in existing_keys:
            continue

        record = {
            "id": str(uuid.uuid4()),
            "incident_id": incident_id,
            "recipient_user_id": user_id,
            "taluka": target_taluka,
            "title": notif_title,
            "message": notif_message,
            "incident_category": category,
            "severity": severity,
            "priority": priority,
            "status_snapshot": status,
            "latitude": incident.get("latitude"),
            "longitude": incident.get("longitude"),
            "is_read": False,
            "read_at": None,
            "created_at": now_iso,
        }
        CITIZEN_NOTIFICATIONS_STORE.insert(0, record)
        existing_keys.add((incident_id, user_id))
        created.append(record)

    return created


def register_device_token(
    *,
    user_id: str,
    fcm_token: str,
    platform: str = "android",
    taluka: Optional[str] = None,
) -> Dict[str, Any]:
    clean_uid = (user_id or "").strip()
    clean_tok = (fcm_token or "").strip()
    if not clean_uid or not clean_tok:
        raise ValueError("user_id and fcm_token are required.")
    tokens = CITIZEN_DEVICE_TOKENS_STORE.setdefault(clean_uid, [])
    now_iso = datetime.now(timezone.utc).isoformat()
    for entry in tokens:
        if entry.get("fcm_token") == clean_tok:
            entry["platform"] = platform
            entry["taluka"] = taluka or entry.get("taluka")
            entry["updated_at"] = now_iso
            return dict(entry)
    record = {
        "user_id": clean_uid,
        "fcm_token": clean_tok,
        "platform": platform,
        "taluka": taluka,
        "updated_at": now_iso,
    }
    tokens.append(record)
    return dict(record)


def get_citizen_notifications(
    *,
    user_id: Optional[str] = None,
    taluka: Optional[str] = None,
    unread_only: bool = False,
) -> List[Dict[str, Any]]:
    results = []
    for n in CITIZEN_NOTIFICATIONS_STORE:
        if user_id and str(n.get("recipient_user_id")) != str(user_id):
            continue
        if taluka and str(n.get("taluka") or "").lower() != taluka.strip().lower():
            continue
        if unread_only and n.get("is_read") is True:
            continue
        results.append(dict(n))
    return results


def mark_citizen_notification_read(
    *,
    notification_id: str,
    user_id: str,
) -> Optional[Dict[str, Any]]:
    for n in CITIZEN_NOTIFICATIONS_STORE:
        if str(n.get("id")) == str(notification_id) and str(n.get("recipient_user_id")) == str(user_id):
            n["is_read"] = True
            n["read_at"] = datetime.now(timezone.utc).isoformat()
            return dict(n)
    return None


async def dispatch_fcm_notifications(
    client: httpx.AsyncClient,
    notifications: List[Dict[str, Any]],
) -> Dict[str, Any]:
    """
    Best-effort FCM push dispatch using server-only environment configuration.
    Never exposes server credentials to client apps and degrades gracefully when
    `FCM_SERVER_KEY` is not configured.
    """
    server_key = os.getenv("FCM_SERVER_KEY", "").strip()
    if not server_key:
        return {"dispatched": 0, "reason": "fcm_not_configured"}
    if not notifications:
        return {"dispatched": 0, "reason": "no_recipients"}

    dispatched = 0
    errors = 0
    headers = {
        "Authorization": f"key={server_key}",
        "Content-Type": "application/json",
    }
    for notif in notifications:
        uid = str(notif.get("recipient_user_id") or "")
        tokens = CITIZEN_DEVICE_TOKENS_STORE.get(uid, [])
        for entry in tokens:
            token = entry.get("fcm_token")
            if not token:
                continue
            try:
                res = await client.post(
                    "https://fcm.googleapis.com/fcm/send",
                    headers=headers,
                    json={
                        "to": token,
                        "notification": {
                            "title": notif.get("title"),
                            "body": notif.get("message"),
                        },
                        "data": {
                            "type": "incident_alert",
                            "notification_id": notif.get("id"),
                            "incident_id": notif.get("incident_id"),
                            "taluka": notif.get("taluka"),
                            "latitude": str(notif.get("latitude") or ""),
                            "longitude": str(notif.get("longitude") or ""),
                        },
                    },
                    timeout=6.0,
                )
                if res.status_code == 200:
                    dispatched += 1
                else:
                    errors += 1
            except Exception as exc:
                logger.warning("FCM push error for user %s: %s", uid, exc)
                errors += 1

    return {"dispatched": dispatched, "errors": errors, "reason": None}
