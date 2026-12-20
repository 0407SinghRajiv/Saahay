import copy
import os
import sys
import unittest

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import incident_workflow  # noqa: E402
import main  # noqa: E402
from ml_service import TALUKAS  # noqa: E402
from services import notification_service  # noqa: E402


class TestTalukaNotificationsAndPriority(unittest.TestCase):
    def setUp(self):
        incident_workflow.INCIDENTS_WORKFLOW_STORE.clear()
        incident_workflow.AUTHORITY_NOTIFICATIONS_STORE.clear()
        incident_workflow.INCIDENT_CONFIRMATIONS_STORE.clear()
        incident_workflow.CLASSIFICATION_RULES_STORE[:] = copy.deepcopy(
            incident_workflow.DEFAULT_CLASSIFICATION_RULES
        )
        main.IDEMPOTENCY_STORE.clear()
        notification_service.CITIZEN_NOTIFICATIONS_STORE.clear()
        notification_service.CITIZEN_DEVICE_TOKENS_STORE.clear()
        notification_service.CITIZEN_PROFILES_CACHE[:] = [
            {"id": "user-khed-1", "taluka": "Khed", "role": "resident"},
            {"id": "user-khed-2", "taluka": "Khed", "role": "volunteer"},
            {"id": "user-chiplun-1", "taluka": "Chiplun", "role": "resident"},
            {"id": "user-dapoli-1", "taluka": "Dapoli", "role": "resident"},
            {"id": "auth-khed-1", "taluka": "Khed", "role": "taluka_authority"},
        ]
        self.client = TestClient(main.app)

    def test_khed_coordinates_resolve_to_khed_ignoring_spoofed_profile_taluka(self):
        khed_ref = next(t for t in TALUKAS if t["name"] == "Khed")
        resolved = notification_service.resolve_taluka_from_coordinates(
            lat=khed_ref["lat"] + 0.004,
            lon=khed_ref["long"] + 0.002,
            talukas=TALUKAS,
            fallback_taluka="Chiplun",
        )
        self.assertEqual(resolved["taluka"], "Khed")
        self.assertEqual(resolved["source"], "nearest_taluka_centroid")

    def test_polygon_boundary_takes_precedence_over_centroid(self):
        test_poly = [
            {
                "taluka_name": "Khed",
                "boundary_geojson": {
                    "type": "Polygon",
                    "coordinates": [
                        [
                            [73.30, 17.60],
                            [73.50, 17.60],
                            [73.50, 17.80],
                            [73.30, 17.80],
                            [73.30, 17.60],
                        ]
                    ],
                },
            }
        ]
        res = notification_service.resolve_taluka_from_coordinates(
            lat=17.65,
            lon=73.40,
            talukas=TALUKAS,
            boundary_polygons=test_poly,
            fallback_taluka="Dapoli",
        )
        self.assertEqual(res["taluka"], "Khed")
        self.assertEqual(res["source"], "boundary_polygon")

    def test_reverse_geocode_town_resolves_khed_dynamically(self):
        res = notification_service.resolve_taluka_from_coordinates(
            lat=17.60,
            lon=73.48,
            talukas=TALUKAS,
            reverse_geocode_data={"address": {"town": "Lote"}, "display_name": "Lote, Maharashtra"},
            fallback_taluka="Chiplun",
        )
        self.assertEqual(res["taluka"], "Khed")
        self.assertEqual(res["source"], "reverse_geocode_town")

    def test_khed_flood_notifies_only_khed_citizens_not_chiplun_or_dapoli(self):
        khed_ref = next(t for t in TALUKAS if t["name"] == "Khed")
        res = self.client.post(
            "/incidents/report",
            json={
                "category": "Flood",
                "title": "Flooding near Chinchnaka",
                "description": "Rising floodwater crossing the road.",
                "severity": "High",
                # Deliberately spoof reporter taluka as Chiplun to verify coords win
                "taluka": "Chiplun",
                "lat": khed_ref["lat"] + 0.002,
                "long": khed_ref["long"] + 0.001,
                "user_id": "reporter-1",
                "client_request_id": "req-khed-flood-1",
            },
        )
        self.assertEqual(res.status_code, 200)
        body = res.json()
        self.assertEqual(body["resolved_taluka"]["taluka"], "Khed")
        self.assertEqual(body["incident"]["taluka"], "Khed")
        self.assertEqual(body["incident"]["status"], "community_reported")
        self.assertFalse(body["incident"]["official_warning"])
        self.assertEqual(body["community_notifications_created"], 2)

        khed_u1 = self.client.get("/notifications/citizen", params={"user_id": "user-khed-1"}).json()
        khed_u2 = self.client.get("/notifications/citizen", params={"user_id": "user-khed-2"}).json()
        chiplun_u1 = self.client.get("/notifications/citizen", params={"user_id": "user-chiplun-1"}).json()
        dapoli_u1 = self.client.get("/notifications/citizen", params={"user_id": "user-dapoli-1"}).json()
        auth_khed = self.client.get("/notifications/citizen", params={"user_id": "auth-khed-1"}).json()

        self.assertEqual(khed_u1["count"], 1)
        self.assertEqual(khed_u2["count"], 1)
        self.assertEqual(chiplun_u1["count"], 0)
        self.assertEqual(dapoli_u1["count"], 0)
        self.assertEqual(auth_khed["count"], 0)
        self.assertIn("Unverified", khed_u1["notifications"][0]["title"])

        # Mark read only affects the recipient's own record
        notif_id = khed_u1["notifications"][0]["id"]
        wrong_user = self.client.post(f"/notifications/{notif_id}/read", json={"user_id": "user-chiplun-1"})
        self.assertEqual(wrong_user.status_code, 404)

        right_user = self.client.post(f"/notifications/{notif_id}/read", json={"user_id": "user-khed-1"})
        self.assertEqual(right_user.status_code, 200)
        self.assertTrue(right_user.json()["notification"]["is_read"])

        # Khed user 2 stays unread
        khed_u2_after = self.client.get("/notifications/citizen", params={"user_id": "user-khed-2"}).json()
        self.assertFalse(khed_u2_after["notifications"][0]["is_read"])

    def test_civic_complaints_never_send_immediate_community_alerts(self):
        khed_ref = next(t for t in TALUKAS if t["name"] == "Khed")
        for idx, cat in enumerate(["Potholes", "Broken Streetlights", "Minor Road Damage"]):
            res = self.client.post(
                "/incidents/report",
                json={
                    "category": cat,
                    "title": f"{cat} complaint",
                    "description": f"Civic issue {cat}",
                    "severity": "Moderate",
                    "taluka": "Khed",
                    "lat": khed_ref["lat"] + idx * 0.003,
                    "long": khed_ref["long"],
                    "user_id": f"citizen-civic-{idx}",
                },
            )
            self.assertEqual(res.status_code, 200)
            self.assertEqual(res.json()["incident"]["status"], "pending_verification")
            self.assertEqual(res.json()["community_notifications_created"], 0)

        all_notifs = self.client.get("/notifications/citizen").json()
        self.assertEqual(all_notifs["count"], 0)

    def test_duplicate_notification_prevention_and_device_token_registration(self):
        inc = {
            "id": "inc-dup-notif-1",
            "category": "Flood",
            "title": "Flash flood alert",
            "location": "Market Bridge",
            "status": "community_reported",
            "severity": "Critical",
            "latitude": 17.72,
            "longitude": 73.39,
        }
        first = notification_service.create_community_notifications_for_incident(
            incident=inc, affected_taluka="Khed"
        )
        second = notification_service.create_community_notifications_for_incident(
            incident=inc, affected_taluka="Khed"
        )
        self.assertEqual(len(first), 2)
        self.assertEqual(len(second), 0)

        tok = self.client.post(
            "/notifications/device-token",
            json={
                "user_id": "user-khed-1",
                "fcm_token": "fake-token-123",
                "platform": "android",
                "taluka": "Khed",
            },
        )
        self.assertEqual(tok.status_code, 200)
        self.assertTrue(tok.json()["token_registered"])


if __name__ == "__main__":
    unittest.main()
