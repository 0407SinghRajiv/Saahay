"""
ECMWF GloFAS (Global Flood Awareness System) River Flood Service
---------------------------------------------------------------
Provides real-time and 7-day predictive river discharge telemetry (m³/s, Liters/sec)
for the 9 taluka river basins of Ratnagiri District via Open-Meteo GloFAS API.
Includes threshold evaluation (Normal, Warning, Danger), river geographic paths,
and early-warning draft generation for Authority review and SMS/WhatsApp dispatch.
"""

import asyncio
import time
from datetime import datetime
from typing import Dict, Any, List, Optional
import httpx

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
CACHE_TTL_SECONDS = 600  # 10 minutes cache

# Shared Async HTTP Client
client_limits = httpx.Limits(max_keepalive_connections=20, max_connections=50, keepalive_expiry=60.0)
glofas_http_client = httpx.AsyncClient(timeout=9.0, limits=client_limits)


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


def generate_fallback_glofas_data(b_cfg: dict, target_date_str: Optional[str] = None) -> dict:
    """Generates baseline fallback dataset if external GloFAS API is unreachable."""
    from datetime import date, timedelta
    if target_date_str:
        try:
            base_dt = datetime.strptime(target_date_str, "%Y-%m-%d").date()
        except Exception:
            base_dt = date.today()
    else:
        base_dt = date.today()

    start_dt = base_dt - timedelta(days=2)
    dates = [(start_dt + timedelta(days=i)).strftime("%Y-%m-%d") for i in range(7)]
    
    # Provide realistic baseline discharge values
    base_flow = 16.5
    discharges = [
        base_flow,
        round(base_flow * 1.15, 2),
        round(base_flow * 1.35, 2),
        round(base_flow * 1.8, 2),
        round(base_flow * 2.2, 2),
        round(base_flow * 3.4, 2),
        round(base_flow * 1.5, 2)
    ]
    
    return {
        "daily": {
            "time": dates,
            "river_discharge": discharges,
            "river_discharge_mean": [round(d * 0.9, 2) for d in discharges],
            "river_discharge_max": discharges
        }
    }


