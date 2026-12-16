"""Exact source, selection-graph and fail-closed planner regressions."""
import argparse
import copy
from itertools import combinations
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import overlay as o

OPTS=None


class TestOverlay(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.bundle=OPTS.bundle
        cls.i=o.Inputs(cls.bundle)
        cls.default=o.make_plan(cls.i,[])
        cls.batch=("clinic-porch-v2","school-lod-v1","shop-edges-v1","civic-visual-v1",
                   "house-transport-entry-v2","materializer-v1")
        cls.full=o.make_plan(cls.i,list(cls.batch))

    def assert_plan_refused(self,fn):
        proposal=copy.deepcopy(self.full)
        fn(proposal)
        with self.assertRaises(o.Refusal):
            o.verify_proposal(self.full,o.encode(proposal))

    def source_variant(self,body):
        with tempfile.TemporaryDirectory(prefix="j2-overlay-fixture-") as p:
            root=Path(p)/"inputs"
            shutil.copytree(self.bundle,root)
            body(root)
            with self.assertRaises((o.Refusal,OSError)):
                o.Inputs(root)

    def test_default_has_no_operations(self):
        self.assertEqual(self.default["selection_state"],"BASELINE_ONLY_NO_OVERLAY")
        self.assertEqual(self.default["selected_ids"],[])
        self.assertEqual(self.default["binding_operations"],{})
        self.assertEqual(self.default["evidence_operations"],{})
        self.assertEqual(len(self.default["records"]),6)
        self.assertEqual(len(self.default["optional_records"]),1)
        self.assertEqual((self.default["verified_input_files"],self.default["verified_input_bytes"]),(109,4_387_660))

    def test_all_six_opt_ins_only_plan(self):
        d=self.full
        self.assertEqual(set(d["binding_operations"]),{"clinic-porch-v2","school-lod-v1","shop-edges-v1"})
        self.assertEqual(set(d["evidence_operations"]),{"civic-visual-v1","house-transport-entry-v2","materializer-v1"})
        self.assertEqual(d["selection_state"],"OPT_IN_SOURCE_PLAN_NOT_ACTIVATED")
        self.assertEqual([len(x["files"]) for x in d["records"].values()],[6,6,7,9,11,7])
        self.assertEqual(o.encode(d),o.encode(o.make_plan(self.i,list(reversed(self.batch)))))
        self.assertNotEqual(o.encode(d),o.encode(self.default))

    def test_all_selection_subsets(self):
        names=list(o.SELECTION)
        seen=dict(valid=0,refused=0)
        for n in range(len(names)+1):
            for chosen in combinations(names,n):
                s=set(chosen)
                archives=s.intersection({"house-transport-entry-v2","house-transport-stock-v1"})
                deny=(len(archives)>1 or ("du-mat-v3" in s and (archives or "materializer-v1" not in s)))
                if deny:
                    with self.assertRaises(o.Refusal):
                        o.make_plan(self.i,list(chosen))
                    seen["refused"]+=1
                    continue
                out=o.make_plan(self.i,list(chosen))
                self.assertEqual(set(out["selected_ids"]),s)
                self.assertFalse(out["activation_permitted"])
                self.assertEqual(set(out["hold_states"]),set(self.default["hold_states"]))
                seen["valid"]+=1
        self.assertEqual(seen,{"valid":112,"refused":144})

    def test_duplicate_or_unknown(self):
        for t in (["clinic-porch-v2"]*2,["FOO"],["../clinic"],["--activate"],["du-mat-v3","unknown"]):
            with self.assertRaises(o.Refusal):
                o.make_plan(self.i,t)

    def test_shop_atom_both_roles(self):
        op=self.full["binding_operations"]["shop-edges-v1"]
        roles=op["roles"]
        self.assertEqual(set(roles),{"general.support_additions","grocery.support_additions"})
        for k,v in roles.items():
            self.assertEqual(v["json_pointer"],"/shops/"+k.split(".")[0]+"/paired_proposal/support_additions")
        self.assertEqual(len(op["requires"]),10)
        self.assert_plan_refused(lambda p:p["binding_operations"]["shop-edges-v1"]["roles"].pop("grocery.support_additions"))
        self.assert_plan_refused(lambda p:p["binding_operations"]["shop-edges-v1"]["roles"].update(
            {"grocery.support_additions":p["binding_operations"]["shop-edges-v1"]["roles"]["general.support_additions"]}))

    def test_clinic_exact_replacement_and_school_exact_policy(self):
        b=self.full["binding_operations"]
        clinic=b["clinic-porch-v2"];school=b["school-lod-v1"]
        self.assertEqual(set(clinic["roles"]),{"clinic.fixed_proxy_contract"})
        self.assertEqual(clinic["roles"]["clinic.fixed_proxy_contract"]["json_pointer"],"")
        self.assertEqual(clinic["mode"],"REPLACE_ONE_FIXED_SET_SOURCE_PROPOSAL")
        self.assertEqual(set(school["roles"]),{"school.lod_policy"})
        self.assertEqual(school["roles"]["school.lod_policy"]["json_pointer"],"/policy")
        self.assert_plan_refused(lambda p:p["binding_operations"]["school-lod-v1"]["requires"].pop("school.proxy_contract"))

    def test_civic_and_materializer_never_binding(self):
        ops=self.full["evidence_operations"]
        self.assertEqual(ops["materializer-v1"]["mode"],"RUNBOOK_AND_REPLAY_ONLY")
        self.assertEqual(ops["civic-visual-v1"]["mode"],"FIXED_CAMERA_HISTORICAL_EVIDENCE_ONLY")
        self.assertEqual(len(ops["civic-visual-v1"]["requires"]),6)
        self.assert_plan_refused(lambda p:p["binding_operations"].update(
            {"civic-visual-v1":p["evidence_operations"].pop("civic-visual-v1")}))
        self.assert_plan_refused(lambda p:p["evidence_operations"]["materializer-v1"].update(executes_overlay=True))

    def test_distinct_transport_outputs(self):
        stock=o.make_plan(self.i,["house-transport-stock-v1"])["evidence_operations"]["house-transport-stock-v1"]
        entry=self.full["evidence_operations"]["house-transport-entry-v2"]
        self.assertEqual(stock["mode"],"STOCK_ARCHIVAL_COMPARISON_ONLY")
        self.assertEqual(entry["mode"],"ENTRY_V2_OFFLINE_TRANSPORT_ONLY")
        self.assertEqual(len(stock["requires"]),6)
        self.assertEqual(len(entry["requires"]),9)
        self.assertTrue(stock["roles"]["transport.archive"]["repo_path"].endswith("stock-index-v1.zip"))
        self.assertTrue(entry["roles"]["transport.archive"]["repo_path"].endswith("entry-index-v2.zip"))
        self.assert_plan_refused(lambda p:p["evidence_operations"]["house-transport-entry-v2"]["roles"].update(
            {"transport.archive":stock["roles"]["transport.archive"]}))

    def test_exact_local_mat_option(self):
        d=o.make_plan(self.i,["materializer-v1","du-mat-v3"])
        b=d["binding_operations"]["du-mat-v3"]
        self.assertEqual(d["anchor_receipts"]["baseline_profile_for_separate_rehearsal"],"du-mat")
        self.assertEqual(set(b["roles"]),{"du_hujra.near","du_hujra.matched_selector","du_hujra.overhead_contract"})
        self.assertEqual(b["roles"]["du_hujra.overhead_contract"]["json_pointer"],"/overhead")
        self.assertEqual(len(b["requires"]),7)
        self.assertFalse(b["native_authority"])
        for a in ("house-transport-stock-v1","house-transport-entry-v2"):
            with self.assertRaises(o.Refusal):
                o.make_plan(self.i,["materializer-v1","du-mat-v3",a])

    def test_no_native_promotion_or_release(self):
        for key in ("activation_permitted","apk_authorized","placement_authorized","release_authorized",
                    "native_acceptance","device_acceptance"):
            self.assert_plan_refused(lambda p:p.update({key:True}))
        for key in self.full["hold_states"]:
            self.assert_plan_refused(lambda p:p["hold_states"].pop(key))
        for key in self.full["binding_operations"]:
            self.assert_plan_refused(lambda p:p["binding_operations"][key].update(native_authority=True))

    def test_no_forged_source_cut(self):
        self.assert_plan_refused(lambda p:p.update(owner_cut=o.LEDGER))
        self.assert_plan_refused(lambda p:p.update(ledger_cut=o.OWNER))
        self.assert_plan_refused(lambda p:p["records"]["shop_edges"].update(commit="0"*40))
        self.assert_plan_refused(lambda p:p["records"]["school_lod"].update(parent="1"*40))
        self.assert_plan_refused(lambda p:p["records"].pop("civic_visual"))

    def test_no_native_motion_pair(self):
        self.assertEqual(self.full["historical_motion"]["mode"],"EVIDENCE_ONLY_NOT_A_COMMON_NATIVE_SHA")
        self.assert_plan_refused(lambda p:p["historical_motion"].update(mode="USE_AS_NATIVE"))
        self.assert_plan_refused(lambda p:p["historical_motion"]["profiles"].update(
            school=p["historical_motion"]["profiles"]["general_grocery"]))

    def test_extra_or_missing_fixture(self):
        self.source_variant(lambda root:(root/"unexpected").mkdir())
        self.source_variant(lambda root:(root/"ledger/receipt.md").unlink())
        self.source_variant(lambda root:(root/"anchors/materializer-default.json").unlink())

    def test_changed_declared_bytes_stale_source(self):
        f=self.full["binding_operations"]["school-lod-v1"]["roles"]["school.lod_policy"]["repo_path"]
        def alter(root):
            p=root/"sources"/f
            raw=p.read_bytes()
            p.write_bytes(raw[:-1]+bytes([raw[-1]^1]))
        self.source_variant(alter)

    def test_source_fixture_hides_no_live_project(self):
        self.source_variant(lambda root:(root/"project.godot").write_text("[application]"))
        self.source_variant(lambda root:(root/"sources/.git").mkdir())

    def test_bad_source_link_and_executable(self):
        p=Path("anchors/catalog-v2.json")
        def linked(root):
            f=root/p
            f.unlink();f.symlink_to(self.bundle/p)
        self.source_variant(linked)
        self.source_variant(lambda root:(root/p).chmod(0o711))

    def test_changed_lock_refused(self):
        with patch.object(o,"LOCK_SHA","0"*64),self.assertRaises(o.Refusal):
            o.Inputs(self.bundle)

    def test_json_duplicate_and_nan(self):
        for b in (b'{"native": true,"native": false}', b'{"sha":NaN}'):
            with self.assertRaises(o.Refusal):
                o.decode(b)

    def test_cli_status_and_receipts(self):
        with tempfile.TemporaryDirectory(prefix="j2-overlay-cli-") as p:
            root=Path(p)
            plan=root/"proposal.json"
            plan.write_bytes(o.encode(self.full))
            cmd=[sys.executable,"-IB",str(o.HERE/"overlay.py"),"--bundle",str(self.bundle),"--compare",str(plan)]
            for id_ in self.batch:cmd.extend(["--select",id_])
            for extra,expected in (([],0),(["--integration"],2),
                                   (["--select","house-transport-stock-v1"],1)):
                v=subprocess.run(cmd+extra,capture_output=True)
                self.assertEqual((v.returncode,v.stdout),(expected, o.encode(self.full) if expected!=1 else b""))
            plan.write_bytes(o.encode(self.default))
            self.assertEqual(subprocess.run(cmd,capture_output=True).returncode,1)

    def test_bundle_unchanged_across_planning_and_refusal(self):
        before={p.relative_to(self.bundle): (p.stat().st_ino,p.stat().st_mtime_ns,o.sha(p.read_bytes()))
                for p in self.bundle.rglob("*") if p.is_file()}
        o.make_plan(self.i,list(self.batch))
        with self.assertRaises(o.Refusal):
            o.make_plan(self.i,["du-mat-v3"])
        later={p.relative_to(self.bundle): (p.stat().st_ino,p.stat().st_mtime_ns,o.sha(p.read_bytes()))
                for p in self.bundle.rglob("*") if p.is_file()}
        self.assertEqual(before,later)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--bundle",type=Path,required=True)
    OPTS=p.parse_args()
    unittest.main(argv=[sys.argv[0]],verbosity=2)
