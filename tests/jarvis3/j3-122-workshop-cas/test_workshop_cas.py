"""Actual simultaneous writers and public entry-point checks on synthetic SQLite."""
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import threading
import unittest

SLUG="j3-122-workshop-cas"
ROOT=Path(__file__).resolve().parents[3]
PROTOTYPE=ROOT/"prototypes"/"jarvis3"/SLUG
DEMO=ROOT/"docs"/"evidence"/"jarvis3"/SLUG/"demo-receipt.json"
sys.path.insert(0,str(PROTOTYPE))
import workshop_cas as cas


def race(*operations):
    barrier=threading.Barrier(len(operations),timeout=5)
    def enter(op):
        barrier.wait()
        try:
            return op()
        except cas.Rejected as e:
            return str(e)
    with ThreadPoolExecutor(max_workers=len(operations)) as pool:
        return list(pool.map(enter,operations))


class AtomicWorkshop(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        env=os.environ.get("OROM_LR122_GIT_DIR")
        if not env:
            raise RuntimeError("Set OROM_LR122_GIT_DIR to local Git repo with exact pins")
        cls.git=Path(env).resolve()

    def setUp(self):
        self.cars,self.shops=cas.fixtures()
        self.a,self.b=(x["vehicle_id"] for x in self.cars)
        self.shop=self.shops[0]["workshop_id"]
        self.store=cas.FixtureStore(self.git,self.cars,self.shops)
        self.addCleanup(self.store.close)

    def order(self,who=None,start=1000):
        return self.store.admit_fixture_order(who or self.a,self.shop,["replace_battery"],start,start)

    def submit(self,o,token="token-fixture",time=None,**kw):
        return self.store.submit(token,o["order_id"],o["evidence_sha256"],
                                 o["ready_minute"] if time is None else time,**kw)

    def snap(self,who=None):
        return self.store.snapshot(who or self.a,self.shop)

    def reject(self,code,method,*args,**kw):
        with self.assertRaises(cas.Rejected) as e:
            method(*args,**kw)
        self.assertEqual(str(e.exception),code)

    def test_basic_custody_and_no_partial_unrelated_update(self):
        t=self.order()
        pre=self.snap()
        self.assertEqual(pre["workshop"]["stock"]["battery"],1)
        self.assertEqual(pre["vehicle"]["components"]["battery"],1600)
        receipt=self.submit(t)
        post=self.snap()
        expected=deepcopy(pre["vehicle"])
        expected["components"]["battery"]=9850
        self.assertEqual(post["vehicle"],expected)
        self.assertEqual(post["workshop"],pre["workshop"] | {"stock":{"battery":0,"oil":3},"revision":31})
        self.assertEqual(post["vehicle_generation"],2)
        self.assertEqual(post["workshop_generation"],2)
        self.assertEqual(post["fixture_commits"],1)
        self.assertEqual(receipt["part_stock_after"],{"battery":0})

    def test_same_token_returns_exact_receipt_across_retry_minutes(self):
        o=self.order()
        x=self.submit(o)
        after=self.snap()
        self.assertEqual(cas.as_json(x),cas.as_json(self.submit(o,time=o["ready_minute"]+60)))
        self.assertEqual(after,self.snap())

    def test_same_token_simultaneously_is_exactly_once(self):
        o=self.order()
        x,y=race(lambda:self.submit(o),lambda:self.submit(o))
        self.assertIsInstance(x,dict)
        self.assertEqual(x,y)
        self.assertEqual(self.snap()["fixture_commits"],1)
        self.assertEqual(self.snap()["workshop"]["revision"],31)

    def test_same_custody_different_tokens_simultaneously(self):
        o=self.order()
        outcomes=race(lambda:self.submit(o,"a"),lambda:self.submit(o,"b"))
        self.assertEqual(sum(isinstance(x,dict) for x in outcomes),1)
        self.assertIn("ORDER_ALREADY_COMMITTED",outcomes)
        self.assertEqual(self.snap()["fixture_commits"],1)

    def test_two_cars_simultaneously_one_scarce_part(self):
        a,b=self.order(self.a),self.order(self.b)
        outcomes=race(lambda:self.submit(a,"a"),lambda:self.submit(b,"b"))
        self.assertEqual(sum(isinstance(x,dict) for x in outcomes),1)
        self.assertIn("STALE_WORKSHOP_GENERATION",outcomes)
        pa,pb=self.snap(self.a),self.snap(self.b)
        self.assertEqual(sorted([pa["vehicle"]["components"]["battery"],
                                 pb["vehicle"]["components"]["battery"]]),[1600,9850])
        self.assertEqual(pa["workshop"]["stock"]["battery"],0)
        self.assertEqual(pa["fixture_commits"],1)
        loser=self.a if pa["vehicle"]["components"]["battery"]==1600 else self.b
        self.reject("PARTS_UNAVAILABLE",self.order,loser)

    def test_two_shops_cannot_double_service_one_vehicle(self):
        second=self.shops[0] | {"workshop_id":"LR122-Fixture-Second"}
        with cas.FixtureStore(self.git,self.cars,self.shops+[second]) as db:
            one=db.admit_fixture_order(self.a,self.shop,["replace_battery"],1000,1000)
            two=db.admit_fixture_order(self.a,second["workshop_id"],["replace_battery"],1000,1000)
            def submit(w,t):
                return db.submit(t,w["order_id"],w["evidence_sha256"],w["ready_minute"])
            outcomes=race(lambda:submit(one,"first"),lambda:submit(two,"second"))
            self.assertEqual(sum(isinstance(y,dict) for y in outcomes),1)
            self.assertIn("STALE_VEHICLE_GENERATION",outcomes)
            self.assertEqual(sum(db.snapshot(self.a,s)["workshop"]["stock"]["battery"]
                                 for s in (self.shop,second["workshop_id"])),1)

    def test_opening_and_closed_gate_stale(self):
        o=self.order()
        self.store.apply_fixture_gate(self.shop,1,opened=False,staffed=True,reason="fixture_closed")
        changed=self.snap()
        self.reject("CLOSED",self.submit,o)
        self.assertEqual(self.snap(),changed)
        self.reject("CLOSED",self.order)

    def test_staff_stale(self):
        o=self.order()
        self.store.apply_fixture_gate(self.shop,1,opened=True,staffed=False)
        changed=self.snap()
        self.reject("UNSTAFFED",self.submit,o)
        self.assertEqual(self.snap(),changed)

    def test_closed_then_reopened_invalidates_aba(self):
        o=self.order()
        self.store.apply_fixture_gate(self.shop,1,opened=False,staffed=False,reason="fixture_closed")
        self.store.apply_fixture_gate(self.shop,2,opened=True,staffed=True)
        self.reject("STALE_WORKSHOP_GENERATION",self.submit,o)
        fresh=self.order()
        self.assertNotEqual(fresh["evidence_sha256"],o["evidence_sha256"])
        self.submit(fresh)

    def test_vehicle_change_then_restore_preserves_aba_defense(self):
        o=self.order()
        original=self.snap()["vehicle"]
        self.store.apply_fixture_vehicle(self.a,1,original | {"fuel_ml":33000})
        self.store.apply_fixture_vehicle(self.a,2,original)
        self.reject("STALE_VEHICLE_GENERATION",self.submit,o)

    def test_forged_evidence_does_not_spend_stock(self):
        o=self.order()
        start=self.snap()
        o["evidence_sha256"]="0"*64
        self.reject("CUSTODY_EVIDENCE_MISMATCH",self.submit,o)
        self.assertEqual(start,self.snap())

    def test_unknown_order_is_not_a_service_authority(self):
        self.reject("UNKNOWN_CUSTODY",self.store.submit,"t","1"*64,"2"*64,1000)

    def test_token_replayed_for_different_custody_rejected(self):
        a,b=self.order(self.a),self.order(self.b)
        self.submit(a,"same-token")
        self.reject("TOKEN_INTENT_MISMATCH",self.submit,b,"same-token")

    def test_no_stock_or_token_before_ready(self):
        o=self.order()
        start=self.snap()
        self.reject("WORK_NOT_READY",self.submit,o,time=o["ready_minute"]-1)
        self.assertEqual(self.snap(),start)
        self.submit(o)

    def test_each_injected_fault_rolls_back_all_mutations(self):
        t=self.order()
        initial=self.snap()
        for fault in sorted(cas.FAULTS):
            with self.subTest(fault=fault):
                with self.assertRaisesRegex(cas.InjectedFailure,fault):
                    self.submit(t,_fault_at=fault)
                self.assertEqual(self.snap(),initial)
        self.submit(t)
        self.assertEqual(self.snap()["fixture_commits"],1)

    def test_fault_after_ledger_insert_does_not_poison_token(self):
        o=self.order()
        with self.assertRaises(cas.InjectedFailure):
            self.submit(o,"retry",_fault_at="after_receipt")
        receipt=self.submit(o,"retry")
        self.assertEqual(receipt,self.submit(o,"retry"))

    def test_mutating_returned_receipt_does_not_mutate_db(self):
        order=self.order()
        result=self.submit(order)
        expected=deepcopy(result)
        result["source_receipt"]["parts_used"]["battery"]=99
        self.assertEqual(expected,self.submit(order))

    def test_repeat_admission_is_same_custody(self):
        o=self.order()
        self.assertEqual(o,self.order())
        self.assertEqual(self.snap()["fixture_custodies"],1)

    def test_older_gate_write_does_not_overwrite_newer_revision(self):
        self.store.apply_fixture_gate(self.shop,1,opened=True,staffed=False)
        self.reject("STALE_WORKSHOP_GENERATION",self.store.apply_fixture_gate,
                    self.shop,1,opened=True,staffed=True)
        self.assertFalse(self.snap()["workshop"]["staffed"])

    def test_plain_id_is_not_accepted_as_a_synthetic_store(self):
        real_like=self.cars[0] | {"vehicle_id":"orom:player"}
        self.reject("NOT_SYNTHETIC_VEHICLE_ID",cas.FixtureStore,self.git,[real_like],self.shops)

    def test_invalid_token_and_time_fail_before_spending(self):
        o=self.order()
        self.reject("INVALID_SUBMISSION",self.submit,o,"../bad")
        self.reject("INVALID_TIME",self.submit,o,time=True)
        self.assertEqual(self.snap()["fixture_commits"],0)

    def test_close_disables_all_operations(self):
        self.store.close()
        self.reject("FIXTURE_CLOSED",self.snap)

    def test_public_cli_matches_deterministic_record(self):
        cmd=(sys.executable,str(PROTOTYPE/"workshop_cas.py"),"--git-dir",str(self.git))
        p=subprocess.run(cmd,capture_output=True,check=True)
        q=subprocess.run(cmd,capture_output=True,check=True)
        self.assertEqual(p.stdout,q.stdout)
        self.assertEqual(p.stdout,DEMO.read_bytes())
        self.assertEqual(json.loads(p.stdout)["latest"]["fixture_commits"],1)


if __name__=="__main__":
    unittest.main()
