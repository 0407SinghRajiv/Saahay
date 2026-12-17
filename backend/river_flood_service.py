"""
ECMWF GloFAS (Global Flood Awareness System) River Flood Service
---------------------------------------------------------------
Provides real-time, historical (past 6 hours & past 7 days), and 7-day predictive
river discharge telemetry (m³/s, Liters/sec) for the 9 taluka river basins of
Ratnagiri District via Open-Meteo GloFAS API and the local observation store.
"""

import asyncio
import logging
import os
import sqlite3
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional
import httpx

logger = logging.getLogger("sahaay.river")
IST_TZ = timezone(timedelta(hours=5, minutes=30))
OBSERVATIONS_DB_PATH = Path(__file__).resolve().parent / "data" / "observations.db"

# Taluka River Basins & Threshold Reference (Ratnagiri District)
RIVER_BASINS = {
    "chiplun": {
        "taluka": "Chiplun",
        "river": "Vashishti River Basin",
        "lat": 17.53,
        "lon": 73.52,
        "normal_flow": "< 30 m³/s",
        "warning": 50.0,
        "danger": 120.0,
        "description": "Originates in Western Ghats, flows through Chiplun into Dabhol creek. High tidal backwater vulnerability."
    },
    "khed": {
        "taluka": "Khed",
        "river": "Jagbudi River Basin",
        "lat": 17.72,
        "lon": 73.39,
        "normal_flow": "< 25 m³/s",
        "warning": 45.0,
        "danger": 100.0,
        "description": "Jagbudi River flows westward through Khed. Known for rapid flash swells during intense Ghat catchment rainfall."
    },
    "sangameshwar": {
        "taluka": "Sangameshwar",
        "river": "Shastri / Sonvi Basin",
        "lat": 17.19,
        "lon": 73.58,
        "normal_flow": "< 25 m³/s",
        "warning": 45.0,
        "danger": 110.0,
        "description": "Confluence of Shastri, Sonvi, and Alaknanda rivers. Steep gradient causes sudden water surges toward coastal creeks."
    },
    "ratnagiri": {
        "taluka": "Ratnagiri",
        "river": "Bhatye / Kajali Basin",
        "lat": 16.99,
        "lon": 73.30,
        "normal_flow": "< 20 m³/s",
        "warning": 40.0,
        "danger": 95.0,
        "description": "Kajali River converges into Bhatye Estuary. Highly sensitive to Arabian Sea high tides combined with heavy rainfall."
    },
    "lanja": {
        "taluka": "Lanja",
        "river": "Muchkundi Basin",
        "lat": 16.84,
        "lon": 73.55,
        "normal_flow": "< 15 m³/s",
        "warning": 35.0,
        "danger": 80.0,
        "description": "Muchkundi River catchment drainage along NH-66 corridor. Surges quickly during prolonged precipitation."
    },
    "rajapur": {
        "taluka": "Rajapur",
        "river": "Kodavali Basin",
        "lat": 16.65,
        "lon": 73.51,
        "normal_flow": "< 15 m³/s",
        "warning": 35.0,
        "danger": 80.0,
        "description": "Kodavali River meanders through Rajapur market center with shallow riverbed prone to overflow during high water levels."
    },
    "guhagar": {
        "taluka": "Guhagar",
        "river": "Coastal Basin",
        "lat": 17.48,
        "lon": 73.19,
        "normal_flow": "< 15 m³/s",
        "warning": 30.0,
        "danger": 75.0,
        "description": "Coastal drainage network draining Western Ghat foothills directly into Arabian Sea."
    },
    "dapoli": {
        "taluka": "Dapoli",
        "river": "Jog River Basin",
        "lat": 17.75,
        "lon": 73.18,
        "normal_flow": "< 15 m³/s",
        "warning": 30.0,
        "danger": 75.0,
        "description": "Jog River flows northward into Kelshi and coastal creeks with mangrove delta zones."
    },
    "mandangad": {
        "taluka": "Mandangad",
        "river": "Savitri Estuary",
        "lat": 17.98,
        "lon": 73.25,
        "normal_flow": "< 20 m³/s",
        "warning": 40.0,
        "danger": 90.0,
        "description": "Savitri River northern boundary basin draining extensive ghat catchments with severe tidal interaction."
    }
}

