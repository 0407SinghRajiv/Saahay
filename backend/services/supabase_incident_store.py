"""
Lightweight async Supabase REST bridge for SAHAAY FastAPI backend.

Uses `SUPABASE_URL` + `SUPABASE_SERVICE_ROLE_KEY` (when configured) or the
authenticated caller's Supabase JWT (`Authorization: Bearer ...` + `SUPABASE_ANON_KEY`)
to persist backend-classified incidents, evidence metadata, and audit history
into `public.incidents`, `public.incident_evidence`, and `public.incident_verification_history`,
and to read public map incidents cleanly.
"""

from __future__ import annotations

import logging
import os
import re
from typing import Any, Dict, List, Optional

import httpx

logger = logging.getLogger("sahaay.supabase")

_UUID_RE = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
    re.IGNORECASE,
)


def _supabase_url() -> str:
    return (os.getenv("SUPABASE_URL") or os.getenv("VITE_SUPABASE_URL") or "").strip().rstrip("/")


def _service_key() -> str:
    return (
        os.getenv("SUPABASE_SERVICE_ROLE_KEY")
        or os.getenv("VITE_SUPABASE_SERVICE_ROLE_KEY")
        or ""
    ).strip()


def _anon_key() -> str:
    return (os.getenv("SUPABASE_ANON_KEY") or os.getenv("VITE_SUPABASE_ANON_KEY") or "").strip()


def _auth_headers(user_bearer_token: Optional[str] = None) -> Optional[Dict[str, str]]:
    url = _supabase_url()
    if not url:
        return None
    svc = _service_key()
    if svc:
        return {
            "apikey": svc,
            "Authorization": f"Bearer {svc}",
            "Content-Type": "application/json",
        }
    anon = _anon_key()
    token = (user_bearer_token or "").strip()
    if token.lower().startswith("bearer "):
        token = token[7:].strip()
    if anon and token:
        return {
            "apikey": anon,
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        }
    if anon:
        return {
            "apikey": anon,
            "Authorization": f"Bearer {anon}",
            "Content-Type": "application/json",
        }
    return None


def is_uuid(val: Optional[str]) -> bool:
    return bool(val and _UUID_RE.match(str(val).strip()))


