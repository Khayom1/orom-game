"""Isolated filesystem fixtures for the promotion fence; no real art scores."""
import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest

from promotion_gate import ASSETS, CRITERIA, Hold, gate, strict_json


def record(data):
    return {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}


class PromotionGateTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)
        self.repo = self.base / "project"
        self.proof = self.base / "proof"
        self.repo.mkdir()
        self.proof.mkdir()
        self.git("init", "-q")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "user.name", "Fixture")
        for asset in ("school","grocery"):
            for p in ASSETS[asset]:
                self.write(p, b"A"*128)
        self.write("assets/bazaar/bazaar_near.glb", b"already-approved-bazaar")
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")
        self.hash = self.git("rev-parse", "HEAD").strip()
        self.receipt = {"base": self.hash, "assets": {}}

    def git(self,*args):
        return subprocess.run(["git","-C",str(self.repo),*args], capture_output=True, check=True, text=True).stdout

    def write(self,p,data):
        target=self.repo/p
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)

    def setup_candidate(self, asset="school", replace=False):
        row={"scores": dict(zip(CRITERIA,[16,16,16,17,16],strict=True)), "score":81,
             "reviewed_by":"exact fixture witness", "surface":"stock_game", "renderer":"godot_mobile",
             "models": {}}
        for p in ASSETS[asset]:
            if replace:
                (self.repo/p).unlink()
                p=p.removesuffix(".glb")+".scn"
            data=b"B"*80
            self.write(p,data)
            row["models"][p]=record(data)
        for label in ("native_report","screen_a","screen_b"):
            payload=("synthetic unit-test receipt: "+label).encode()
            (self.proof/(label+".test")).write_bytes(payload)
            row[label]={"path":label+".test",**record(payload)}
        self.git("add","-A")
        self.receipt["assets"][asset]=row
        return row

    def verify(self):
        return gate(self.repo,self.receipt,self.proof.resolve())

    def test_good_pair(self):
        self.setup_candidate()
        self.assertEqual(self.verify()["school"],{"score":81,"model_bytes_before":256,"model_bytes_after":160})

    def test_approved_bazaar_cannot_change(self):
        self.setup_candidate()
        self.write("assets/bazaar/bazaar_near.glb",b"not-approved")
        self.git("add","-A")
        with self.assertRaisesRegex(Hold,"Protected"):
            self.verify()

    def test_exact_eighty_is_a_hold(self):
        row=self.setup_candidate()
        row["scores"]["identity"]=16
        row["score"]=80
        with self.assertRaisesRegex(Hold,"strictly greater"):
            self.verify()

    def test_staging_swapped_asset(self):
        self.setup_candidate()
        self.write(ASSETS["school"][0],b"not the reviewed candidate")
        self.git("add","-A")
        with self.assertRaisesRegex(Hold,"reviewed bytes"):
            self.verify()

    def test_packed_stores_need_removed_originals(self):
        self.setup_candidate("grocery",True)
        self.assertEqual(self.verify()["grocery"]["model_bytes_after"],160)
        self.write(ASSETS["grocery"][0],b"A"*128)
        self.git("add","-A")
        with self.assertRaises(Hold):
            self.verify()

    def test_proof_path_and_identity(self):
        row=self.setup_candidate()
        row["screen_b"]=row["screen_a"]
        with self.assertRaisesRegex(Hold,"two unique"):
            self.verify()
        row["screen_a"]["path"]="../not-proof"
        with self.assertRaisesRegex(Hold,"Nonportable|Invalid"):
            self.verify()

    def test_other_art_cannot_slip_in(self):
        self.setup_candidate()
        self.write(ASSETS["grocery"][0],b"not reviewed")
        self.git("add","-A")
        with self.assertRaisesRegex(Hold,"lack an accepted receipt"):
            self.verify()

    def test_procedural_town_requires_two_matched_improvements(self):
        row=self.setup_candidate()
        self.receipt["assets"].clear()
        self.git("reset","--hard","HEAD")
        row["models"]={}
        for path in ("game/rural_world.gd","game/chashmasor_town.gd"):
            data=b"unrelated synthetic fixture"
            self.write(path,data)
            row["models"][path]=record(data)
        self.git("add","-A")
        row["viewport"]={"district":{"before":100,"after":80},"quarter":{"before":110,"after":88}}
        self.receipt["assets"]["town"]=row
        self.assertEqual(self.verify()["town"]["score"],81)
        row["viewport"]["quarter"]["after"]=110
        with self.assertRaisesRegex(Hold,"visible triangle improvement"):
            self.verify()

    def test_no_duplicated_score_field(self):
        with self.assertRaisesRegex(Hold,"Duplicate"):
            strict_json('{"score":80,"score":81}')


if __name__=="__main__":
    unittest.main()