# Fast in-memory cache for GloFAS telemetry
TELEMETRY_CACHE: Dict[str, Dict[str, Any]] = {}
CACHE_TTL_SECONDS = int(os.getenv("RIVER_CACHE_TTL_SECONDS", "600"))  # 10 minutes cache default

# Shared Async HTTP Client
client_limits = httpx.Limits(max_keepalive_connections=20, max_connections=50, keepalive_expiry=60.0)
glofas_http_client = httpx.AsyncClient(timeout=9.0, limits=client_limits)


def _ensure_observations_schema(conn: sqlite3.Connection) -> None:
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS river_observations (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            taluka_id TEXT NOT NULL,
            station_name TEXT,
            source_type TEXT NOT NULL,
            provider TEXT NOT NULL,
            discharge_m3s REAL,
            water_level_m REAL,
            observed_at TEXT NOT NULL,
            fetched_at TEXT NOT NULL
        )
        """
    )
    conn.execute(
        """
        CREATE UNIQUE INDEX IF NOT EXISTS idx_river_obs_unique
        ON river_observations (taluka_id, source_type, observed_at)
        """
    )


def _record_river_observation(
    taluka_id: str,
    station_name: str,
    discharge_m3s: Optional[float],
    observed_at: Optional[datetime] = None,
    source_type: str = "glofas_model",
    provider: str = "Copernicus GloFAS / ECMWF",
) -> None:
    """Persists a genuine live river discharge observation to SQLite without fabrication."""
    if discharge_m3s is None:
        return
    try:
        OBSERVATIONS_DB_PATH.parent.mkdir(parents=True, exist_ok=True)
        now_ist = (observed_at or datetime.now(IST_TZ)).astimezone(IST_TZ)
        # Round to the current minute so repeated polls in the same minute update cleanly
        obs_slot = now_ist.replace(second=0, microsecond=0).isoformat()
        fetched_iso = datetime.now(IST_TZ).isoformat()
        conn = sqlite3.connect(str(OBSERVATIONS_DB_PATH), timeout=3.0)
        try:
            _ensure_observations_schema(conn)
            conn.execute(
                """
                INSERT INTO river_observations (
                    taluka_id, station_name, source_type, provider,
                    discharge_m3s, water_level_m, observed_at, fetched_at
                )
                VALUES (?, ?, ?, ?, ?, NULL, ?, ?)
                ON CONFLICT(taluka_id, source_type, observed_at)
                DO UPDATE SET
                    discharge_m3s = excluded.discharge_m3s,
                    fetched_at = excluded.fetched_at
                """,
                (
                    taluka_id.lower(),
                    station_name,
                    source_type,
                    provider,
                    round(float(discharge_m3s), 2),
                    obs_slot,
                    fetched_iso,
                ),
            )
            conn.commit()
        finally:
            conn.close()
    except Exception as exc:
        logger.warning("Could not persist river observation for %s: %s", taluka_id, exc)


def _parse_obs_dt(raw: str) -> Optional[datetime]:
    if not raw:
        return None
    try:
        dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=IST_TZ)
        return dt.astimezone(IST_TZ)
    except Exception:
        return None


def get_recent_river_observations(
    taluka_id: str,
    b_cfg: Dict[str, Any],
    hours: int = 6,
) -> List[Dict[str, Any]]:
    """
    Returns genuine observed river readings recorded in SQLite within the past [hours].
    Never fabricates artificial readings.
    """
    if not OBSERVATIONS_DB_PATH.exists():
        return []
    now_ist = datetime.now(IST_TZ)
    cutoff = now_ist - timedelta(hours=hours)
    points: List[Dict[str, Any]] = []
    try:
        conn = sqlite3.connect(str(OBSERVATIONS_DB_PATH), timeout=3.0)
        try:
            _ensure_observations_schema(conn)
            rows = conn.execute(
                """
                SELECT station_name, source_type, provider, discharge_m3s, water_level_m, observed_at
                FROM river_observations
                WHERE lower(taluka_id) = lower(?)
                ORDER BY observed_at ASC
                """,
                (taluka_id,),
            ).fetchall()
        finally:
            conn.close()

        for station_name, source_type, provider, discharge_val, water_level_val, obs_raw in rows:
            dt = _parse_obs_dt(obs_raw or "")
            if dt is None or dt < cutoff or dt > now_ist + timedelta(minutes=5):
                continue
            if discharge_val is None and water_level_val is None:
                continue
            val = round(float(discharge_val if discharge_val is not None else water_level_val), 2)
            status = _classify_discharge(val, b_cfg)
            points.append({
                "observed_at": dt.isoformat(),
                "time_label": dt.strftime("%I:%M %p"),
                "date": dt.strftime("%Y-%m-%d"),
                "discharge_m3s": round(float(discharge_val), 2) if discharge_val is not None else None,
                "water_level_m": round(float(water_level_val), 2) if water_level_val is not None else None,
                "value": val,
                "unit": "m³/s" if discharge_val is not None else "m",
                "station_name": station_name or b_cfg.get("river"),
                "source_type": source_type,
                "provider": provider,
                "status": status["status"],
                "color": status["color"],
                "is_observed": True,
                "data_type": "observed",
            })
        points.sort(key=lambda p: p["observed_at"])
    except Exception as exc:
        logger.warning("Failed reading 6h river observations for %s: %s", taluka_id, exc)
    return points


def _classify_discharge(val: float, b_cfg: Dict[str, Any]) -> Dict[str, str]:
    if val >= b_cfg["danger"]:
        return {"status": "DANGER", "color": "#dc2626"}
    if val >= b_cfg["warning"]:
        return {"status": "WARNING", "color": "#d97706"}
    return {"status": "NORMAL", "color": "#16a34a"}


def get_basin_config(taluka: str) -> Dict[str, Any]:
    """Resolves basin configuration by taluka name or id."""
    key = str(taluka).strip().lower()
    if key in RIVER_BASINS:
        return RIVER_BASINS[key]
    
    for k, v in RIVER_BASINS.items():
        if v["taluka"].lower() == key or k in key:
            return v
            
    # Default fallback
    return {
        "taluka": taluka.capitalize(),
        "river": f"{taluka.capitalize()} Local River Basin",
        "lat": 17.53,
        "lon": 73.52,
        "normal_flow": "< 30 m³/s",
        "warning": 40.0,
        "danger": 100.0,
        "description": "Local Konkan river catchment."
    }


async def fetch_river_flood_forecast(
    lat: Optional[float] = None,
    lon: Optional[float] = None,
    taluka: str = "chiplun",
    date: Optional[str] = None,
    refresh: bool = False,
) -> Dict[str, Any]:
    """
    Fetches real-time, historical (past 6h from observation store + past 7 days from GloFAS),
    and 7-day predictive river discharge telemetry from Copernicus GloFAS via Open-Meteo.
    Never fabricates artificial historical observations when upstream fails.
    """
    b_cfg = get_basin_config(taluka)
    taluka_id = b_cfg["taluka"].lower()
    target_lat = lat if lat is not None else b_cfg["lat"]
    target_lon = lon if lon is not None else b_cfg["lon"]

    clean_date = str(date).strip() if date else None
    if clean_date in ["", "null", "undefined", "None"]:
        clean_date = None

    cache_key = f"{taluka_id}_{round(target_lat, 2)}_{round(target_lon, 2)}_{clean_date or 'live'}"

    now = time.time()
    if not refresh and cache_key in TELEMETRY_CACHE:
        entry = TELEMETRY_CACHE[cache_key]
        if now - entry["timestamp"] < CACHE_TTL_SECONDS:
            cached_payload = dict(entry["data"])
            cached_payload["cached"] = True
            cached_payload["historical_6hours"] = get_recent_river_observations(taluka_id, b_cfg, hours=6)
            return cached_payload

    if clean_date:
        try:
            target_dt = datetime.strptime(clean_date, "%Y-%m-%d")
            start_d = (target_dt - timedelta(days=6)).strftime("%Y-%m-%d")
            end_d = (target_dt + timedelta(days=4)).strftime("%Y-%m-%d")
            url = (
                f"https://flood-api.open-meteo.com/v1/flood"
                f"?latitude={target_lat}&longitude={target_lon}"
                f"&daily=river_discharge,river_discharge_mean,river_discharge_max"
                f"&start_date={start_d}&end_date={end_d}"
            )
        except Exception as dt_err:
            logger.warning("[GloFAS] Invalid date %s: %s. Falling back to live.", clean_date, dt_err)
            clean_date = None
            url = (
                f"https://flood-api.open-meteo.com/v1/flood"
                f"?latitude={target_lat}&longitude={target_lon}"
                f"&daily=river_discharge,river_discharge_mean,river_discharge_max"
                f"&past_days=7&forecast_days=7"
            )
    else:
        url = (
            f"https://flood-api.open-meteo.com/v1/flood"
            f"?latitude={target_lat}&longitude={target_lon}"
            f"&daily=river_discharge,river_discharge_mean,river_discharge_max"
            f"&past_days=7&forecast_days=7"
        )

    raw_data: Optional[Dict[str, Any]] = None
    upstream_error: Optional[str] = None
    try:
        response = await glofas_http_client.get(url)
        response.raise_for_status()
        decoded = response.json()
        if isinstance(decoded, dict) and isinstance(decoded.get("daily"), dict):
            raw_data = decoded
        else:
            upstream_error = "Unexpected GloFAS response schema"
    except Exception as exc:
        upstream_error = str(exc)
        logger.warning("[GloFAS API Warning] %s failed: %s", url, exc)

    if raw_data is None:
        if cache_key in TELEMETRY_CACHE:
            cached_result = dict(TELEMETRY_CACHE[cache_key]["data"])
            cached_result["cached"] = True
            cached_result["stale"] = True
            cached_result["stale_reason"] = upstream_error or "Upstream GloFAS request failed"
            cached_result["historical_6hours"] = get_recent_river_observations(taluka_id, b_cfg, hours=6)
            return cached_result

        recent_6h = get_recent_river_observations(taluka_id, b_cfg, hours=6)
        return {
            "taluka": b_cfg["taluka"],
            "taluka_id": taluka_id,
            "river_basin": b_cfg["river"],
            "lat": target_lat,
            "lon": target_lon,
            "description": b_cfg["description"],
            "selected_date": clean_date,
            "is_historical": bool(clean_date),
            "current_peak_discharge": None,
            "current_liters_per_sec": None,
            "current_status": "UNAVAILABLE",
            "max_risk_level": "UNAVAILABLE",
            "peak_forecast_discharge": 0.0,
            "peak_forecast_date": "",
            "normal_flow": b_cfg["normal_flow"],
            "warning_threshold_m3s": b_cfg["warning"],
            "danger_threshold_m3s": b_cfg["danger"],
            "danger_percentage": 0.0,
            "warning_percentage": round((b_cfg["warning"] / b_cfg["danger"]) * 100, 1),
            "requires_authority_review": False,
            "provider": "Copernicus GloFAS / ECMWF via Open-Meteo",
            "last_updated": None,
            "cached": False,
            "stale": True,
            "is_fallback": True,
            "historical_unavailable": True,
            "error": upstream_error or "River telemetry unavailable",
            "historical_6hours": recent_6h,
            "historical_7days": [],
            "forecast_future_days": [],
            "forecast_7days": [],
        }

    daily = raw_data.get("daily", {})
    dates = daily.get("time") or []
    max_discharges = daily.get("river_discharge_max") or []
    mean_discharges = daily.get("river_discharge_mean") or []
    base_discharges = daily.get("river_discharge") or []

    today_str = datetime.now(IST_TZ).strftime("%Y-%m-%d")
    reference_cutoff = clean_date or today_str

    all_points: List[Dict[str, Any]] = []
    for i, dt in enumerate(dates):
        raw_max = max_discharges[i] if i < len(max_discharges) else None
        raw_base = base_discharges[i] if i < len(base_discharges) else None
        raw_mean = mean_discharges[i] if i < len(mean_discharges) else None
        chosen = raw_max if raw_max is not None else raw_base
        if chosen is None:
            continue
        val = round(float(chosen), 2)
        mean_val = round(float(raw_mean if raw_mean is not None else val), 2)
        cls_info = _classify_discharge(val, b_cfg)
        is_future = dt > reference_cutoff
        all_points.append({
            "date": dt,
            "discharge_max_m3s": val,
            "discharge_mean_m3s": mean_val,
            "liters_per_second": int(round(val * 1000)),
            "status": cls_info["status"],
            "color": cls_info["color"],
            "is_peak": False,
            "is_selected_date": (dt == clean_date) if clean_date else False,
            "is_observed": not is_future,
            "is_forecast": is_future,
            "data_type": "forecast" if is_future else "observed",
        })

    # Historical Past 7 Days: strictly <= reference_cutoff (no future dates!)
    historical_7days = [dict(p) for p in all_points if p["date"] <= reference_cutoff][-7:]

    # Future forecast days: strictly > reference_cutoff
    forecast_future_days = [dict(p) for p in all_points if p["date"] > reference_cutoff][:7]

    # Backward-compatible forecast_7days for Authority App & existing consumers
    if clean_date:
        forecast_timeline = [dict(p) for p in all_points][-7:]
    else:
        forecast_timeline = [dict(p) for p in all_points if p["date"] >= today_str][:7]

    peak_val = 0.0
    peak_date = ""
    max_risk = "NORMAL"
    for item in forecast_timeline:
        val = item["discharge_max_m3s"]
        if val > peak_val:
            peak_val = val
            peak_date = item["date"]
        if item["status"] == "DANGER":
            max_risk = "DANGER"
        elif item["status"] == "WARNING" and max_risk != "DANGER":
            max_risk = "WARNING"

    for item in forecast_timeline:
        if item["date"] == peak_date and peak_val > 0:
            item["is_peak"] = True

    # Current or selected-date observed discharge
    selected_item = None
    if clean_date:
        selected_item = next((item for item in all_points if item["date"] == clean_date), None)
    else:
        selected_item = next((item for item in all_points if item["date"] == today_str), None)

    if selected_item:
        current_discharge = selected_item["discharge_max_m3s"]
    elif historical_7days:
        current_discharge = historical_7days[-1]["discharge_max_m3s"]
    elif forecast_timeline:
        current_discharge = forecast_timeline[0]["discharge_max_m3s"]
    else:
        current_discharge = None

    if current_discharge is not None:
        current_status = _classify_discharge(current_discharge, b_cfg)["status"]
        danger_pct = min(100.0, round((current_discharge / b_cfg["danger"]) * 100, 1))
        liters_sec = int(round(current_discharge * 1000))
        if not clean_date:
            _record_river_observation(
                taluka_id=taluka_id,
                station_name=b_cfg["river"],
                discharge_m3s=current_discharge,
            )
    else:
        current_status = "UNAVAILABLE"
        danger_pct = 0.0
        liters_sec = None

    recent_6h = get_recent_river_observations(taluka_id, b_cfg, hours=6) if not clean_date else []
    warning_pct = round((b_cfg["warning"] / b_cfg["danger"]) * 100, 1)
    fetched_iso = datetime.now(IST_TZ).isoformat()

    logger.info(
        "[GLOFAS TELEMETRY] Taluka=%s Date=%s Discharge=%s m3/s Status=%s hist7=%d hist6h=%d fut=%d",
        b_cfg["taluka"],
        clean_date or "LIVE",
        current_discharge,
        current_status,
        len(historical_7days),
        len(recent_6h),
        len(forecast_future_days),
    )

    result = {
        "taluka": b_cfg["taluka"],
        "taluka_id": taluka_id,
        "river_basin": b_cfg["river"],
        "lat": target_lat,
        "lon": target_lon,
        "description": b_cfg["description"],
        "selected_date": clean_date,
        "is_historical": bool(clean_date),
        "current_peak_discharge": current_discharge,
        "current_liters_per_sec": liters_sec,
        "current_status": current_status,
        "max_risk_level": max_risk if current_discharge is not None else "UNAVAILABLE",
        "peak_forecast_discharge": peak_val,
        "peak_forecast_date": peak_date,
        "normal_flow": b_cfg["normal_flow"],
        "warning_threshold_m3s": b_cfg["warning"],
        "danger_threshold_m3s": b_cfg["danger"],
        "danger_percentage": danger_pct,
        "warning_percentage": warning_pct,
        "requires_authority_review": current_status in ["WARNING", "DANGER"],
        "provider": "Copernicus GloFAS / ECMWF via Open-Meteo",
        "last_updated": fetched_iso,
        "cached": False,
        "stale": False,
        "is_fallback": False,
        "historical_unavailable": len(historical_7days) == 0,
        "historical_6hours": recent_6h,
        "historical_7days": historical_7days,
        "forecast_future_days": forecast_future_days,
        "forecast_7days": forecast_timeline,
    }

    TELEMETRY_CACHE[cache_key] = {
        "timestamp": now,
        "data": result,
    }
    return result


async def fetch_all_river_flood_forecasts(
    date: Optional[str] = None,
    refresh: bool = False,
) -> Dict[str, Any]:
    """
    Concurrently fetches GloFAS river telemetry across all 9 taluka basins in Ratnagiri District.
    Isolates per-basin failures without fabricating fake readings or crashing the district summary.
    """
    tasks = []
    talukas_keys = list(RIVER_BASINS.keys())

    for t_key in talukas_keys:
        cfg = RIVER_BASINS[t_key]
        tasks.append(
            fetch_river_flood_forecast(
                lat=cfg["lat"],
                lon=cfg["lon"],
                taluka=t_key,
                date=date,
                refresh=refresh,
            )
        )

    results_list = await asyncio.gather(*tasks, return_exceptions=True)

    basins_map: Dict[str, Any] = {}
    basin_errors: Dict[str, str] = {}
    danger_count = 0
    warning_count = 0
    normal_count = 0
    unavailable_count = 0

    for t_key, res in zip(talukas_keys, results_list):
        if isinstance(res, dict):
            basins_map[t_key] = res
            status = res.get("current_status", "NORMAL")
            if status == "DANGER":
                danger_count += 1
            elif status == "WARNING":
                warning_count += 1
            elif status == "UNAVAILABLE":
                unavailable_count += 1
                if res.get("error"):
                    basin_errors[t_key] = str(res["error"])
            else:
                normal_count += 1
        else:
            fallback = get_basin_config(t_key)
            err_msg = str(res)
            logger.error("River basin %s failed: %s", t_key, err_msg)
            basin_errors[t_key] = err_msg
            unavailable_count += 1
            basins_map[t_key] = {
                "taluka": fallback["taluka"],
                "taluka_id": t_key,
                "river_basin": fallback["river"],
                "current_peak_discharge": None,
                "current_status": "UNAVAILABLE",
                "max_risk_level": "UNAVAILABLE",
                "warning_threshold_m3s": fallback["warning"],
                "danger_threshold_m3s": fallback["danger"],
                "error": err_msg,
                "historical_6hours": [],
                "historical_7days": [],
                "forecast_future_days": [],
                "forecast_7days": [],
            }

    return {
        "timestamp": datetime.now(IST_TZ).isoformat(),
        "selected_date": date,
        "is_historical": bool(date),
        "total_basins": len(RIVER_BASINS),
        "status_summary": {
            "danger_count": danger_count,
            "warning_count": warning_count,
            "normal_count": normal_count,
            "unavailable_count": unavailable_count,
            "district_status": "CRITICAL" if danger_count > 0 else ("ELEVATED" if warning_count > 0 else "NORMAL"),
        },
        "errors": basin_errors,
        "basins": basins_map,
    }
