"""
SAHAAY Risk-Based Incident Classification, Verification, Duplicate & Stale Detection Engine.

Supports:
1. Configurable admin-managed classification rules evaluating:
   - incident category
   - severity
   - threat to human safety (explicit flag or hazard signal detection)
   - whether immediate public awareness is necessary
2. Two distinct workflows:
   - critical_disaster / hazardous_infrastructure -> instant `community_reported`
     map visibility + authority notification (NEVER labeled official alert)
   - general_infrastructure -> `pending_verification` until authority approves
3. Spatial-temporal duplicate detection, 1-per-user community confirmation tracking,
   authority verification audit history, and stale revalidation flagging.
"""

from __future__ import annotations

import copy
import math
import os
import re
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

SEVERITY_RANK: Dict[str, int] = {
    "low": 1,
    "moderate": 2,
    "high": 3,
    "critical": 4,
    "severe": 5,
}

FLOOD_EMERGENCY_CATEGORIES = {
    "flood",
    "flash flood",
    "rising river water",
    "rising floodwater",
    "river overflow",
    "residential flooding",
    "water entering residential areas",
    "flooding near bridges",
    "flooding near bridges or riverbanks",
    "submerged bridges",
    "severe waterlogging",
    "flood-related road blockage",
}

NON_FLOOD_WATER_CONTEXT_RE = re.compile(
    r"(drinking water|tap water|water pipe|water line|pipe leak|water tank|"
    r"water supply|potable water|water bottle|mineral water|sewage water|"
    r"no water|water shortage|without water|small puddle|rain puddle|dirty water)",
    re.IGNORECASE,
)

FLOOD_EMERGENCY_CONTEXT_RE = re.compile(
    r"(flash flood|river overflow|overflowing river|overflowing stream|overflowing nallah|"
    r"bank overflow|riverbank flood|river bank flood|embankment breach|"
    r"flood\s*water|flooding near|water is rising|water level is rising|"
    r"water level rising|rising flood|rising river|rising water|"
    r"water entering (?:home|homes|house|houses|shop|shops|building|buildings|residential|ward|wards|village|villages|area|areas)|"
    r"inundat(?:ed|ing|ion)|submerged (?:bridge|road|house|houses|home|homes|market|culvert|street))",
    re.IGNORECASE,
)

AUTHORITY_ROLES = {"DISTRICT_AUTHORITY", "TALUKA_AUTHORITY", "AUTHORITY", "ADMIN"}

PUBLIC_MAP_STATUSES = {"community_reported", "verified", "in_progress", "resolved"}

