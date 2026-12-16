"""Exercise LR-047 with disposable Git histories, never real branches."""
import copy
import hashlib
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

GATE_PATH = Path(__file__).resolve().parents[1] / "tools" / "orom_integration_preflight.py"
SPEC = importlib.util.spec_from_file_location("orom_gate", GATE_PATH)
gate = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(gate)


class PreflightTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.repo = self.root / "git"
        self.repo.mkdir()
        self.commit_serial = 0
        self.git("init", "-q")
        self.git("config", "user.name", "Synthetic Reviewer")
        self.git("config", "user.email", "reviewer@example.invalid")
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "core.filemode", "true")
        self.base = self.commit({
            "game/world.gd": "base terrain\n", "game/save.gd": "base save\n",
            "assets/rural/manifest.json": "{}\n",
            "tools/rural_assets.py": "# synthetic generator fixture\n",
            ".gitignore": "build/\n",
        })
        self.a = self.commit({"game/world.gd": "smoother banks\n"}, self.base)
        self.b = self.commit({"game/save.gd": "save reconciliation\n"}, self.base)
        self.c = self.commit({
            "game/save.gd": "save reconciliation\n", "game/world.gd": "smoother banks\n",
        }, self.base)
        self.plan = {
            "schema": 1, "base": self.base, "candidate": self.c,
            "workers": {"terrain": self.worker(self.a, "game/world.gd"),
                        "save": self.worker(self.b, "game/save.gd")},
            "coordination": {}, "generated": {}, "fixtures": {},
        }
        self.evidence = self.root / "evidence"
        self.evidence.mkdir()

    def git(self, *args, repo=None):
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        return subprocess.run(
            ["git", "-C", str(repo or self.repo), *args], check=True,
            capture_output=True, text=True, stdin=subprocess.DEVNULL, env=env,
        ).stdout.strip()

    def worker(self, head, *paths, start=None, deps=()):
        return {"base": start or self.base, "head": head, "paths": list(paths),
                "dependencies": list(deps)}

    def commit(self, changes, start=None):
        if start:
            self.git("checkout", "-q", "--detach", start)
        for path, value in changes.items():
            file = self.repo / path
            if value is None:
                file.unlink()
            else:
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_text(value, encoding="utf-8")
        self.git("add", "--all")
        self.commit_serial += 1
        self.git("commit", "-qm", f"synthetic test {self.commit_serial}")
        return self.git("rev-parse", "HEAD")

    def use_candidate(self, changes, start=None):
        self.plan["candidate"] = self.commit(changes, start or self.c)

    def assertRefused(self, regex, *, receipts=False, **kwargs):
        with self.assertRaisesRegex(gate.Refusal, regex):
            if receipts:
                gate.verify_evidence(self.plan, self.evidence)
            else:
                gate.verify_trees(self.repo, self.plan, **kwargs)

    def fake_receipts(self):
        # Synthetic policy test data, never test telemetry.
        for fixture in gate.FIXTURES:
            candidate = self.plan["candidate"]
            raw = self.evidence / (fixture + ".log")
            kind = "native-runtime"
            if fixture == "lr042-signed-reference":
                raw.write_text(json.dumps({
                    "source16": {"commit": gate.SOURCE16},
                    "candidate_source_only": {"commit": candidate},
                    "world": {"larger_envelope": True,
                              "connected_road_vertex_beyond_reference": True,
                              "playable_area_verified": False},
                }))
                kind = "signed-reference-check"
            else:
                raw.write_text("synthetic result for " + fixture + "\n")
            if fixture == "galaxy-a35-performance":
                kind = "physical-galaxy-a35"
            self.receipt(fixture, {
                "fixture": fixture, "candidate": candidate, "result_id": fixture + ":result1",
                "passed": True, "raw": raw.name, "raw_sha256": gate.file_hash(raw), "kind": kind,
            })

    def receipt(self, fixture, value):
        path = self.evidence / (fixture + ".json")
        path.write_text(json.dumps(value))
        self.plan["fixtures"][fixture] = {"path": path.name, "sha256": gate.file_hash(path)}

    def update_receipt(self, fixture, **updates):
        path = self.evidence / self.plan["fixtures"][fixture]["path"]
        values = json.loads(path.read_text())
        values.update(updates)
        self.receipt(fixture, values)

    def test_good_combined_and_clean_registered_workers(self):
        checkout = self.root / "bank"
        self.git("worktree", "add", "--detach", str(checkout), self.a)
        result = gate.verify_trees(self.repo, self.plan)
        self.assertEqual(result["changed_paths"], ["game/save.gd", "game/world.gd"])
        self.assertEqual(result["checked_worker_worktrees"], ["terrain"])

    def test_worker_mid_history_out_of_scope_even_if_reverted_at_head(self):
        sneak = self.commit({"game/save.gd": "unreviewed\n"}, self.base)
        self.plan["workers"]["terrain"]["head"] = self.commit({
            "game/save.gd": "base save\n", "game/world.gd": "smoother banks\n",
        }, sneak)
        self.git("checkout", "-q", "--detach", self.c)
        self.assertRefused("out-of-scope change game/save.gd")

    def test_worker_deletion_or_rename_even_if_widening_allowlist(self):
        renamed = self.commit({"game/world.gd": None, "game/tiny.gd": "moved\n"}, self.base)
        self.plan["workers"]["terrain"] = self.worker(renamed, "game/world.gd", "game/tiny.gd")
        self.git("checkout", "-q", "--detach", self.c)
        self.assertRefused("deletion or rename")

    def test_wrong_base_or_undeclared_worker_dependency(self):
        stacked = self.commit({"game/save.gd": "child save\n"}, self.a)
        self.plan["workers"]["save"] = self.worker(stacked, "game/save.gd", start=self.a)
        self.git("checkout", "-q", "--detach", self.c)
        self.assertRefused("wrong worker base")
        self.plan["workers"]["save"]["base"] = self.base
        self.assertRefused("out-of-scope change game/world.gd")

    def test_valid_explicit_stacked_dependency(self):
        stacked = self.commit({"game/save.gd": "save reconciliation\n"}, self.a)
        self.plan["workers"]["save"] = self.worker(stacked, "game/save.gd", start=self.a, deps=("terrain",))
        self.git("checkout", "-q", "--detach", self.c)
        self.assertEqual(gate.verify_trees(self.repo, self.plan)["workers"]["save"], stacked)

    def test_intersection_needs_explicit_review_even_for_independent_workers(self):
        stacked = self.commit({"game/world.gd": "reviewed overlay\n", "game/save.gd": "save reconciliation\n"}, self.a)
        self.plan["workers"]["save"] = self.worker(
            stacked, "game/save.gd", "game/world.gd", start=self.a, deps=("terrain",),
        )
        self.use_candidate({"game/world.gd": "reviewed overlay\n",
                            "game/save.gd": "save reconciliation\n"}, self.base)
        self.assertRefused("every overlapping owned path")
        self.plan["coordination"]["game/world.gd"] = {
            "workers": ["save", "terrain"], "from_worker": "save", "approval_id": "review-84",
        }
        self.assertEqual(gate.verify_trees(self.repo, self.plan)["changed_paths"],
                         ["game/save.gd", "game/world.gd"])
        self.plan["coordination"]["game/world.gd"]["from_worker"] = "terrain"
        self.assertRefused("combined tree differs.*game/world.gd")

    def test_combined_rejects_unreviewed_additions_removal_and_downgrade(self):
        for replacement, path in (
            ({"game/extra.gd": "unexpected addition\n"}, "game/extra.gd"),
            ({"game/save.gd": None}, "game/save.gd"),
            ({"game/world.gd": "base terrain\n"}, "game/world.gd"),
        ):
            with self.subTest(path=path):
                self.use_candidate({"game/save.gd": "save reconciliation\n", "game/world.gd": "smoother banks\n",
                                    **replacement}, self.base)
                self.assertRefused("combined tree differs.*" + path)

    def test_protected_path_and_mode_change_are_rejected(self):
        self.plan["workers"]["terrain"]["paths"].append("export_presets.cfg")
        self.assertRefused("protected path")
        self.plan["workers"]["terrain"]["paths"].pop()
        self.git("checkout", "-q", "--detach", self.a)
        (self.repo / "game/world.gd").chmod(0o755)
        self.git("add", "game/world.gd")
        self.git("commit", "-qm", "mode change")
        self.plan["workers"]["terrain"]["head"] = self.git("rev-parse", "HEAD")
        self.git("checkout", "-q", "--detach", self.c)
        self.assertRefused("mode or type change")

    def test_combined_and_worker_dirt(self):
        any_path = self.repo / "untracked"
        any_path.write_text("untrusted\n")
        self.assertRefused("combined candidate: dirty worktree")
        any_path.unlink()
        checkout = self.root / "save"
        self.git("worktree", "add", "--detach", str(checkout), self.b)
        (checkout / "game/save.gd").write_text("unreviewed\n")
        self.git("add", "game/save.gd", repo=checkout)
        self.assertRefused("save: dirty worktree")

    def test_refuses_assume_unchanged_and_wrong_candidate(self):
        self.git("update-index", "--assume-unchanged", "game/world.gd")
        self.assertRefused("assume-unchanged")
        self.git("update-index", "--no-assume-unchanged", "game/world.gd")
        self.plan["candidate"] = self.a
        self.assertRefused("worktree HEAD does not match")
        self.plan["candidate"] = "HEAD"
        self.assertRefused("malformed value")

    def test_generated_only_from_allowlisted_generator_with_pinned_inputs(self):
        path = "assets/rural/manifest.json"
        self.use_candidate({"game/save.gd": "save reconciliation\n", "game/world.gd": "smoother banks\n",
                            path: '{"synthetic": true}\n'}, self.base)
        self.assertRefused("combined tree differs.*manifest.json")
        generator = "tools/rural_assets.py"
        approved = {
            "generator": generator, "generator_blob": self.git("rev-parse", "HEAD:" + generator),
            "inputs": {"game/world.gd": self.git("rev-parse", "HEAD:game/world.gd")},
            "approval_id": "joint:12", "sha256": gate.file_hash(self.repo / path),
        }
        self.plan["generated"] = {path: approved}
        self.assertIn(path, gate.verify_trees(self.repo, self.plan)["changed_paths"])
        self.plan["generated"] = {"game/world.gd": approved}
        self.assertRefused("unapproved generated output")
        self.plan["generated"] = {path: approved}
        approved["inputs"]["game/world.gd"] = self.git("rev-parse", self.base + ":game/world.gd")
        self.assertRefused("wrong generator input")

    def test_post_checkout_mutation_is_never_a_combined_checkpoint(self):
        self.use_candidate({"game/new.gd": "unreviewed\n"})
        self.assertRefused("candidate must be one checkpoint")

    def test_fixture_schema_and_exact_commit_binding(self):
        self.assertRefused("incomplete combined fixture IDs", receipts=True)
        self.fake_receipts()
        self.assertEqual(len(gate.verify_evidence(self.plan, self.evidence)), len(gate.FIXTURES))
        self.update_receipt("vehicle-gameplay", candidate=self.b)
        self.assertRefused("not a PASS for this exact combined commit", receipts=True)

    def test_valid_source_comparison_cannot_replace_terrain_playtest(self):
        self.fake_receipts()
        self.update_receipt("world-traversal-streaming", kind="source-only")
        self.assertRefused("source-only evidence is not runtime", receipts=True)

    def test_refuses_nonexpansion_and_virtual_device(self):
        self.fake_receipts()
        name = "lr042-signed-reference"
        raw = self.evidence / (name + ".log")
        review = json.loads(raw.read_text())
        review["world"]["larger_envelope"] = False
        raw.write_text(json.dumps(review))
        self.update_receipt(name, raw_sha256=gate.file_hash(raw))
        self.assertRefused("did not demonstrate expansion", receipts=True)
        self.fake_receipts()
        self.update_receipt("galaxy-a35-performance", kind="native-runtime")
        self.assertRefused("cannot fill Galaxy A35", receipts=True)

    def test_refuses_tampered_duplicate_and_outside_evidence(self):
        self.fake_receipts()
        good = copy.deepcopy(self.plan)
        name = "vehicle-gameplay"
        (self.evidence / (name + ".log")).write_text("changed bytes")
        self.assertRefused("altered or reused", receipts=True)
        self.fake_receipts()
        self.update_receipt(name, result_id="fauna-gameplay:result1")
        self.assertRefused("reused result ID", receipts=True)
        self.plan = good
        self.fake_receipts()
        link = self.evidence / "link.log"
        elsewhere = self.root / "elsewhere.log"
        elsewhere.write_text("outside")
        link.symlink_to(elsewhere)
        self.update_receipt(name, raw=link.name, raw_sha256=gate.file_hash(elsewhere))
        self.assertRefused("escape", receipts=True)

    def test_cli_rehearsal_never_claims_promotable(self):
        plan = self.root / "plan.json"
        plan.write_text(json.dumps(self.plan))
        command = [sys.executable, "-B", str(GATE_PATH), str(plan), "--repo", str(self.repo)]
        result = subprocess.run(command + ["--tree-only"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["status"], "TREE_ONLY_NOT_PROMOTABLE")
        result = subprocess.run(command + ["--evidence-dir", str(self.evidence)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("incomplete combined fixture IDs", result.stderr)
        self.fake_receipts()
        plan.write_text(json.dumps(self.plan))
        result = subprocess.run(command + ["--evidence-dir", str(self.evidence)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["status"], "PREFLIGHT_PASS_RECEIPTS_VERIFIED")


if __name__ == "__main__":
    unittest.main()
