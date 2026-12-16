"""Deterministic source tests. Only the fictional JSON fixture is opened."""
from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys
import unittest

SLUG = "j3-119-vehicle-workshop"
SOURCE = Path(__file__).resolve().parents[3]/"prototypes"/"jarvis3"/SLUG
sys.path.insert(0, str(SOURCE))
import workshop as w


def replay(x):
    return json.loads(w.encode(x))


class ServiceTest(unittest.TestCase):
    def setUp(self):
        self.data = json.loads((SOURCE/"fictional_fixture.json").read_text())
        self.vehicle, self.shop = self.data["vehicle"], self.data["workshop"]
        self.ids, self.now = self.data["service_ids"], self.data["at_minute"]

    def quote(self, ids=None, at=None):
        return w.quote_service(self.vehicle, self.shop, self.ids if ids is None else ids,
                               self.now if at is None else at)

    def order(self, q=None, at=None):
        return w.start_service(self.vehicle, self.shop, self.quote() if q is None else q,
                               self.now+5 if at is None else at)

    def complete(self, order=None, at=None):
        x = self.order() if order is None else order
        return w.complete_service(self.vehicle, self.shop, x, x["ready_minute"] if at is None else at)

    def reject(self, code, func, *args, **kwargs):
        with self.assertRaises(w.WorkshopError) as ex:
            func(*args, **kwargs)
        self.assertEqual(ex.exception.code, code)
        return ex.exception.details

    def test_diagnosis_is_read_only_after_closure(self):
        self.shop.update(open=False, closure_reason="scheduled_break")
        after = deepcopy((self.vehicle, self.shop))
        d = w.diagnose(self.vehicle, self.shop)
        self.assertEqual(len(d["inspection"]), 9)
        self.assertEqual(d["service_state"], "CLOSED")
        self.assertEqual(d["closure_reason"], "scheduled_break")
        self.assertEqual(d["driving_recommendation"], "inspect_and_recover")
        self.assertEqual(after, (self.vehicle, self.shop))

    def test_open_unstaffed(self):
        self.shop["staffed"] = False
        self.assertEqual(w.diagnose(self.vehicle, self.shop)["service_state"], "UNSTAFFED")
        self.reject("UNSTAFFED", self.quote)

    def test_closed_quote(self):
        self.shop.update(open=False, closure_reason="maintenance")
        self.assertEqual(self.reject("CLOSED", self.quote), {"closure_reason": "maintenance"})

    def test_missing_parts_visible_in_diagnosis_and_quote_fails(self):
        self.shop["stock"].pop("brake_fluid")
        d = w.diagnose(self.vehicle, self.shop)
        brakes = next(x for x in d["available_requests"] if x["component"] == "brakes")
        self.assertEqual(brakes["missing_parts"], {"brake_fluid": 1})
        self.assertEqual(self.reject("PARTS_UNAVAILABLE", self.quote), {"missing": {"brake_fluid": 1}})

    def test_joint_quote_estimates_only_named_jobs(self):
        q = self.quote()
        self.assertEqual(q["parts"], {"pad_set":2, "brake_fluid":1, "engine_oil":1})
        self.assertEqual(q["labor_minutes"], 84)
        self.assertIsNone(q["fee_minor_units"])
        self.assertEqual(q["economy"], "not_connected")
        self.assertEqual(q["quote_id"], self.quote(list(reversed(self.ids)))["quote_id"])

    def test_preventive_work_does_not_restore_damaged_component(self):
        self.vehicle["components"]["engine"] = 3300
        self.reject("SERVICE_NOT_INDICATED", self.quote, ["service_engine_oil"])
        self.shop["stock"]["engine_rebuild_kit"] = 1
        q = self.quote(["rebuild_engine"])
        self.assertEqual(q["jobs"][0]["after"], 8500)

    def test_no_repair_all_and_no_tidying_healthy_component(self):
        self.reject("INVALID_REQUEST", self.quote, ["repair_all"])
        self.reject("INVALID_REQUEST", self.quote, [])
        self.reject("INVALID_REQUEST", self.quote, list(w.WORK)[:4])
        self.reject("SERVICE_NOT_INDICATED", self.quote, ["replace_battery"])

    def test_duplicates_fail_before_parts_change(self):
        self.reject("DUPLICATE_COMPONENT", self.quote, ["replace_brakes", "replace_brakes"])
        self.assertEqual(self.shop["stock"]["pad_set"], 2)

    def test_preventive_is_bounded_and_target_specific(self):
        self.vehicle["components"]["cooling"] = 9510
        q = self.quote(["service_coolant"])
        self.assertEqual(q["jobs"][0]["after"], 9550)
        self.assertEqual(q["jobs"][0]["before"], 9510)
        v = self.complete(self.order(q))["vehicle"]
        self.assertEqual(v["components"]["cooling"], 9550)
        self.reject("SERVICE_NOT_INDICATED", w.quote_service, v, self.shop, ["service_coolant"], self.now)

    def test_service_window_start_edge(self):
        q = self.quote()
        self.reject("QUOTE_EXPIRED_OR_EARLY", self.order, q, self.now-1)
        self.order(q, self.now)
        self.order(q, q["start_before_minute"]-1)
        self.reject("QUOTE_EXPIRED_OR_EARLY", self.order, q, q["start_before_minute"])

    def test_real_fixture_work_time_and_ready_edge(self):
        order = self.order()
        self.assertEqual(order["ready_minute"], order["start_minute"]+84)
        after = deepcopy((self.vehicle, self.shop))
        self.assertEqual(self.reject("WORK_NOT_READY", self.complete, order,
                                     order["ready_minute"]-1), {"ready_minute":order["ready_minute"]})
        self.assertEqual(after, (self.vehicle, self.shop))
        self.complete(order, order["ready_minute"])

    def test_namespaced_identity_survives_and_case_is_not_normalized(self):
        self.assertEqual(self.vehicle["vehicle_id"], "lr119:demo-001")
        q = self.quote()
        self.assertEqual(q["vehicle_id"], "lr119:demo-001")
        self.assertEqual(self.complete()["vehicle"]["vehicle_id"], "lr119:demo-001")
        self.vehicle["vehicle_id"] = "LR119:demo-001"
        self.reject("STALE_IDENTITY", self.order, q)

    def test_changed_vehicle_identity(self):
        q = self.quote()
        self.vehicle["vehicle_id"] = "Fictional-Sarband-02"
        self.reject("STALE_IDENTITY", self.order, q)

    def test_changed_workshop_identity(self):
        q = self.quote()
        self.shop["workshop_id"] = "Another-Fixture"
        self.reject("STALE_IDENTITY", self.order, q)

    def test_changed_vehicle_component_rejects(self):
        q = self.quote()
        self.vehicle["components"]["battery"] -= 1
        self.reject("STALE_CONDITION", self.order, q)

    def test_changed_workshop_revision_rejects_even_without_stock_change(self):
        q = self.quote()
        self.shop["revision"] += 1
        self.reject("STALE_REVISION", self.order, q)

    def test_changed_stock_without_revision_rejects(self):
        q = self.quote()
        self.shop["stock"]["pad_set"] -= 1
        self.reject("STALE_STOCK_OR_GATE", self.order, q)

    def test_staffing_change_during_work_rejects(self):
        order = self.order()
        self.shop.update(staffed=False)
        self.reject("UNSTAFFED", self.complete, order)

    def test_competing_tickets_cannot_both_apply_to_live_revision(self):
        brakes = self.order(self.quote(["replace_brakes"]))
        tires = self.order(self.quote(["replace_tires"]))
        first = self.complete(brakes)
        self.shop, self.vehicle = first["workshop"], first["vehicle"]
        self.reject("STALE_CONDITION", self.complete, tires)
        self.assertEqual(self.shop["stock"]["tire"], 4)

    def test_one_time_consumes_exact_stock_after_authorization_only(self):
        before = deepcopy((self.vehicle, self.shop))
        order = self.order()
        self.assertEqual(before, (self.vehicle, self.shop))
        x = self.complete(order)
        a, b = x["vehicle"], x["workshop"]
        self.assertEqual(before, (self.vehicle, self.shop))
        self.assertEqual(b["revision"], self.shop["revision"]+1)
        self.assertEqual(b["stock"], self.shop["stock"] | {"pad_set":0, "brake_fluid":0, "engine_oil":2})
        self.assertEqual(a["components"], self.vehicle["components"] | {"brakes":9400,"engine":8300})
        self.assertEqual(x["receipt"]["vehicle_id"], self.vehicle["vehicle_id"])
        self.reject("STALE_CONDITION", w.complete_service, a, b, order, order["ready_minute"])
        self.reject("STALE_REVISION", w.complete_service, self.vehicle, b, order, order["ready_minute"])

    def test_unrelated_vehicle_and_workshop_values_preserved_from_latest_snapshots(self):
        order = self.order()
        v, s = deepcopy(self.vehicle), deepcopy(self.shop)
        v.update(fuel_ml=29300, odometer_m=16000001, last_sample_id=106, fuel_remainder=70)
        v["wear_remainder"]["brakes"] = 100
        v["future_metadata"]["fixture_note"] = "Changed after quotation"
        s["future_metadata"]["fixture_note"] = "Still not workshop-owned"
        fresh = w.complete_service(v, s, order, order["ready_minute"])
        self.assertEqual({k:x for k,x in v.items() if k != "components"},
                         {k:x for k,x in fresh["vehicle"].items() if k != "components"})
        self.assertEqual(s["future_metadata"], fresh["workshop"]["future_metadata"])
        fresh["vehicle"]["future_metadata"]["fixture_note"] = "not shared"
        self.assertEqual(v["future_metadata"]["fixture_note"], "Changed after quotation")

    def test_tampered_quote_rejects_even_with_new_hash(self):
        q = self.quote()
        q["jobs"][0]["after"] = 10000
        q["quote_id"] = w.stamp("workshop-quote-v1", {k:v for k,v in q.items() if k!="quote_id"})
        self.reject("INVALID_QUOTE", self.order, q)

    def test_tampered_order_rejects_early_completion(self):
        order = self.order()
        order["ready_minute"] = order["start_minute"]
        order["work_order_id"] = w.stamp("workshop-order-v1",
                                        {k:v for k,v in order.items() if k!="work_order_id"})
        self.reject("INVALID_WORK_ORDER", self.complete, order)

    def test_round_trip_is_byte_deterministic(self):
        q = self.quote()
        order = self.order(q)
        x = self.complete(order)
        q2 = w.quote_service(replay(self.vehicle), replay(self.shop), list(reversed(self.ids)), self.now)
        order2 = w.start_service(replay(self.vehicle), replay(self.shop), replay(q2), self.now+5)
        x2 = w.complete_service(replay(self.vehicle), replay(self.shop), replay(order2), order2["ready_minute"])
        self.assertEqual(w.encode(q), w.encode(q2))
        self.assertEqual(w.encode(order), w.encode(order2))
        self.assertEqual(w.encode(x), w.encode(x2))

    def test_invalid_schema_and_values(self):
        for bad in (-1, 10001, 5.3, True, "10000"):
            with self.subTest(bad=bad):
                changed = deepcopy(self.vehicle)
                changed["components"]["tires"] = bad
                self.reject("INVALID_COMPONENTS", w.diagnose, changed, self.shop)
        changed = deepcopy(self.vehicle)
        del changed["components"]["battery"]
        self.reject("INVALID_COMPONENTS", w.diagnose, changed, self.shop)
        self.reject("INVALID_VEHICLE", w.diagnose, self.vehicle | {"vehicle_id":"../not-identity"}, self.shop)

    def test_invalid_stock_gate_and_game_minute(self):
        self.reject("INVALID_STOCK", w.diagnose, self.vehicle, self.shop | {"stock":{"tire":-1}})
        self.reject("INVALID_STOCK", w.diagnose, self.vehicle, self.shop | {"stock":{"tire":True}})
        self.reject("INVALID_SERVICE_GATE", w.diagnose, self.vehicle, self.shop | {"open":1})
        self.reject("INVALID_SERVICE_GATE", w.diagnose, self.vehicle,
                    self.shop | {"closure_reason":"closed_but_open"})
        self.reject("INVALID_TIME", self.quote, self.ids, True)
        self.reject("INVALID_TIME", self.quote, self.ids, -1)

    def test_monotonic_revision_saturates_safely(self):
        self.shop["revision"] = w.MAX-1
        x = self.complete()
        self.assertEqual(x["workshop"]["revision"], w.MAX)
        w.diagnose(x["vehicle"], x["workshop"])
        self.reject("REVISION_EXHAUSTED", w.quote_service, x["vehicle"], x["workshop"], ["replace_tires"], 2000)

    def test_monotonic_tuning_by_component_and_maintains_permyriad(self):
        for method, job in w.WORK.items():
            for old in range(0, 10001, 10):
                if not w.can_service(job, old):
                    continue
                option = w.option(method, job, old)
                self.assertGreater(option["after"], old)
                self.assertLess(option["after"], 10000)
                self.assertTrue(all(n >= 1 for n in option["parts"].values()))
                self.assertGreater(option["minutes"], 0)
                if job.preventive:
                    self.assertLessEqual(option["after"]-old, 650)

    def test_cli_lifecycle(self):
        cli = [sys.executable, "-B", str(SOURCE/"workshop.py")]
        def step(name, data):
            p = subprocess.run(cli+[name], input=w.encode(data), capture_output=True, check=True)
            return json.loads(p.stdout)
        d = step("diagnose", self.data)
        self.assertEqual(len(d["inspection"]), 9)
        q = step("quote", self.data)
        order = step("start", self.data | {"quote":q})
        x = step("complete", self.data | {"order":order, "at_minute":order["ready_minute"]})
        self.assertEqual(x["vehicle"]["components"]["brakes"], 9400)
        self.assertEqual(x["vehicle"]["fuel_ml"], self.vehicle["fuel_ml"])

    def test_cli_limits_json_packet_size(self):
        p = subprocess.run([sys.executable, str(SOURCE/"workshop.py"),"quote"],
                           input=b" "*w.MAX_JSON_BYTES+b"{}", capture_output=True)
        self.assertEqual(p.returncode, 2)
        self.assertEqual(p.stdout, b"")
        self.assertEqual(json.loads(p.stderr)["error"], "INPUT_TOO_LARGE")

    def test_cli_rejects_duplicate_json_keys_without_success_payload(self):
        p = subprocess.run([sys.executable, str(SOURCE/"workshop.py"),"quote"],
                           input=b'{"vehicle":4,"vehicle":{},"workshop":null}', capture_output=True)
        self.assertEqual(p.returncode, 2)
        self.assertEqual(p.stdout, b"")
        self.assertEqual(json.loads(p.stderr)["error"], "DUPLICATE_JSON_KEY")


if __name__ == "__main__":
    unittest.main()