DEFAULT_CLASSIFICATION_RULES: List[Dict[str, Any]] = [
    {
        "rule_key": "rule_flood",
        "category_pattern": "Flood",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 5,
        "is_active": True,
        "description": "Flood report published immediately to Citizen Emergency Map.",
    },
    {
        "rule_key": "rule_flash_flood",
        "category_pattern": "Flash Flood",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 6,
        "is_active": True,
        "description": "Flash flood report published immediately to Citizen Emergency Map.",
    },
    {
        "rule_key": "rule_rising_river_water",
        "category_pattern": "Rising River Water",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 7,
        "is_active": True,
        "description": "Rising river water requires immediate Citizen Map visibility.",
    },
    {
        "rule_key": "rule_rising_floodwater",
        "category_pattern": "Rising Floodwater",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 10,
        "is_active": True,
        "description": "Rising floodwater requires immediate unverified citizen map awareness.",
    },
    {
        "rule_key": "rule_river_overflow",
        "category_pattern": "River Overflow",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 11,
        "is_active": True,
        "description": "River overflow or bank breach requires instant community visibility.",
    },
    {
        "rule_key": "rule_residential_flooding",
        "category_pattern": "Residential Flooding",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 12,
        "is_active": True,
        "description": "Residential flooding poses direct danger to households.",
    },
    {
        "rule_key": "rule_water_entering_residential",
        "category_pattern": "Water Entering Residential Areas",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 13,
        "is_active": True,
        "description": "Water entering residential areas published immediately to Citizen Map.",
    },
    {
        "rule_key": "rule_severe_waterlogging",
        "category_pattern": "Severe Waterlogging",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 14,
        "is_active": True,
        "description": "Severe waterlogging obstructing movement or safety.",
    },
    {
        "rule_key": "rule_submerged_bridges",
        "category_pattern": "Submerged Bridges",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 15,
        "is_active": True,
        "description": "Submerged bridges require instant routing warning.",
    },
    {
        "rule_key": "rule_flooding_near_bridges",
        "category_pattern": "Flooding Near Bridges",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 15,
        "is_active": True,
        "description": "Flooding near bridges or riverbanks requires immediate Citizen Map warning.",
    },
    {
        "rule_key": "rule_flood_road_blockage",
        "category_pattern": "Flood-Related Road Blockage",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 16,
        "is_active": True,
        "description": "Flood-blocked routes require immediate citizen visibility.",
    },
    {
        "rule_key": "rule_waterlogging_high",
        "category_pattern": "Waterlogging",
        "min_severity": "High",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "critical_disaster",
        "initial_status": "community_reported",
        "public_map_visible": True,
        "notify_authority_immediately": True,
        "priority_rank": 25,
        "is_active": True,
        "description": "High/Critical/Severe waterlogging is visible immediately.",
    },
    {
        "rule_key": "rule_landslide",
        "category_pattern": "Landslide",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 65,
        "is_active": True,
        "description": "Non-flood landslide report routed to citizen verification and authority approval.",
    },
    {
        "rule_key": "rule_bridge_damage",
        "category_pattern": "Bridge Damage",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 66,
        "is_active": True,
        "description": "Non-flood bridge damage report routed to citizen verification and authority approval.",
    },
    {
        "rule_key": "rule_fallen_electric_pole",
        "category_pattern": "Fallen Electric Pole",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 67,
        "is_active": True,
        "description": "Non-flood electrical hazard routed to verification queue unless flood-related.",
    },
    {
        "rule_key": "rule_waterlogging_minor",
        "category_pattern": "Waterlogging",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 70,
        "is_active": True,
        "description": "Minor waterlogging awaits authority review.",
    },
    {
        "rule_key": "rule_road_blocked",
        "category_pattern": "Road Blocked",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 71,
        "is_active": True,
        "description": "Non-flood road blockage awaits citizen verification and authority approval.",
    },
    {
        "rule_key": "rule_power_outage",
        "category_pattern": "Power Outage",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 72,
        "is_active": True,
        "description": "Non-flood power outage awaits citizen verification and authority approval.",
    },
    {
        "rule_key": "rule_potholes",
        "category_pattern": "Potholes",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 80,
        "is_active": True,
        "description": "Road potholes require authority review before public map display.",
    },
    {
        "rule_key": "rule_broken_streetlights",
        "category_pattern": "Broken Streetlights",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 81,
        "is_active": True,
        "description": "Streetlight issues require authority review.",
    },
    {
        "rule_key": "rule_minor_road_damage",
        "category_pattern": "Minor Road Damage",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 82,
        "is_active": True,
        "description": "Minor road wear requires authority verification.",
    },
    {
        "rule_key": "rule_general_maintenance",
        "category_pattern": "General Maintenance",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 83,
        "is_active": True,
        "description": "General municipal maintenance requires verification.",
    },
    {
        "rule_key": "rule_non_critical_obstruction",
        "category_pattern": "Non-Critical Obstruction",
        "min_severity": "Low",
        "requires_safety_threat": False,
        "requires_public_awareness": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "priority_rank": 84,
        "is_active": True,
        "description": "Non-critical obstacles require authority verification.",
    },
]

# Mutable rule store initialized from defaults
CLASSIFICATION_RULES_STORE: List[Dict[str, Any]] = copy.deepcopy(DEFAULT_CLASSIFICATION_RULES)

