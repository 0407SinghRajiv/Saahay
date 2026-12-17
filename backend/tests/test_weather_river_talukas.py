import os
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main as backend_main  # noqa: E402
import river_flood_service  # noqa: E402


def _make_fake_openmeteo(rain: float = 14.5, temp: float = 28.4):
    today_ist = datetime.now(backend_main.IST_TZ).date()
    dates = [(today_ist + timedelta(days=offset)).strftime("%Y-%m-%d") for offset in range(-7, 7)]
    return {
        "current": {
            "precipitation": rain,
            "relative_humidity_2m": 82.0,
            "temperature_2m": temp,
            "wind_speed_10m": 15.0,
            "time": f"{today_ist.strftime('%Y-%m-%d')}T14:00",
        },
        "hourly": {
            "time": [f"{today_ist.strftime('%Y-%m-%d')}T14:00"],
            "precipitation": [rain],
            "temperature_2m": [temp],
            "relative_humidity_2m": [82.0],
        },
        "daily": {
            "time": dates,
            "precipitation_sum": [rain] * len(dates),
            "temperature_2m_max": [temp + 2] * len(dates),
            "temperature_2m_min": [temp - 4] * len(dates),
            "relative_humidity_2m_mean": [82.0] * len(dates),
            "wind_speed_10m_max": [18.0] * len(dates),
            "et0_fao_evapotranspiration": [3.1] * len(dates),
        },
    }


