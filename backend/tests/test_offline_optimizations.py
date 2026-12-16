import sys
import unittest
from pathlib import Path
from unittest.mock import AsyncMock, patch

from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

import main as backend_main  # noqa: E402


class BackendOptimizationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.client = TestClient(backend_main.app)

    def test_health_endpoint_lightweight(self):
        res = self.client.get("/health")
        self.assertEqual(res.status_code, 200)
        body = res.json()
        self.assertEqual(body["status"], "online")
        self.assertTrue(body["ml_ready"])
        self.assertIn("uptime_sec", body)
        self.assertIn("server_time", body)
        self.assertEqual(res.headers.get("cache-control"), "no-store")

    def test_gzip_compression_enabled_on_large_responses(self):
        res = self.client.get(
            "/talukas",
            headers={"Accept-Encoding": "gzip"},
        )
        self.assertEqual(res.status_code, 200)
        self.assertEqual(res.headers.get("content-encoding"), "gzip")
        self.assertEqual(len(res.json()), 9)

    def test_pagination_headers_and_slicing(self):
        res_all = self.client.get("/shelters")
        self.assertEqual(res_all.status_code, 200)
        total = len(res_all.json())
        self.assertGreaterEqual(total, 5)
        self.assertEqual(res_all.headers.get("x-total-count"), str(total))

        res_page = self.client.get("/shelters?limit=2&offset=1")
        self.assertEqual(res_page.status_code, 200)
        page_items = res_page.json()
        self.assertEqual(len(page_items), 2)
        self.assertEqual(page_items[0]["id"], res_all.json()[1]["id"])
        self.assertEqual(res_page.headers.get("x-total-count"), str(total))
        self.assertEqual(res_page.headers.get("x-has-more"), "true")

    def test_sos_idempotency_prevents_duplicates(self):
        initial_count = len(backend_main.SOS_STORE)
        payload = {
            "taluka": "Chiplun",
            "lat": 17.532,
            "long": 73.524,
            "victim_count": 3,
            "water_level": "Flood / Water Trapped",
            "contact_name": "Test Citizen",
            "contact_phone": "+919820012345",
            "address_description": "Near ST Stand",
            "client_request_id": "sos-req-unique-001",
        }
        first = self.client.post("/sos", json=payload)
        self.assertEqual(first.status_code, 200)
        first_body = first.json()
        self.assertTrue(first_body["success"])
        self.assertFalse(first_body["deduplicated"])
        self.assertEqual(len(backend_main.SOS_STORE), initial_count + 1)

        # Retry with exact same client_request_id must deduplicate
        second = self.client.post("/sos", json=payload)
        self.assertEqual(second.status_code, 200)
        second_body = second.json()
        self.assertTrue(second_body["deduplicated"])
        self.assertEqual(second_body["sos"]["id"], first_body["sos"]["id"])
        self.assertEqual(len(backend_main.SOS_STORE), initial_count + 1)

    def test_combined_citizen_dashboard_endpoint_partial_failure_safe(self):
        fake_weather_raw = {
            "current": {
                "precipitation": 18.5,
                "relative_humidity_2m": 88.0,
                "temperature_2m": 27.2,
                "wind_speed_10m": 16.0,
                "time": "2026-12-16T12:00",
            },
            "daily": {
                "time": [f"2026-12-{10+i:02d}" for i in range(10)],
                "precipitation_sum": [12.0] * 10,
                "temperature_2m_max": [29.0] * 10,
                "temperature_2m_min": [23.0] * 10,
                "relative_humidity_2m_mean": [85.0] * 10,
                "wind_speed_10m_max": [15.0] * 10,
                "et0_fao_evapotranspiration": [3.0] * 10,
            },
            "hourly": {
                "time": ["2026-12-16T12:00"],
                "precipitation": [2.0],
                "temperature_2m": [27.2],
                "relative_humidity_2m": [88.0],
            },
        }

        with (
            patch.object(
                backend_main,
                "fetch_openmeteo_data",
                new=AsyncMock(return_value=fake_weather_raw),
            ),
            patch.object(
                backend_main,
                "fetch_river_flood_forecast",
                new=AsyncMock(side_effect=RuntimeError("GloFAS timeout")),
            ),
        ):
            res = self.client.get("/dashboard/Chiplun?include_shelters=true")
            self.assertEqual(res.status_code, 200)
            body = res.json()
            self.assertEqual(body["taluka"], "Chiplun")
            self.assertIsNotNone(body["weather"])
            self.assertNotIn("raw_daily", body["weather"])
            self.assertIsNotNone(body["prediction"])
            self.assertIsNone(body["river_telemetry"])
            self.assertIn("river_telemetry", body["errors"])
            self.assertIn("shelters", body)

    def test_combined_authority_dashboard_endpoint(self):
        with patch.object(
            backend_main,
            "fetch_all_river_flood_forecasts",
            new=AsyncMock(return_value={"total_basins": 9, "basins": {}}),
        ):
            res = self.client.get("/authority/dashboard?taluka=Chiplun")
            self.assertEqual(res.status_code, 200)
            body = res.json()
            self.assertIn("kpis", body)
            self.assertIn("sos", body)
            self.assertIn("alerts", body)
            self.assertIn("shelters", body)
            self.assertIn("resource_teams", body)
            self.assertIn("damage_photos", body)
            self.assertEqual(body["river_telemetry"]["total_basins"], 9)


if __name__ == "__main__":
    unittest.main()