# Authoritative incident store & auxiliary workflow logs
INCIDENTS_WORKFLOW_STORE: List[Dict[str, Any]] = []
AUTHORITY_NOTIFICATIONS_STORE: List[Dict[str, Any]] = []
# Confirmation map: {incident_id: {user_id: {"vote_type": str, "note": str, "updated_at": str}}}
INCIDENT_CONFIRMATIONS_STORE: Dict[str, Dict[str, Dict[str, Any]]] = {}

COMMUNITY_STALE_HOURS = int(os.getenv("INCIDENT_COMMUNITY_STALE_HOURS", "12"))
VERIFIED_STALE_HOURS = int(os.getenv("INCIDENT_VERIFIED_STALE_HOURS", "24"))
COMMUNITY_CONFIRM_THRESHOLD = max(1, int(os.getenv("COMMUNITY_CONFIRM_THRESHOLD", "3")))
DUPLICATE_RADIUS_METERS = float(os.getenv("INCIDENT_DUPLICATE_RADIUS_M", "250"))
DUPLICATE_WINDOW_MINUTES = int(os.getenv("INCIDENT_DUPLICATE_WINDOW_MIN", "120"))


def is_authority_role(role: Optional[str]) -> bool:
    return (role or "").strip().upper() in AUTHORITY_ROLES


def severity_rank(severity: Optional[str]) -> int:
    return SEVERITY_RANK.get((severity or "moderate").strip().lower(), 2)


