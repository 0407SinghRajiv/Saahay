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


class TestCommunityVerificationSystem(unittest.TestCase):
    def setUp(self):
        incident_workflow.INCIDENTS_WORKFLOW_STORE.clear()
        incident_workflow.AUTHORITY_NOTIFICATIONS_STORE.clear()
        incident_workflow.INCIDENT_CONFIRMATIONS_STORE.clear()
        incident_workflow.CLASSIFICATION_RULES_STORE[:] = copy.deepcopy(
            incident_workflow.DEFAULT_CLASSIFICATION_RULES
        )
        main.IDEMPOTENCY_STORE.clear()
        notification_service.CITIZEN_NOTIFICATIONS_STORE.clear()
        notification_service.CITIZEN_PROFILES_CACHE[:] = [
            {"id": "cit-a", "taluka": "Khed", "role": "resident"},
            {"id": "cit-b", "taluka": "Khed", "role": "resident"},
            {"id": "cit-c", "taluka": "Khed", "role": "resident"},
            {"id": "cit-d", "taluka": "Khed", "role": "resident"},
            {"id": "cit-e", "taluka": "Khed", "role": "resident"},
            {"id": "cit-other", "taluka": "Chiplun", "role": "resident"},
        ]
        self.client = TestClient(main.app)

    def _report_khed_flood(self):
        khed = next(t for t in TALUKAS if t["name"] == "Khed")
        res = self.client.post(
            "/incidents/report",
            json={
                "category": "Flood",
                "title": "Flooding near Khed market",
                "description": "Rising floodwater blocking main street",
                "severity": "High",
                "taluka": "Khed",
                "location": "Khed Market Road",
                "lat": khed["lat"] + 0.001,
                "long": khed["long"] + 0.001,
                "user_id": "cit-a",
                "client_request_id": "req-verif-1",
            },
        )
        self.assertEqual(res.status_code, 200)
        return res.json()["incident"]

    def test_full_community_verification_lifecycle_and_threshold(self):
        inc = self._report_khed_flood()
        inc_id = inc["id"]
        self.assertEqual(inc["status"], "community_reported")
        self.assertEqual(inc["community_verification_status"], "community_unverified")
        self.assertEqual(inc["community_confirm_threshold"], 3)

        # Scenario 2 & 9: Khed citizens get alert; Chiplun citizen does not
        b_notifs = self.client.get("/notifications/citizen", params={"user_id": "cit-b"}).json()
        other_notifs = self.client.get("/notifications/citizen", params={"user_id": "cit-other"}).json()
        self.assertEqual(b_notifs["count"], 1)
        self.assertEqual(other_notifs["count"], 0)

        # Scenario 7: Original reporter CANNOT confirm their own report
        self_vote = self.client.post(
            f"/incidents/{inc_id}/confirm",
            json={"user_id": "cit-a", "vote_type": "confirm"},
        )
        self.assertEqual(self_vote.status_code, 403)

        # Scenario 4: Citizen B confirms -> count 1, still community_unverified
        r1 = self.client.post(
            f"/incidents/{inc_id}/confirm",
            json={"user_id": "cit-b", "vote_type": "confirm"},
        )
        self.assertEqual(r1.status_code, 200)
        self.assertEqual(r1.json()["incident"]["confirm_count"], 1)
        self.assertEqual(
            r1.json()["incident"]["community_verification_status"],
            "community_unverified",
        )

        # Scenario 8: Duplicate confirmation from Citizen B rejected (409)
        dup = self.client.post(
            f"/incidents/{inc_id}/confirm",
            json={"user_id": "cit-b", "vote_type": "confirm"},
        )
        self.assertEqual(dup.status_code, 409)

        # Citizen C submits cannot_confirm -> does NOT mark false or hide report
        cannot = self.client.post(
            f"/incidents/{inc_id}/confirm",
            json={"user_id": "cit-c", "vote_type": "cannot_confirm"},
        )
        self.assertEqual(cannot.status_code, 200)
        self.assertEqual(cannot.json()["incident"]["cannot_confirm_count"], 1)
        self.assertFalse(cannot.json()["incident"]["is_stale"])
        self.assertTrue(cannot.json()["incident"]["public_map_visible"])

        # Citizen C updates vote from cannot_confirm -> confirm (count moves 1->0 and 1->2)
        switched = self.client.post(
            f"/incidents/{inc_id}/confirm",
            json={"user_id": "cit-c", "vote_type": "confirm"},
        )
        self.assertEqual(switched.status_code, 200)
        self.assertEqual(switched.json()["incident"]["cannot_confirm_count"], 0)
        self.assertEqual(switched.json()["incident"]["confirm_count"], 2)
        self.assertEqual(
            switched.json()["incident"]["community_verification_status"],
            "community_unverified",
        )

        # Citizen E flags inaccurate -> does NOT delete or hide report
        flag = self.client.post(
            f"/incidents/{inc_id}/confirm",
            json={"user_id": "cit-e", "vote_type": "inaccurate"},
        )
        self.assertEqual(flag.status_code, 200)
        self.assertEqual(flag.json()["incident"]["inaccurate_count"], 1)
        self.assertTrue(flag.json()["incident"]["public_map_visible"])

        # Scenario 5 & 6: 3rd distinct citizen (D) confirms -> community_confirmed (NEVER officially_verified)
        r3 = self.client.post(
            f"/incidents/{inc_id}/confirm",
            json={"user_id": "cit-d", "vote_type": "confirm"},
        )
        self.assertEqual(r3.status_code, 200)
        inc_after = r3.json()["incident"]
        self.assertEqual(inc_after["confirm_count"], 3)
        self.assertEqual(inc_after["community_verification_status"], "community_confirmed")
        self.assertNotEqual(inc_after["community_verification_status"], "officially_verified")
        self.assertFalse(inc_after["official_warning"])

        # Scenario 12: Citizen CANNOT assign officially_verified status
        spoof = self.client.post(
            f"/incidents/{inc_id}/verify",
            json={"action": "verify", "role": "CITIZEN"},
        )
        self.assertEqual(spoof.status_code, 403)

        # Authorized authority CAN assign officially_verified
        auth_ok = self.client.post(
            f"/incidents/{inc_id}/verify",
            json={"action": "verify", "role": "DISTRICT_AUTHORITY", "verified_by": "DDMO"},
        )
        self.assertEqual(auth_ok.status_code, 200)
        self.assertEqual(
            auth_ok.json()["incident"]["community_verification_status"],
            "officially_verified",
        )

    def test_pothole_remains_in_authority_validation_workflow(self):
        khed = next(t for t in TALUKAS if t["name"] == "Khed")
        res = self.client.post(
            "/incidents/report",
            json={
                "category": "Potholes",
                "title": "Pothole near bus stand",
                "description": "Small road pothole",
                "severity": "Moderate",
                "taluka": "Khed",
                "lat": khed["lat"],
                "long": khed["long"],
                "user_id": "cit-a",
            },
        )
        self.assertEqual(res.status_code, 200)
        self.assertEqual(res.json()["incident"]["status"], "pending_verification")
        self.assertEqual(res.json()["community_notifications_created"], 0)


if __name__ == "__main__":
    unittest.main()