class TestWeatherRiverAndTalukas(unittest.TestCase):
    def setUp(self):
        backend_main.WEATHER_CACHE.clear()
        backend_main.WEATHER_LAST_META.clear()
        river_flood_service.TELEMETRY_CACHE.clear()
        self.client = TestClient(backend_main.app)

    def test_weather_refresh_ttl_and_stale_retention_independent_of_ml(self):
        first_res = MagicMock()
        first_res.status_code = 200
        first_res.json.return_value = _make_fake_openmeteo(rain=11.0, temp=27.5)

        second_res = MagicMock()
        second_res.status_code = 200
        second_res.json.return_value = _make_fake_openmeteo(rain=44.0, temp=25.0)

        fail_res = MagicMock()
        fail_res.status_code = 503
        fail_res.json.return_value = {"error": True, "reason": "Upstream down"}

        with patch.object(
            backend_main.http_client,
            "get",
            new=AsyncMock(side_effect=[first_res]),
        ):
            r1 = self.client.get("/weather/Chiplun")
            self.assertEqual(r1.status_code, 200)
            b1 = r1.json()
            self.assertFalse(b1["cached"])
            self.assertFalse(b1["stale"])
            self.assertEqual(b1["weather_status"], "live")
            self.assertEqual(b1["current"]["rainfall_24h"], 11.0)
            ts1 = b1["fetched_at"]

        # Running ML /predict must NOT refresh or mutate cached weather timestamp
        pred = self.client.post("/predict", json={"taluka": "Chiplun", "rain_lag1": 90.0})
        self.assertEqual(pred.status_code, 200)

        # Within TTL without refresh=true -> cached=True, same fetched_at
        r_cached = self.client.get("/weather/Chiplun")
        self.assertEqual(r_cached.status_code, 200)
        self.assertTrue(r_cached.json()["cached"])
        self.assertEqual(r_cached.json()["weather_status"], "cached")
        self.assertEqual(r_cached.json()["fetched_at"], ts1)

        # Force refresh -> fetches fresh live data even within TTL
        with patch.object(
            backend_main.http_client,
            "get",
            new=AsyncMock(side_effect=[second_res]),
        ):
            r_fresh = self.client.get("/weather/Chiplun?refresh=true")
            self.assertEqual(r_fresh.status_code, 200)
            b2 = r_fresh.json()
            self.assertFalse(b2["cached"])
            self.assertFalse(b2["stale"])
            self.assertEqual(b2["weather_status"], "live")
            self.assertEqual(b2["current"]["rainfall_24h"], 44.0)
            ts2 = b2["fetched_at"]

        # Simulate upstream outage on refresh=true -> returns stale cached data with preserved timestamp
        with patch.object(
            backend_main.http_client,
            "get",
            new=AsyncMock(return_value=fail_res),
        ):
            r_stale = self.client.get("/weather/Chiplun?refresh=true")
            self.assertEqual(r_stale.status_code, 200)
            b3 = r_stale.json()
            self.assertTrue(b3["stale"])
            self.assertEqual(b3["weather_status"], "stale")
            self.assertEqual(b3["fetched_at"], ts2)
            self.assertEqual(b3["current"]["rainfall_24h"], 44.0)

    def test_river_telemetry_splits_historical_and_forecast_without_fake_data(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            temp_db = Path(tmpdir) / "observations.db"
            today_ist = datetime.now(river_flood_service.IST_TZ).date()
            all_dates = [(today_ist + timedelta(days=o)).strftime("%Y-%m-%d") for o in range(-7, 7)]
            discharges = [10.0 + i for i in range(len(all_dates))]

            mock_glofas = MagicMock()
            mock_glofas.status_code = 200
            mock_glofas.json.return_value = {
                "daily": {
                    "time": all_dates,
                    "river_discharge": discharges,
                }
            }

            with (
                patch.object(river_flood_service, "OBSERVATIONS_DB_PATH", temp_db),
                patch.object(
                    river_flood_service.glofas_http_client,
                    "get",
                    new=AsyncMock(return_value=mock_glofas),
                ),
            ):
                res = self.client.get("/river-telemetry/Chiplun")
                self.assertEqual(res.status_code, 200)
                body = res.json()

                hist_7 = body["historical_7days"]
                fut_7 = body["forecast_future_days"]
                hist_6h = body["historical_6hours"]

                # Historical 7 days contains ONLY dates <= today_ist
                self.assertGreaterEqual(len(hist_7), 1)
                self.assertTrue(all(pt["date"] <= today_ist.strftime("%Y-%m-%d") for pt in hist_7))
                # Future forecast contains ONLY dates > today_ist
                self.assertGreaterEqual(len(fut_7), 1)
                self.assertTrue(all(pt["date"] > today_ist.strftime("%Y-%m-%d") for pt in fut_7))
                # Real observation persisted for Past 6 Hours (not fabricated multiple hours)
                self.assertEqual(len(hist_6h), 1)

            # Upstream failure with empty cache returns UNAVAILABLE and empty lists (never fabricated values)
            river_flood_service.TELEMETRY_CACHE.clear()
            with (
                patch.object(river_flood_service, "OBSERVATIONS_DB_PATH", Path(tmpdir) / "empty.db"),
                patch.object(
                    river_flood_service.glofas_http_client,
                    "get",
                    new=AsyncMock(side_effect=RuntimeError("GloFAS timeout")),
                ),
            ):
                err_res = self.client.get("/river-telemetry/Chiplun")
                self.assertEqual(err_res.status_code, 200)
                err_body = err_res.json()
                self.assertEqual(err_body["current_status"], "UNAVAILABLE")
                self.assertTrue(err_body["historical_unavailable"])
                self.assertEqual(err_body["historical_7days"], [])
                self.assertEqual(err_body["forecast_future_days"], [])

    def test_all_talukas_handles_none_values_and_upstream_failures_without_500(self):
        # Case 1: Open-Meteo returns partial None fields in arrays
        broken_item = _make_fake_openmeteo()
        broken_item["current"]["temperature_2m"] = None
        broken_item["daily"]["precipitation_sum"][0] = None
        broken_item["daily"]["wind_speed_10m_max"] = [None] * len(broken_item["daily"]["time"])

        batch_list = [_make_fake_openmeteo() for _ in range(9)]
        batch_list[0] = broken_item

        mock_batch_res = MagicMock()
        mock_batch_res.status_code = 200
        mock_batch_res.json.return_value = batch_list

        with patch.object(
            backend_main.http_client,
            "get",
            new=AsyncMock(return_value=mock_batch_res),
        ):
            r = self.client.get("/all-talukas")
            self.assertEqual(r.status_code, 200)
            body = r.json()
            self.assertEqual(len(body["talukas"]), 9)
            self.assertEqual(body["errors"], {})

        # Case 2: Total upstream outage must return structured JSON (never 500)
        backend_main.WEATHER_CACHE.clear()
        with patch.object(
            backend_main.http_client,
            "get",
            new=AsyncMock(side_effect=RuntimeError("Network unreachable")),
        ):
            outage = self.client.get("/all-talukas")
            self.assertEqual(outage.status_code, 200)
            outage_body = outage.json()
            self.assertIn("talukas", outage_body)
            self.assertIn("errors", outage_body)
            self.assertEqual(outage_body["weather_status"], "unavailable")


if __name__ == "__main__":
    unittest.main()
