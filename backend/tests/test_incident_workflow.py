import copy
import os
import sys
import unittest
from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import incident_workflow  # noqa: E402
import main  # noqa: E402


class TestRiskBasedIncidentWorkflow(unittest.TestCase):
    def setUp(self):
        incident_workflow.INCIDENTS_WORKFLOW_STORE.clear()
        incident_workflow.AUTHORITY_NOTIFICATIONS_STORE.clear()
        incident_workflow.INCIDENT_CONFIRMATIONS_STORE.clear()
        incident_workflow.CLASSIFICATION_RULES_STORE[:] = copy.deepcopy(
            incident_workflow.DEFAULT_CLASSIFICATION_RULES
        )
        main.IDEMPOTENCY_STORE.clear()
        self.client = TestClient(main.app)

    def test_critical_disaster_is_immediately_visible_and_not_official_warning(self):
        res = self.client.post(
            "/incidents/report",
            json={
                "category": "Rising Floodwater",
                "title": "Water rising near Vashishti bank",
                "description": "Rising floodwater entering ground floor shops",
                "severity": "High",
                "taluka": "Chiplun",
                "lat": 17.532,
                "long": 73.521,
                "user_id": "citizen-101",
                "client_request_id": "req-crit-1",
            },
        )
        self.assertEqual(res.status_code, 200)
        body = res.json()
        inc = body["incident"]
        self.assertEqual(inc["status"], "community_reported")
        self.assertEqual(inc["risk_classification"], "critical_disaster")
        self.assertFalse(inc["official_warning"])
        self.assertTrue(inc["public_map_visible"])
        self.assertTrue(inc["authority_notified"])

        # Visible immediately on public map
        map_res = self.client.get("/incidents/map", params={"taluka": "Chiplun"})
        self.assertEqual(map_res.status_code, 200)
        map_ids = [i["id"] for i in map_res.json()["incidents"]]
        self.assertIn(inc["id"], map_ids)

        # Authority queue received notification
        queue_res = self.client.get("/incidents/authority-queue")
        self.assertEqual(queue_res.status_code, 200)
        q_data = queue_res.json()
        self.assertEqual(q_data["critical_unverified_count"], 1)
        self.assertGreaterEqual(len(q_data["notifications"]), 1)

        # Idempotent retry does not duplicate
        retry = self.client.post(
            "/incidents/report",
            json={
                "category": "Rising Floodwater",
                "title": "Water rising near Vashishti bank",
                "severity": "High",
                "taluka": "Chiplun",
                "lat": 17.532,
                "long": 73.521,
                "client_request_id": "req-crit-1",
            },
        )
        self.assertTrue(retry.json()["deduplicated"])
        self.assertEqual(len(incident_workflow.INCIDENTS_WORKFLOW_STORE), 1)

    def test_fallen_electric_pole_hazard_eligible_for_immediate_visibility(self):
        res = self.client.post(
            "/incidents/report",
            json={
                "category": "Fallen Electric Pole",
                "title": "Live wire across market road",
                "description": "Electric pole fallen in floodwater sparking",
                "severity": "Moderate",
                "taluka": "Khed",
                "lat": 17.718,
                "long": 73.395,
                "user_id": "citizen-102",
            },
        )
        self.assertEqual(res.status_code, 200)
        inc = res.json()["incident"]
        self.assertEqual(inc["status"], "community_reported")
        self.assertEqual(inc["risk_classification"], "hazardous_infrastructure")
        self.assertTrue(inc["threat_to_safety"])

    def test_general_infrastructure_requires_authority_approval_and_reject_hides(self):
        pothole_res = self.client.post(
            "/incidents/report",
            json={
                "category": "Potholes",
                "title": "Deep pothole near bus stand",
                "description": "Road asphalt damaged near depot",
                "severity": "Low",
                "taluka": "Chiplun",
                "lat": 17.530,
                "long": 73.518,
                "user_id": "citizen-103",
            },
        )
        self.assertEqual(pothole_res.status_code, 200)
        pothole = pothole_res.json()["incident"]
        self.assertEqual(pothole["status"], "pending_verification")
        self.assertFalse(pothole["public_map_visible"])

        # Must NOT appear on public Citizen Map yet
        map_before = self.client.get("/incidents/map").json()["incidents"]
        self.assertNotIn(pothole["id"], [i["id"] for i in map_before])

        # Authority approves -> becomes visible as verified
        approve_res = self.client.post(
            f"/incidents/{pothole['id']}/verify",
            json={
                "action": "verify",
                "role": "DISTRICT_AUTHORITY",
                "verified_by": "DDMO Ratnagiri",
                "notes": "Confirmed by ward engineer",
            },
        )
        self.assertEqual(approve_res.status_code, 200)
        verified_inc = approve_res.json()["incident"]
        self.assertEqual(verified_inc["status"], "verified")
        self.assertEqual(len(verified_inc["verification_history"]), 2)

        map_after = self.client.get("/incidents/map").json()["incidents"]
        self.assertIn(pothole["id"], [i["id"] for i in map_after])

        # Rejected report must NEVER appear on public map
        light_res = self.client.post(
            "/incidents/report",
            json={
                "category": "Broken Streetlights",
                "title": "Flickering lamp post",
                "severity": "Low",
                "taluka": "Chiplun",
                "user_id": "citizen-104",
            },
        )
        light_id = light_res.json()["incident"]["id"]
        rej = self.client.post(
            f"/incidents/{light_id}/verify",
            json={
                "action": "reject",
                "role": "TALUKA_AUTHORITY",
                "notes": "Duplicate maintenance ticket already closed",
            },
        )
        self.assertEqual(rej.status_code, 200)
        self.assertEqual(rej.json()["incident"]["status"], "rejected")
        map_final = self.client.get("/incidents/map").json()["incidents"]
        self.assertNotIn(light_id, [i["id"] for i in map_final])

    def test_role_guard_blocks_citizen_verification_and_rule_changes(self):
        rep = self.client.post(
            "/incidents/report",
            json={"category": "Potholes", "title": "Test", "severity": "Low", "taluka": "Chiplun"},
        ).json()["incident"]

        unauth_verify = self.client.post(
            f"/incidents/{rep['id']}/verify",
            json={"action": "verify", "role": "CITIZEN"},
        )
        self.assertEqual(unauth_verify.status_code, 403)

        unauth_rule = self.client.put(
            "/incidents/classification-rules",
            json={
                "rule_key": "rule_potholes",
                "category_pattern": "Potholes",
                "initial_status": "community_reported",
                "role": "CITIZEN",
            },
        )
        self.assertEqual(unauth_rule.status_code, 403)

        # Authorized admin updates Broken Streetlights to instant visibility when critical
        auth_rule = self.client.put(
            "/incidents/classification-rules",
            json={
                "rule_key": "rule_streetlights_critical",
                "category_pattern": "Broken Streetlights",
                "min_severity": "Critical",
                "requires_safety_threat": True,
                "risk_classification": "hazardous_infrastructure",
                "initial_status": "community_reported",
                "public_map_visible": True,
                "notify_authority_immediately": True,
                "priority_rank": 15,
                "role": "ADMIN",
                "updated_by": "Chief Nodal Officer",
            },
        )
        self.assertEqual(auth_rule.status_code, 200)

        classified = self.client.post(
            "/incidents/classify",
            json={
                "category": "Broken Streetlights",
                "severity": "Critical",
                "threat_to_safety": True,
                "immediate_public_awareness": True,
            },
        ).json()
        self.assertEqual(classified["initial_status"], "community_reported")
        self.assertEqual(classified["rule_key"], "rule_streetlights_critical")

    def test_duplicate_detection_community_confirmation_stale_and_escalate(self):
        first = self.client.post(
            "/incidents/report",
            json={
                "category": "Landslide",
                "title": "Hillside mudslide on NH-66",
                "severity": "Critical",
                "taluka": "Sangameshwar",
                "lat": 17.185,
                "long": 73.552,
                "user_id": "citizen-a",
            },
        ).json()["incident"]

        dup_check = self.client.post(
            "/incidents/check-duplicates",
            json={"category": "Landslide", "lat": 17.1855, "long": 73.5524},
        )
        self.assertGreaterEqual(dup_check.json()["count"], 1)

        second = self.client.post(
            "/incidents/report",
            json={
                "category": "Landslide",
                "title": "Debris blocking NH-66 lane",
                "severity": "Critical",
                "taluka": "Sangameshwar",
                "lat": 17.1854,
                "long": 73.5523,
                "user_id": "citizen-b",
            },
        ).json()["incident"]
        self.assertEqual(second["duplicate_of_id"], first["id"])

        # Community confirmations (1 per user per vote type, worsened notifies authority)
        c1 = self.client.post(
            f"/incidents/{first['id']}/confirm",
            json={"user_id": "citizen-c", "vote_type": "confirm"},
        )
        self.assertEqual(c1.status_code, 200)
        self.assertEqual(c1.json()["incident"]["confirm_count"], 1)

        dup_vote = self.client.post(
            f"/incidents/{first['id']}/confirm",
            json={"user_id": "citizen-c", "vote_type": "confirm"},
        )
        self.assertEqual(dup_vote.status_code, 409)

        worsened = self.client.post(
            f"/incidents/{first['id']}/confirm",
            json={"user_id": "citizen-d", "vote_type": "worsened", "note": "Rocks still falling"},
        )
        self.assertEqual(worsened.status_code, 200)
        self.assertEqual(worsened.json()["incident"]["worsened_count"], 1)

        # Simulate aging -> stale detection -> authority revalidate + escalate to official warning
        incident_workflow.INCIDENTS_WORKFLOW_STORE[1]["created_at"] = (
            datetime.now(timezone.utc) - timedelta(hours=18)
        ).isoformat()
        sweep = self.client.post("/incidents/stale-sweep")
        self.assertGreaterEqual(sweep.json()["newly_flagged"], 1)

        escalate = self.client.post(
            f"/incidents/{first['id']}/verify",
            json={
                "action": "escalate",
                "role": "DISTRICT_AUTHORITY",
                "verified_by": "DDMO Command",
                "notes": "NH-66 closed; official diversion advisory broadcasted.",
            },
        )
        self.assertEqual(escalate.status_code, 200)
        esc_body = escalate.json()
        self.assertTrue(esc_body["incident"]["official_warning"])
        self.assertIsNotNone(esc_body["escalated_alert_id"])
        self.assertFalse(esc_body["incident"]["is_stale"])


if __name__ == "__main__":
    unittest.main()
