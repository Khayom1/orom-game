from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import handoff_gate as g

ROOT = Path(__file__).resolve().parent


class RealStock(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repository = g.Git(ROOT/"refs.git")
        cls.snapshot = g.load(ROOT/"snapshot.json")

    def new(self):
        return deepcopy(self.snapshot)

    def test_real_hold(self):
        r = g.audit(self.repository, self.new())
        self.assertEqual(r["decision"], g.CLOSED)
        self.assertIs(r["writes_authorized"], False)
        self.assertEqual(set(r["reasons"]), {
            "BROADER_WRITE_BOUNDARY_NOT_RELEASED", "NO_RECIPROCAL_LEDGER_EXCHANGE",
            "LEGACY_FREEZE_SOURCE_BYTES_NOT_VERIFIED"})
        self.assertEqual(len(r["stock"]), 15)
        self.assertEqual(len(r["references"]), 6)
        self.assertEqual(r["freezes"]["aa71df34"]["state"],"SHA256_MANIFEST_BYTES_VERIFIED")
        for prefix in ("4eb251b0", "f055962d"):
            self.assertEqual(r["freezes"][prefix]["state"],"SHA256_REFERENCE_VERIFIED_BYTES_NOT_AVAILABLE")

    def test_stock_product_world_prefix_typo_rejected(self):
        note = self.new()
        note["stock"]["blobs"]["game/product_world.gd"]="49a3e0a8"+"0"*32
        with self.assertRaisesRegex(g.Invalid,"SOURCE_PATH_PIN_MISMATCH"):
            g.audit(self.repository,note)

    def test_tree_substituted(self):
        note=self.new(); note["stock"]["tree"] = note["related"][0]["tree"]
        with self.assertRaisesRegex(g.Invalid,"STOCK_COMMIT_OR_TREE_MISMATCH"):
            g.audit(self.repository,note)

    def test_missing_shared_pin(self):
        note=self.new(); del note["stock"]["blobs"]["game/world_save.gd"]
        with self.assertRaisesRegex(g.Invalid,"PINSET"):
            g.audit(self.repository,note)

    def test_historical_head_replacement(self):
        note=self.new(); note["related"][0]["commit"]=g.BASE
        with self.assertRaisesRegex(g.Invalid,"HISTORICAL_TREE_MISMATCH"):
            g.audit(self.repository,note)

    def test_branch_role_not_accepted_as_scope(self):
        r=g.audit(self.repository,self.new())
        checkpoint=next(i for i in r["references"] if i["branch"].endswith("/orom-lr048-fleet-checkpoint"))
        self.assertIn("game/world_save.gd",checkpoint["changed_shared"])
        self.assertEqual(r["decision"],g.CLOSED)

    def test_abbrev_is_not_full_oid(self):
        note=self.new(); note["freezes"]["4eb251b0"]["source_object"]={"oid":"4eb251b0","head":g.BASE,"kind":"commit","path":None}
        with self.assertRaisesRegex(g.Invalid,"FULL_FREEZE_OID_REQUIRED"):
            g.audit(self.repository,note)

    def test_fixed_prefix_cannot_take_unrelated_commit(self):
        note=self.new(); note["freezes"]["aa71df34"]["source_object"]={"oid":g.BASE,"head":g.BASE,"kind":"commit","path":None}
        with self.assertRaisesRegex(g.Invalid,"FREEZE_PREFIX_MISMATCH"):
            g.audit(self.repository,note)

    def test_origin_missing_marker(self):
        note=self.new(); note["writer"]["source"]="all workers quiescent"
        with self.assertRaisesRegex(g.Invalid,"WRITER_LEDGER_MARKER_MISSING"):
            g.audit(self.repository,note)

    def test_origin_pinned_blob_wrong(self):
        note=self.new(); note["writer"]["ledger_blob"]=g.TREE
        with self.assertRaisesRegex(g.Invalid,"WRITER_LEDGER_BLOB_MISMATCH"):
            g.audit(self.repository,note)

    def test_sealed_candidate_is_not_path_release(self):
        r=g.audit(self.repository,self.new())
        self.assertIs(r["sealed_candidate"]["artifact_bytes_verified"],True)
        self.assertIs(r["sealed_candidate"]["repo_or_public_allowlist_verified"],True)
        self.assertIs(r["writes_authorized"],False)
        self.assertEqual(r["sealed_candidate"]["writer_scope"],"candidate author seal only")

    def test_sealed_candidate_wrong_fingerprint(self):
        note=self.new(); note["sealed_candidate"]["fingerprint"]=g.BASE
        with self.assertRaisesRegex(g.Invalid,"EXPECTED_SHA256_CANDIDATE_FINGERPRINT"):
            g.audit(self.repository,note)

    def test_sealed_candidate_supplied_unrelated_blob(self):
        note=self.new(); note["sealed_candidate"]["artifact"]={
            "head":g.BASE,"path":"game/vehicle.gd","blob":note["stock"]["blobs"]["game/vehicle.gd"]}
        with self.assertRaisesRegex(g.Invalid,"CANDIDATE_BYTE_DIGEST_MISMATCH"):
            g.audit(self.repository,note)

    def test_sealed_candidate_report_needs_exact_ledger_marker(self):
        note=self.new(); note["sealed_candidate"]["reported_marker"]+=" and allowed stock writes"
        with self.assertRaisesRegex(g.Invalid,"CANDIDATE_LEDGER_MARKER_MISSING"):
            g.audit(self.repository,note)

    def test_detached_offer_bytes_and_scope(self):
        r=g.audit(self.repository,self.new())
        o=r["detached_offer"]
        self.assertEqual(o["state"],"VERIFIED_DETACHED_DERIVATIVE_OFFER_NO_STOCK_GRANT")
        self.assertEqual(o["file_count"],22)
        self.assertEqual(o["lanes"]["fleet-v3.2"]["payload_count"],9)
        self.assertEqual(o["lanes"]["traction-source"]["payload_count"],8)
        self.assertIn("NO_RECIPROCAL_LEDGER_EXCHANGE",r["reasons"])
        self.assertFalse(r["writes_authorized"])

    def test_detached_offer_wrong_tree(self):
        note=self.new(); note["detached_offer"]["tree"]=g.TREE
        with self.assertRaisesRegex(g.Invalid,"DETACHED_OFFER_COMMIT_OR_TREE_MISMATCH"):
            g.audit(self.repository,note)

    def test_detached_offer_wrong_allowlist(self):
        note=self.new(); note["detached_offer"]["allowlist_blob"]=g.BASE
        with self.assertRaisesRegex(g.Invalid,"DETACHED_ALLOWLIST_BLOB_MISMATCH"):
            g.audit(self.repository,note)

    def test_detached_offer_ledger_binding(self):
        note=self.new(); note["detached_offer"]["reported_marker"]="this grants stock edit"
        with self.assertRaisesRegex(g.Invalid,"OFFER_MARKER_NOT_PINNED"):
            g.audit(self.repository,note)

    def test_detached_offer_missing_candidate_artifact_still_held(self):
        note=self.new();note["sealed_candidate"]["artifact"]=None
        r=g.audit(self.repository,note)
        self.assertIn("SEALED_CANDIDATE_ARTIFACT_BYTES_UNAVAILABLE",r["reasons"])
        self.assertEqual(r["decision"],g.CLOSED)

    def test_snapshot_read_only_cli(self):
        p=subprocess.run([sys.executable,*(["-O"] if sys.flags.optimize else []),str(ROOT/"handoff_gate.py"),"--git-dir",str(ROOT/"refs.git"),"--snapshot",str(ROOT/"snapshot.json")],capture_output=True,text=True,check=False)
        self.assertEqual(p.returncode,2,p.stderr)
        self.assertFalse(json.loads(p.stdout)["writes_authorized"])


class TinyLedger(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp=tempfile.TemporaryDirectory(prefix="j3_handoff_test_")
        cls.root=Path(cls.temp.name)
        cls.repo=cls.root/"fake_ledger.git"
        subprocess.run(["git","init","-q","--bare",str(cls.repo)],check=True)
        (cls.repo/"objects/info/alternates").write_text(str(ROOT/"refs.git"/"objects")+"\n")
        cls.stock=g.load(ROOT/"snapshot.json")["stock"]["blobs"]

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def git(self,*args,input=None):
        env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
        env.update(GIT_AUTHOR_NAME="Synthetic test fixture",GIT_AUTHOR_EMAIL="fixture@example.invalid",
                   GIT_COMMITTER_NAME="Synthetic test fixture",GIT_COMMITTER_EMAIL="fixture@example.invalid",
                   GIT_AUTHOR_DATE="1970-01-02T00:00:00Z",GIT_COMMITTER_DATE="1970-01-02T00:00:00Z")
        return subprocess.run(["git","--git-dir",str(self.repo),*args],input=input,text=True,
                              check=True,capture_output=True,env=env).stdout.strip()

    @staticmethod
    def marker(note):
        return "LR119-HANDOFF " + json.dumps(note,ensure_ascii=True,sort_keys=True,separators=(",",":"))

    def commit(self,*notes,parent=None,duplicate=False,drop=False):
        marker=[self.marker(x) for x in notes]
        if duplicate: marker+=marker
        if drop: marker=[]
        blob=self.git("hash-object","-w","--stdin",input="SYNTHETIC NOT AUTHORITY\n"+"\n".join(marker)+"\n")
        tree=self.git("mktree",input=f"100644 blob {blob}\tLIVE_REQUESTS.md\n")
        args=["commit-tree",tree,"-m","Synthetic fixture only"]
        if parent: args+=["-p",parent]
        return self.git(*args),blob

    def fixture(self,fn=None,parent=True,identity=True,tied=True):
        shared={"token":"test-only","baseline":g.BASE,"source_head":g.BASE,"source_tree":g.TREE,
                "paths":{"game/vehicle.gd":self.stock["game/vehicle.gd"]},
                "tests":["portable:25; native:not run"],"defects":["global same-RID transform unverified"]}
        a=shared|{"role":"J2","writer":"J2","state":"QUIESCED","action":"RELEASE",
                  "workspace_status":"CLEAN_AT_EXACT_PATHS"}
        b=deepcopy(shared)|{"role":"J3","writer":"J3","state":"ACCEPTS_NO_OVERLAP","action":"ACCEPT",
                        "workspace_status":"GIT_ARTIFACT_WITHOUT_WORKTREE"}
        if fn: fn(a,b)
        h2,l2=self.commit(a)
        h3,l3=self.commit(b,parent=h2 if parent else None)
        latest,_=self.commit(a,b,parent=h3)
        p={"token":"test-only","latest_inbox":latest,"post_release_reviewed_identity":identity,
           "from_j2":{"ledger_commit":h2,"ledger_blob":l2,"payload":a},
           "from_j3":{"ledger_commit":h3,"ledger_blob":l3,"payload":b}}
        w={"coordinator":"J2","status":"QUIESCED_AT_RELEASE","ledger_commit":h2 if tied else h3,
           "ledger_blob":l2 if tied else l3,"source":self.marker(a),"lanes":["test-only"]}
        return p,w

    def run_gate(self,p,w):
        return g.verify_rendezvous(g.Git(self.repo),p,self.stock,w)

    def test_structural_reviewability_only(self):
        self.assertEqual(self.run_gate(*self.fixture()), [])

    def test_release_no_active_writer(self):
        p,w=self.fixture(); w["status"]="ACTIVE"
        self.assertIn("CURRENT_WRITER_NOT_QUIESCED", self.run_gate(p,w))

    def test_unverified_author(self):
        self.assertIn("RECIPROCAL_AUTHOR_IDENTITIES_NOT_INDEPENDENTLY_VERIFIED",
                      self.run_gate(*self.fixture(identity=False)))

    def test_only_partial_graph(self):
        self.assertIn("ORDERED_RECIPROCAL_COMMITS_NOT_PROVEN",
                      self.run_gate(*self.fixture(parent=False)))

    def test_stale_inbox_not_related(self):
        p,w=self.fixture(); p["latest_inbox"]=self.commit()[0]
        self.assertIn("RECIPROCAL_CHECKPOINT_NOT_ON_CHECKED_INBOX_HEAD",self.run_gate(p,w))

    def test_dirty_source(self):
        p,w=self.fixture(lambda a,b:a.update(workspace_status="DIRTY"))
        self.assertIn("J2_DIRTY_OR_UNVERIFIED_SCOPED_WORKSPACE",self.run_gate(p,w))

    def test_writer_attestation_must_be_released_commit(self):
        self.assertIn("QUIESCENCE_ATTESTATION_NOT_TIED_TO_RELEASE",self.run_gate(*self.fixture(tied=False)))

    def test_product_world_foreign_scope(self):
        def change(a,b):
            for note in (a,b):note["paths"]={"game/product_world.gd":self.stock["game/product_world.gd"]}
        with self.assertRaisesRegex(g.Invalid,"FOREIGN_OR_SHARED_PATH_REQUESTED"):
            self.run_gate(*self.fixture(change))

    def test_worldsave_foreign_scope(self):
        def change(a,b):
            for note in (a,b):note["paths"]={"game/world_save.gd":self.stock["game/world_save.gd"]}
        with self.assertRaisesRegex(g.Invalid,"FOREIGN_OR_SHARED_PATH_REQUESTED"):
            self.run_gate(*self.fixture(change))

    def test_missing_exact_marker(self):
        p,w=self.fixture()
        old=p["from_j3"]
        h,l=self.commit(old["payload"],parent=w["ledger_commit"],drop=True)
        old.update(ledger_commit=h,ledger_blob=l)
        with self.assertRaisesRegex(g.Invalid,"EXACT_LEDGER_MARKER"):
            self.run_gate(p,w)

    def test_repeated_payload_failed(self):
        p,w=self.fixture()
        old=p["from_j3"]
        h,l=self.commit(old["payload"],parent=w["ledger_commit"],duplicate=True)
        old.update(ledger_commit=h,ledger_blob=l)
        with self.assertRaisesRegex(g.Invalid,"EXACT_LEDGER_MARKER"):
            self.run_gate(p,w)

    def test_reviewers_disagree_on_scope(self):
        def change(a,b): b["paths"]={"game/rural_pickup.gd":self.stock["game/rural_pickup.gd"]}
        with self.assertRaisesRegex(g.Invalid,"RECIPROCAL_SCOPE_MISMATCH:paths"):
            self.run_gate(*self.fixture(change))

    def test_reviewers_disagree_on_tests(self):
        def change(a,b): b["tests"]=["native:pass assertion not supported"]
        with self.assertRaisesRegex(g.Invalid,"RECIPROCAL_SCOPE_MISMATCH:tests"):
            self.run_gate(*self.fixture(change))

    def test_wrong_baseline_stops_before_any_write(self):
        def change(a,b):b["baseline"]="1"*40
        with self.assertRaisesRegex(g.Invalid,"STOCK_REPIN_NOT_ALLOWED"):
            self.run_gate(*self.fixture(change))

    def test_replaced_tree_with_same_head(self):
        def change(a,b):b["source_tree"]="2"*40
        with self.assertRaisesRegex(g.Invalid,"SOURCE_TREE_CHANGED"):
            self.run_gate(*self.fixture(change))

    def test_pathspec_cannot_be_command_or_recursive(self):
        def change(a,b):a["paths"]={":(top)game/vehicle.gd":self.stock["game/vehicle.gd"]}
        with self.assertRaisesRegex(g.Invalid,"INVALID_SOURCE_PATH"):
            self.run_gate(*self.fixture(change))

    def test_strict_json(self):
        with tempfile.TemporaryDirectory(prefix="j3_handoff_parse_") as td:
            p=Path(td)/"input.json";p.write_text('{"writer":"J2","writer":"J3"}')
            with self.assertRaisesRegex(g.Invalid,"DUPLICATE_JSON_KEY"):
                g.load(p)
            p.write_text('{"value":NaN}')
            with self.assertRaisesRegex(g.Invalid,"NONFINITE_JSON"):
                g.load(p)


if __name__ == "__main__":
    unittest.main()