def haversine_meters(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371000.0
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


def _parse_iso(ts: Optional[str]) -> Optional[datetime]:
    if not ts:
        return None
    try:
        cleaned = ts.replace("Z", "+00:00")
        dt = datetime.fromisoformat(cleaned)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except Exception:
        return None


def get_classification_rules(active_only: bool = False) -> List[Dict[str, Any]]:
    ordered = sorted(CLASSIFICATION_RULES_STORE, key=lambda r: r.get("priority_rank", 100))
    if active_only:
        return [copy.deepcopy(r) for r in ordered if r.get("is_active", True)]
    return [copy.deepcopy(r) for r in ordered]


def upsert_classification_rule(rule_payload: Dict[str, Any], updated_by: str) -> Dict[str, Any]:
    rule_key = (rule_payload.get("rule_key") or "").strip()
    if not rule_key:
        rule_key = f"rule_{uuid.uuid4().hex[:8]}"

    normalized = {
        "rule_key": rule_key,
        "category_pattern": (rule_payload.get("category_pattern") or "*").strip(),
        "min_severity": (rule_payload.get("min_severity") or "Low").strip().title(),
        "requires_safety_threat": bool(rule_payload.get("requires_safety_threat", False)),
        "requires_public_awareness": bool(rule_payload.get("requires_public_awareness", False)),
        "risk_classification": (
            rule_payload.get("risk_classification") or "general_infrastructure"
        ).strip(),
        "initial_status": (
            rule_payload.get("initial_status") or "pending_verification"
        ).strip(),
        "public_map_visible": bool(rule_payload.get("public_map_visible", False)),
        "notify_authority_immediately": bool(
            rule_payload.get("notify_authority_immediately", False)
        ),
        "priority_rank": int(rule_payload.get("priority_rank", 50)),
        "is_active": bool(rule_payload.get("is_active", True)),
        "description": (rule_payload.get("description") or "").strip(),
        "updated_by": updated_by,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }

    for idx, existing in enumerate(CLASSIFICATION_RULES_STORE):
        if existing.get("rule_key") == rule_key:
            CLASSIFICATION_RULES_STORE[idx] = normalized
            return copy.deepcopy(normalized)

    CLASSIFICATION_RULES_STORE.append(normalized)
    return copy.deepcopy(normalized)


def validate_incident_coordinates(
    lat: Optional[Any],
    long: Optional[Any],
    *,
    require_valid: bool = False,
) -> tuple[bool, Optional[float], Optional[float], Optional[str]]:
    """Validates geographic coordinates for map publishing."""
    if lat is None or long is None:
        if require_valid:
            return False, None, None, "Valid GPS coordinates (latitude and longitude) are required before publishing."
        return True, None, None, None
    try:
        lat_f = float(lat)
        lon_f = float(long)
    except (TypeError, ValueError):
        return False, None, None, "Coordinates must be valid numeric latitude and longitude values."
    if not (math.isfinite(lat_f) and math.isfinite(lon_f)):
        return False, None, None, "Coordinates must be finite numbers."
    if lat_f == 0.0 and lon_f == 0.0:
        return False, None, None, "Zero coordinates (0, 0) are not valid GPS coordinates."
    if not (-90.0 <= lat_f <= 90.0 and -180.0 <= lon_f <= 180.0):
        return False, None, None, "Latitude must be between -90 and 90, and longitude between -180 and 180."
    return True, lat_f, lon_f, None


def classify_incident(
    *,
    category: str,
    severity: str = "Moderate",
    title: str = "",
    description: str = "",
    supporting_info: str = "",
    threat_to_safety: bool = False,
    immediate_public_awareness: bool = False,
) -> Dict[str, Any]:
    """
    Centralized backend incident classification evaluating category, description context,
    and severity without relying exclusively on bare keyword matching.
    - Flood-related incidents publish immediately to the Citizen Emergency Map (`community_reported`).
    - Non-flood infrastructure incidents (Road Blocked, Landslide, Bridge Damage, Power Outage,
      Potholes, etc.) follow citizen verification and authority approval (`pending_verification`).
    """
    cat_clean = (category or "").strip()
    cat_low = cat_clean.lower()
    desc_text = f"{title} {description} {supporting_info}".strip()

    is_flood_category = cat_low in FLOOD_EMERGENCY_CATEGORIES
    has_non_flood_water_context = bool(NON_FLOOD_WATER_CONTEXT_RE.search(desc_text))
    has_flood_context = (
        bool(FLOOD_EMERGENCY_CONTEXT_RE.search(desc_text))
        and not has_non_flood_water_context
    )
    sev_num = severity_rank(severity)

    # Contextual flood emergency promotion only applies to flood/waterlogging/general categories,
    # never promoting unrelated infrastructure like Potholes or Power Outage because of "water".
    contextual_flood_eligible = cat_low in {"waterlogging", "other", "general", ""}
    is_flood_related = bool(
        is_flood_category
        or (cat_low == "waterlogging" and sev_num >= 3)
        or (contextual_flood_eligible and has_flood_context)
    )

    effective_safety_threat = bool(threat_to_safety or is_flood_related)

    # Evaluate configurable rules first so explicit admin rule overrides remain honored
    active_rules = sorted(
        (r for r in CLASSIFICATION_RULES_STORE if r.get("is_active", True)),
        key=lambda r: r.get("priority_rank", 100),
    )

    matched_rule: Optional[Dict[str, Any]] = None
    for rule in active_rules:
        pattern = (rule.get("category_pattern") or "*").strip()
        if pattern != "*" and pattern.lower() != cat_low:
            continue
        if sev_num < severity_rank(rule.get("min_severity", "Low")):
            continue
        if rule.get("requires_safety_threat") and not effective_safety_threat:
            continue
        if rule.get("requires_public_awareness") and not (
            immediate_public_awareness or is_flood_related
        ):
            continue
        matched_rule = rule
        break

    # If contextual flood emergency was detected for Waterlogging/Other (e.g. "Flood water is rising near Chinchnaka")
    # and the matched rule was a minor non-public rule, promote it to immediate flood emergency publishing.
    if is_flood_related and (matched_rule is None or not bool(matched_rule.get("public_map_visible", False))):
        return {
            "category": cat_clean or "Flood",
            "severity": severity,
            "is_flood_related": True,
            "risk_classification": "critical_disaster",
            "initial_status": "community_reported",
            "public_map_visible": True,
            "notify_authority_immediately": True,
            "requires_citizen_verification": False,
            "requires_authority_approval": False,
            "threat_to_safety": True,
            "immediate_public_awareness": True,
            "rule_key": "context_flood_emergency" if not is_flood_category else (matched_rule["rule_key"] if matched_rule else "rule_flood"),
            "reasoning": "Backend classified as flood-related emergency; published immediately to Citizen Map.",
            "official_warning": False,
        }

    if matched_rule is not None:
        public_visible = bool(matched_rule.get("public_map_visible", False))
        return {
            "category": cat_clean,
            "severity": severity,
            "is_flood_related": is_flood_related or public_visible and matched_rule.get("risk_classification") == "critical_disaster",
            "risk_classification": matched_rule["risk_classification"],
            "initial_status": matched_rule["initial_status"],
            "public_map_visible": public_visible,
            "notify_authority_immediately": bool(matched_rule.get("notify_authority_immediately", False)),
            "requires_citizen_verification": not public_visible,
            "requires_authority_approval": not public_visible,
            "threat_to_safety": effective_safety_threat,
            "immediate_public_awareness": bool(immediate_public_awareness or public_visible),
            "rule_key": matched_rule["rule_key"],
            "reasoning": matched_rule.get("description") or f"Matched rule {matched_rule['rule_key']}",
            "official_warning": False,
        }

    return {
        "category": cat_clean,
        "severity": severity,
        "is_flood_related": False,
        "risk_classification": "general_infrastructure",
        "initial_status": "pending_verification",
        "public_map_visible": False,
        "notify_authority_immediately": False,
        "requires_citizen_verification": True,
        "requires_authority_approval": True,
        "threat_to_safety": effective_safety_threat,
        "immediate_public_awareness": False,
        "rule_key": "fallback_general",
        "reasoning": "Non-flood infrastructure report routed to citizen verification and authority approval workflow.",
        "official_warning": False,
    }


def find_duplicate_incidents(
    *,
    category: str,
    lat: Optional[float],
    long: Optional[float],
    now: Optional[datetime] = None,
    radius_m: float = DUPLICATE_RADIUS_METERS,
    window_minutes: int = DUPLICATE_WINDOW_MINUTES,
) -> List[Dict[str, Any]]:
    if lat is None or long is None:
        return []
    ref_now = now or datetime.now(timezone.utc)
    cutoff = ref_now - timedelta(minutes=window_minutes)
    matches: List[Dict[str, Any]] = []

    for inc in INCIDENTS_WORKFLOW_STORE:
        if inc.get("status") not in {"community_reported", "pending_verification", "verified", "in_progress"}:
            continue
        if (inc.get("category") or "").strip().lower() != category.strip().lower():
            continue
        i_lat = inc.get("latitude")
        i_lng = inc.get("longitude")
        if i_lat is None or i_lng is None:
            continue
        created_dt = _parse_iso(inc.get("created_at"))
        if created_dt and created_dt < cutoff:
            continue
        dist = haversine_meters(float(lat), float(long), float(i_lat), float(i_lng))
        if dist <= radius_m:
            item = copy.deepcopy(inc)
            item["distance_meters"] = round(dist, 1)
            matches.append(item)

    matches.sort(key=lambda m: m.get("distance_meters", 0))
    return matches


def evaluate_staleness(inc: Dict[str, Any], now: Optional[datetime] = None) -> Dict[str, Any]:
    """Marks un-revalidated reports past TTL as stale for revalidation without mutating truth."""
    ref_now = now or datetime.now(timezone.utc)
    status = (inc.get("status") or "").lower()
    if status in {"resolved", "rejected"}:
        inc["is_stale"] = False
        return inc

    if inc.get("stale_flagged_at"):
        inc["is_stale"] = True
        inc.setdefault("stale_reason", "Flagged for revalidation")
        return inc

    anchor = _parse_iso(inc.get("last_revalidated_at") or inc.get("verified_at") or inc.get("created_at"))
    if anchor is None:
        inc["is_stale"] = False
        return inc

    age_hours = (ref_now - anchor).total_seconds() / 3600.0
    if status == "community_reported" and age_hours >= COMMUNITY_STALE_HOURS:
        inc["stale_flagged_at"] = ref_now.isoformat()
        inc["is_stale"] = True
        inc["stale_reason"] = f"Unverified report older than {COMMUNITY_STALE_HOURS}h — needs revalidation"
    elif status in {"verified", "in_progress"} and age_hours >= VERIFIED_STALE_HOURS:
        inc["stale_flagged_at"] = ref_now.isoformat()
        inc["is_stale"] = True
        inc["stale_reason"] = f"Verified incident older than {VERIFIED_STALE_HOURS}h — confirm ongoing status"
    else:
        inc["is_stale"] = False
    return inc


def sweep_stale_incidents(now: Optional[datetime] = None) -> int:
    flagged = 0
    for inc in INCIDENTS_WORKFLOW_STORE:
        had_flag = bool(inc.get("stale_flagged_at"))
        evaluate_staleness(inc, now=now)
        if not had_flag and inc.get("stale_flagged_at"):
            flagged += 1
    return flagged


def create_incident_record(payload: Dict[str, Any]) -> Dict[str, Any]:
    classification = classify_incident(
        category=payload.get("category", "Waterlogging"),
        severity=payload.get("severity", "Moderate"),
        title=payload.get("title", ""),
        description=payload.get("description", ""),
        supporting_info=payload.get("supporting_info", ""),
        threat_to_safety=bool(payload.get("threat_to_safety", False)),
        immediate_public_awareness=bool(payload.get("immediate_public_awareness", False)),
    )

    lat = payload.get("latitude")
    lng = payload.get("longitude")
    user_id = (payload.get("user_id") or "citizen-anon").strip()
    duplicates = find_duplicate_incidents(
        category=payload.get("category", "Waterlogging"),
        lat=lat,
        long=lng,
    )

    # Prevent duplicate report creation from the same user or exact duplicate payload nearby
    incoming_desc = (payload.get("description") or "").strip().lower()
    incoming_title = (payload.get("title") or "").strip().lower()
    for dup in duplicates:
        dup_user = (dup.get("user_id") or "").strip()
        dup_desc = (dup.get("description") or "").strip().lower()
        dup_title = (dup.get("title") or "").strip().lower()
        if (dup_user == user_id) or (
            incoming_desc and dup_desc == incoming_desc and incoming_title == dup_title
        ):
            return {
                "incident": copy.deepcopy(dup),
                "classification": classification,
                "potential_duplicates": duplicates[:3],
                "duplicate_prevented": True,
            }

    now_iso = datetime.now(timezone.utc).isoformat()
    inc_id = payload.get("id") or str(uuid.uuid4())
    ref_id = payload.get("reference_id") or f"INC-{uuid.uuid4().hex[:8].upper()}"

    record: Dict[str, Any] = {
        "id": inc_id,
        "reference_id": ref_id,
        "user_id": user_id,
        "client_request_id": payload.get("client_request_id"),
        "category": payload.get("category", "Waterlogging"),
        "title": payload.get("title") or payload.get("category", "Incident Report"),
        "description": payload.get("description") or "",
        "severity": payload.get("severity") or "Moderate",
        "taluka": payload.get("taluka") or "Chiplun",
        "location": payload.get("location") or "",
        "supporting_info": payload.get("supporting_info") or "",
        "latitude": lat,
        "longitude": lng,
        "location_accuracy_meters": payload.get("location_accuracy_meters"),
        "is_geo_verified": bool(payload.get("is_geo_verified", lat is not None and lng is not None)),
        "photo_path": payload.get("photo_path") or "",
        "photo_url": payload.get("photo_url") or "",
        "photo_captured_at": payload.get("photo_captured_at") or now_iso,
        "submitted_by": payload.get("submitted_by") or "Citizen",
        "status": classification["initial_status"],
        "is_flood_related": classification["is_flood_related"],
        "risk_classification": classification["risk_classification"],
        "threat_to_safety": classification["threat_to_safety"],
        "immediate_public_awareness": classification["immediate_public_awareness"],
        "requires_citizen_verification": classification.get("requires_citizen_verification", True),
        "requires_authority_approval": classification.get("requires_authority_approval", True),
        "classification_rule_key": classification["rule_key"],
        "public_map_visible": classification["public_map_visible"],
        "authority_notified": classification["notify_authority_immediately"],
        "official_warning": False,
        "escalated_alert_id": None,
        "confirm_count": 0,
        "cannot_confirm_count": 0,
        "inaccurate_count": 0,
        "worsened_count": 0,
        "community_verification_status": "community_unverified",
        "community_confirm_threshold": COMMUNITY_CONFIRM_THRESHOLD,
        "duplicate_of_id": duplicates[0]["id"] if duplicates else None,
        "stale_flagged_at": None,
        "last_revalidated_at": None,
        "is_stale": False,
        "authority_notes": None,
        "verified_by": None,
        "verified_at": None,
        "verification_history": [
            {
                "action": "submitted",
                "actor_name": payload.get("submitted_by") or "Citizen",
                "actor_role": "CITIZEN",
                "previous_status": None,
                "new_status": classification["initial_status"],
                "notes": classification["reasoning"],
                "created_at": now_iso,
            }
        ],
        "created_at": payload.get("created_at") or now_iso,
        "updated_at": now_iso,
    }

    INCIDENTS_WORKFLOW_STORE.insert(0, record)

    if classification["notify_authority_immediately"]:
        AUTHORITY_NOTIFICATIONS_STORE.insert(
            0,
            {
                "id": f"NOTIF-{uuid.uuid4().hex[:8].upper()}",
                "incident_id": inc_id,
                "reference_id": ref_id,
                "taluka": record["taluka"],
                "category": record["category"],
                "severity": record["severity"],
                "status": record["status"],
                "title": f"Critical Community Report: {record['title']}",
                "message": (
                    f"{record['category']} ({record['severity']}) reported in {record['taluka']} "
                    f"is live on Citizen Map as unverified ({record['status']})."
                ),
                "created_at": now_iso,
                "acknowledged": False,
            },
        )

    return {
        "incident": copy.deepcopy(record),
        "classification": classification,
        "potential_duplicates": duplicates[:3],
        "duplicate_prevented": False,
    }


def apply_community_confirmation(
    *,
    incident_id: str,
    user_id: str,
    vote_type: str,
    note: str = "",
    threshold: int = COMMUNITY_CONFIRM_THRESHOLD,
) -> Optional[Dict[str, Any]]:
    clean_vote = vote_type.strip().lower()
    if clean_vote not in {"confirm", "cannot_confirm", "inaccurate", "worsened"}:
        raise ValueError("vote_type must be 'confirm', 'cannot_confirm', 'inaccurate', or 'worsened'.")
    clean_uid = user_id.strip()
    if not clean_uid:
        raise ValueError("Authenticated user_id is required to confirm an incident.")

    target = next((i for i in INCIDENTS_WORKFLOW_STORE if i["id"] == incident_id), None)
    if target is None:
        return None
    if target.get("status") not in {"community_reported", "verified", "in_progress"}:
        raise PermissionError(
            f"Community confirmation is unavailable for incidents in status '{target.get('status')}'."
        )
    if str(target.get("user_id") or "").strip() == clean_uid:
        raise PermissionError("The original reporter cannot confirm or respond to their own incident.")

    votes = INCIDENT_CONFIRMATIONS_STORE.setdefault(incident_id, {})
    already_voted = clean_uid in votes
    previous_vote = votes[clean_uid]["vote_type"] if already_voted else None
    if already_voted and previous_vote == clean_vote:
        raise FileExistsError("Duplicate confirmation from the same user.")

    now_iso = datetime.now(timezone.utc).isoformat()
    votes[clean_uid] = {
        "vote_type": clean_vote,
        "note": note.strip(),
        "updated_at": now_iso,
    }

    target["confirm_count"] = sum(1 for v in votes.values() if v["vote_type"] == "confirm")
    target["cannot_confirm_count"] = sum(1 for v in votes.values() if v["vote_type"] == "cannot_confirm")
    target["inaccurate_count"] = sum(1 for v in votes.values() if v["vote_type"] == "inaccurate")
    target["worsened_count"] = sum(1 for v in votes.values() if v["vote_type"] == "worsened")
    target["updated_at"] = now_iso

    eff_threshold = max(1, int(threshold or COMMUNITY_CONFIRM_THRESHOLD))
    target["community_confirm_threshold"] = eff_threshold
    if target.get("status") == "verified" or target.get("community_verification_status") == "officially_verified":
        target["community_verification_status"] = "officially_verified"
    elif target["confirm_count"] >= eff_threshold:
        target["community_verification_status"] = "community_confirmed"
    else:
        target["community_verification_status"] = "community_unverified"

    # Never treat cannot_confirm as proof of falsehood; never hide or delete reports.
    if target["inaccurate_count"] >= 2 and not target.get("stale_flagged_at"):
        target["stale_flagged_at"] = now_iso
        target["is_stale"] = True
        target["stale_reason"] = "Flagged by community inaccuracy reports — requires authority review"

    if clean_vote == "worsened":
        AUTHORITY_NOTIFICATIONS_STORE.insert(
            0,
            {
                "id": f"NOTIF-{uuid.uuid4().hex[:8].upper()}",
                "incident_id": incident_id,
                "taluka": target.get("taluka", "Chiplun"),
                "category": target.get("category", "Incident"),
                "severity": target.get("severity", "High"),
                "status": target.get("status"),
                "title": f"Condition Worsened: {target.get('title')}",
                "message": note.strip() or "Nearby citizens reported worsening hazard conditions.",
                "created_at": now_iso,
                "acknowledged": False,
            },
        )

    return copy.deepcopy(target)


def apply_authority_action(
    *,
    incident_id: str,
    action: str,
    actor_name: str,
    actor_role: str,
    severity: Optional[str] = None,
    notes: str = "",
    escalated_alert_id: Optional[str] = None,
) -> Optional[Dict[str, Any]]:
    if not is_authority_role(actor_role):
        raise PermissionError("Forbidden: Only authorized authorities can modify incident verification status.")

    target = next((i for i in INCIDENTS_WORKFLOW_STORE if i["id"] == incident_id), None)
    if target is None:
        return None

    act = action.strip().lower()
    prev_status = target.get("status")
    now_iso = datetime.now(timezone.utc).isoformat()

    status_map = {
        "verify": "verified",
        "verified": "verified",
        "approve": "verified",
        "reject": "rejected",
        "rejected": "rejected",
        "in_progress": "in_progress",
        "resolve": "resolved",
        "resolved": "resolved",
        "escalate": "verified",
        "revalidate": prev_status if prev_status in PUBLIC_MAP_STATUSES else "verified",
    }
    if act not in status_map:
        raise ValueError(f"Unsupported authority action: {action}")

    next_status = status_map[act]
    target["status"] = next_status
    target["public_map_visible"] = next_status in PUBLIC_MAP_STATUSES
    if next_status == "verified":
        target["community_verification_status"] = "officially_verified"
    if severity:
        target["severity"] = severity
    target["verified_by"] = actor_name
    target["verified_at"] = now_iso
    target["updated_at"] = now_iso
    if notes:
        target["authority_notes"] = notes
    if next_status in {"verified", "resolved", "in_progress"} or act == "revalidate":
        target["stale_flagged_at"] = None
        target["is_stale"] = False
        target["last_revalidated_at"] = now_iso
        target.pop("stale_reason", None)
    if act == "escalate" or escalated_alert_id:
        target["official_warning"] = True
        target["escalated_alert_id"] = escalated_alert_id

    history = target.setdefault("verification_history", [])
    history.insert(
        0,
        {
            "action": act,
            "actor_name": actor_name,
            "actor_role": actor_role,
            "previous_status": prev_status,
            "new_status": next_status,
            "notes": notes,
            "created_at": now_iso,
        },
    )

    return copy.deepcopy(target)