async def fetch_river_flood_forecast(
    lat: Optional[float] = None,
    lon: Optional[float] = None,
    taluka: str = "chiplun",
    date: Optional[str] = None
) -> Dict[str, Any]:
    """
    Fetches real-time or historical 7-day river discharge telemetry from Copernicus GloFAS via Open-Meteo.
    If 'date' is provided (e.g. '2021-07-21'), queries historical GloFAS reanalysis data around that date.
    Includes current/selected stream discharge, threshold evaluation (Normal, Warning, Danger), and 7-day trend timeline.
    """
    from datetime import timedelta
    b_cfg = get_basin_config(taluka)
    target_lat = lat if lat is not None else b_cfg["lat"]
    target_lon = lon if lon is not None else b_cfg["lon"]
    
    clean_date = str(date).strip() if date else None
    if clean_date in ["", "null", "undefined", "None"]:
        clean_date = None

    cache_key = f"{b_cfg['taluka'].lower()}_{round(target_lat, 2)}_{round(target_lon, 2)}_{clean_date or 'live'}"
    
    # Check Cache
    now = time.time()
    if cache_key in TELEMETRY_CACHE:
        entry = TELEMETRY_CACHE[cache_key]
        if now - entry["timestamp"] < CACHE_TTL_SECONDS:
            return entry["data"]
            
    if clean_date:
        try:
            target_dt = datetime.strptime(clean_date, "%Y-%m-%d")
            start_d = (target_dt - timedelta(days=2)).strftime("%Y-%m-%d")
            end_d = (target_dt + timedelta(days=4)).strftime("%Y-%m-%d")
            url = (
                f"https://flood-api.open-meteo.com/v1/flood"
                f"?latitude={target_lat}&longitude={target_lon}"
                f"&daily=river_discharge,river_discharge_mean,river_discharge_max"
                f"&start_date={start_d}&end_date={end_d}"
            )
        except Exception as dt_err:
            print(f"[GloFAS] Invalid date {clean_date}: {dt_err}. Falling back to live.")
            clean_date = None
            url = (
                f"https://flood-api.open-meteo.com/v1/flood"
                f"?latitude={target_lat}&longitude={target_lon}"
                f"&daily=river_discharge,river_discharge_mean,river_discharge_max"
                f"&forecast_days=7"
            )
    else:
        url = (
            f"https://flood-api.open-meteo.com/v1/flood"
            f"?latitude={target_lat}&longitude={target_lon}"
            f"&daily=river_discharge,river_discharge_mean,river_discharge_max"
            f"&forecast_days=7"
        )
    
    try:
        response = await glofas_http_client.get(url)
        response.raise_for_status()
        raw_data = response.json()
        is_fallback = False
    except Exception as e:
        print(f"[GloFAS API Warning] {url} failed: {e}.")
        if cache_key in TELEMETRY_CACHE:
            cached_result = dict(TELEMETRY_CACHE[cache_key]["data"])
            cached_result["cached"] = True
            cached_result["stale"] = True
            return cached_result
        raw_data = generate_fallback_glofas_data(b_cfg, clean_date)
        is_fallback = True
        
    daily = raw_data.get("daily", {})
    dates = daily.get("time", [])
    max_discharges = daily.get("river_discharge_max", [])
    mean_discharges = daily.get("river_discharge_mean", [])
    
    forecast_timeline: List[Dict[str, Any]] = []
    max_risk = "NORMAL"
    peak_val = 0.0
    peak_date = ""
    
    for i, dt in enumerate(dates):
        val = max_discharges[i] if i < len(max_discharges) and max_discharges[i] is not None else 0.0
        mean_val = mean_discharges[i] if i < len(mean_discharges) and mean_discharges[i] is not None else val
        val = round(float(val), 2)
        mean_val = round(float(mean_val), 2)
        
        if val > peak_val:
            peak_val = val
            peak_date = dt
            
        if val >= b_cfg["danger"]:
            status = "DANGER"
            color = "#dc2626"
            max_risk = "DANGER"
        elif val >= b_cfg["warning"]:
            status = "WARNING"
            color = "#d97706"
            if max_risk != "DANGER":
                max_risk = "WARNING"
        else:
            status = "NORMAL"
            color = "#16a34a"
            
        forecast_timeline.append({
            "date": dt,
            "discharge_max_m3s": val,
            "discharge_mean_m3s": mean_val,
            "liters_per_second": int(round(val * 1000)),
            "status": status,
            "color": color,
            "is_peak": False,
            "is_selected_date": (dt == clean_date) if clean_date else False
        })
        
    # Mark the peak day
    for item in forecast_timeline:
        if item["date"] == peak_date and peak_val > 0:
            item["is_peak"] = True

    # Identify current or selected day discharge
    selected_item = None
    if clean_date:
        selected_item = next((item for item in forecast_timeline if item["date"] == clean_date), None)
    
    if selected_item:
        current_discharge = selected_item["discharge_max_m3s"]
    elif forecast_timeline:
        current_discharge = forecast_timeline[0]["discharge_max_m3s"]
    else:
        current_discharge = 12.5
    
    # Accurate evaluation based on CURRENT / SELECTED stream discharge vs configured thresholds
    if current_discharge >= b_cfg["danger"]:
        current_status = "DANGER"
    elif current_discharge >= b_cfg["warning"]:
        current_status = "WARNING"
    else:
        current_status = "NORMAL"

    # Log actual values being compared before alert decision
    print(
        f"[GLOFAS TELEMETRY] Taluka: {b_cfg['taluka']} | "
        f"Selected Date: {clean_date or 'LIVE TODAY'} | "
        f"Discharge: {current_discharge} m³/s | "
        f"Warning: {b_cfg['warning']} m³/s | Danger: {b_cfg['danger']} m³/s | "
        f"Status: {current_status}"
    )
    
    danger_pct = min(100.0, round((current_discharge / b_cfg["danger"]) * 100, 1))
    warning_pct = round((b_cfg["warning"] / b_cfg["danger"]) * 100, 1)

    result = {
        "taluka": b_cfg["taluka"],
        "taluka_id": b_cfg["taluka"].lower(),
        "river_basin": b_cfg["river"],
        "lat": target_lat,
        "lon": target_lon,
        "description": b_cfg["description"],
        "selected_date": clean_date,
        "is_historical": bool(clean_date),
        "current_peak_discharge": current_discharge,
        "current_liters_per_sec": int(round(current_discharge * 1000)),
        "current_status": current_status,
        "max_risk_level": max_risk,
        "peak_forecast_discharge": peak_val,
        "peak_forecast_date": peak_date,
        "normal_flow": b_cfg["normal_flow"],
        "warning_threshold_m3s": b_cfg["warning"],
        "danger_threshold_m3s": b_cfg["danger"],
        "danger_percentage": danger_pct,
        "warning_percentage": warning_pct,
        "requires_authority_review": current_status in ["WARNING", "DANGER"],
        "provider": "Copernicus GloFAS / ECMWF via Open-Meteo",
        "last_updated": datetime.now().isoformat(),
        "cached": False,
        "stale": False,
        "is_fallback": is_fallback,
        "forecast_7days": forecast_timeline
    }

    # Only cache genuine telemetry (never cache fallback baseline as live data)
    if not is_fallback:
        TELEMETRY_CACHE[cache_key] = {
            "timestamp": now,
            "data": result
        }
    
    return result


async def fetch_all_river_flood_forecasts(date: Optional[str] = None) -> Dict[str, Any]:
    """
    Concurrently fetches GloFAS river telemetry across all 9 taluka basins in Ratnagiri District for live or historical date.
    """
    tasks = []
    talukas_keys = list(RIVER_BASINS.keys())
    
    for t_key in talukas_keys:
        cfg = RIVER_BASINS[t_key]
        tasks.append(fetch_river_flood_forecast(lat=cfg["lat"], lon=cfg["lon"], taluka=t_key, date=date))
        
    results_list = await asyncio.gather(*tasks, return_exceptions=True)
    
    basins_map: Dict[str, Any] = {}
    danger_count = 0
    warning_count = 0
    normal_count = 0
    
    for t_key, res in zip(talukas_keys, results_list):
        if isinstance(res, dict):
            basins_map[t_key] = res
            status = res.get("current_status", "NORMAL")
            if status == "DANGER":
                danger_count += 1
            elif status == "WARNING":
                warning_count += 1
            else:
                normal_count += 1
        else:
            fallback = get_basin_config(t_key)
            basins_map[t_key] = {
                "taluka": fallback["taluka"],
                "river_basin": fallback["river"],
                "current_peak_discharge": 18.0,
                "current_status": "NORMAL",
                "max_risk_level": "NORMAL",
                "warning_threshold_m3s": fallback["warning"],
                "danger_threshold_m3s": fallback["danger"]
            }
            normal_count += 1

    return {
        "timestamp": datetime.now().isoformat(),
        "selected_date": date,
        "is_historical": bool(date),
        "total_basins": len(RIVER_BASINS),
        "status_summary": {
            "danger_count": danger_count,
            "warning_count": warning_count,
            "normal_count": normal_count,
            "district_status": "CRITICAL" if danger_count > 0 else ("ELEVATED" if warning_count > 0 else "NORMAL")
        },
        "basins": basins_map
    }