async def persist_incident_to_supabase(
    client: httpx.AsyncClient,
    record: Dict[str, Any],
    user_bearer_token: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Persists a backend-classified incident to Supabase `public.incidents`.
    Returns {"persisted": bool, "row": Optional[dict], "reason": Optional[str]}.
    Never throws so local workflow store remains resilient if Supabase is unconfigured/unreachable.
    """
    url = _supabase_url()
    headers = _auth_headers(user_bearer_token)
    if not url or not headers:
        return {"persisted": False, "row": None, "reason": "supabase_not_configured"}

    user_id = str(record.get("user_id") or "").strip()
    if not is_uuid(user_id):
        # `public.incidents.user_id` is UUID FK to auth.users(id); anonymous web users without Supabase session
        # cannot insert a non-UUID into auth.users FK.
        return {"persisted": False, "row": None, "reason": "anonymous_non_uuid_user"}

    row_payload: Dict[str, Any] = {
        "id": record["id"] if is_uuid(record.get("id")) else None,
        "reference_id": record.get("reference_id"),
        "user_id": user_id,
        "category": record.get("category"),
        "title": record.get("title"),
        "description": record.get("description") or "",
        "severity": record.get("severity") or "Moderate",
        "taluka": record.get("taluka") or "Chiplun",
        "location": record.get("location") or "",
        "supporting_info": record.get("supporting_info") or "",
        "latitude": record.get("latitude"),
        "longitude": record.get("longitude"),
        "location_accuracy_meters": record.get("location_accuracy_meters"),
        "is_geo_verified": bool(record.get("is_geo_verified", False)),
        "photo_path": record.get("photo_path") or "",
        "photo_captured_at": record.get("photo_captured_at"),
        "submitted_by": record.get("submitted_by") or "Citizen",
        "status": record.get("status"),
        "risk_classification": record.get("risk_classification"),
        "threat_to_safety": bool(record.get("threat_to_safety", False)),
        "immediate_public_awareness": bool(record.get("immediate_public_awareness", False)),
        "classification_rule_key": record.get("classification_rule_key"),
        "authority_notified": bool(record.get("authority_notified", False)),
        "duplicate_of_id": record.get("duplicate_of_id") if is_uuid(record.get("duplicate_of_id")) else None,
        "client_request_id": record.get("client_request_id"),
    }
    row_payload = {k: v for k, v in row_payload.items() if v is not None}

    insert_headers = {**headers, "Prefer": "return=representation"}
    try:
        res = await client.post(
            f"{url}/rest/v1/incidents",
            headers=insert_headers,
            json=row_payload,
        )
        if res.status_code in (200, 201):
            rows = res.json()
            saved = rows[0] if isinstance(rows, list) and rows else row_payload
            # Ensure classification fields weren't downgraded if an older DB trigger exists
            if (
                _service_key()
                and saved.get("id")
                and (
                    saved.get("status") != record.get("status")
                    or saved.get("risk_classification") != record.get("risk_classification")
                )
            ):
                patch_res = await client.patch(
                    f"{url}/rest/v1/incidents?id=eq.{saved['id']}",
                    headers=insert_headers,
                    json={
                        "status": record.get("status"),
                        "risk_classification": record.get("risk_classification"),
                        "classification_rule_key": record.get("classification_rule_key"),
                        "authority_notified": bool(record.get("authority_notified", False)),
                        "immediate_public_awareness": bool(record.get("immediate_public_awareness", False)),
                        "threat_to_safety": bool(record.get("threat_to_safety", False)),
                    },
                )
                if patch_res.status_code in (200, 201):
                    p_rows = patch_res.json()
                    if isinstance(p_rows, list) and p_rows:
                        saved = p_rows[0]

            # Best-effort evidence metadata insert
            if record.get("photo_path") and saved.get("id"):
                try:
                    await client.post(
                        f"{url}/rest/v1/incident_evidence",
                        headers=headers,
                        json={
                            "incident_id": saved["id"],
                            "user_id": user_id,
                            "storage_path": record["photo_path"],
                            "latitude": record.get("latitude"),
                            "longitude": record.get("longitude"),
                            "location_accuracy_meters": record.get("location_accuracy_meters"),
                            "captured_at": record.get("photo_captured_at") or record.get("created_at"),
                            "is_geo_verified": bool(record.get("is_geo_verified", False)),
                        },
                    )
                except Exception as ev_err:
                    logger.warning("Supabase incident_evidence insert note: %s", ev_err)

            return {"persisted": True, "row": saved, "reason": None}

        if res.status_code == 409:
            return {"persisted": True, "row": None, "reason": "already_exists"}

        logger.warning("Supabase incident insert returned %s: %s", res.status_code, res.text[:300])
        return {"persisted": False, "row": None, "reason": f"http_{res.status_code}"}
    except Exception as exc:
        logger.warning("Supabase incident persist error: %s", exc)
        return {"persisted": False, "row": None, "reason": str(exc)}


async def fetch_public_incidents_from_supabase(
    client: httpx.AsyncClient,
    taluka: Optional[str] = None,
    include_resolved: bool = True,
    limit: int = 80,
) -> List[Dict[str, Any]]:
    """Reads public-map-eligible incidents from Supabase `public.incidents`."""
    url = _supabase_url()
    headers = _auth_headers()
    if not url or not headers:
        return []

    statuses = ["community_reported", "verified", "in_progress"]
    if include_resolved:
        statuses.append("resolved")

    params: Dict[str, str] = {
        "select": "*",
        "status": f"in.({','.join(statuses)})",
        "order": "created_at.desc",
        "limit": str(limit),
    }
    if taluka and taluka.strip().lower() not in {"all", "district", ""}:
        params["taluka"] = f"ilike.{taluka.strip()}"

    try:
        res = await client.get(f"{url}/rest/v1/incidents", headers=headers, params=params)
        if res.status_code == 200:
            data = res.json()
            return data if isinstance(data, list) else []
    except Exception as exc:
        logger.warning("Supabase public map incidents fetch failed: %s", exc)
    return []
