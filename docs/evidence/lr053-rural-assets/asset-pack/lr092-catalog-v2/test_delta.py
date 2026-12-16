"""Exercise exact v2 replay and variant refusal without editing either real source tree."""
import argparse
import copy
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

import check_delta as gate

OPTIONS = None
EXPECTED_FILES = 497
EXPECTED_BYTES = 22_253_972
HELD = {}


class TestDelta(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory(prefix="j2-catalog-v2-check-")
        cls.addClassCleanup(cls.temp.cleanup)
        cls.test_dir = Path(cls.temp.name)
        cls.intake = gate.Intake(OPTIONS.base, git=OPTIONS.git, bundle=OPTIONS.bundle)
        cls.compiled = cls.intake.replay()
        cls.old = cls.intake.old
        cls.files = cls.intake.files
        cls.base = cls.test_dir / "v1"
        cls.base.mkdir()
        cls.bundle = cls.test_dir / "union"
        for path in cls.intake.lock["base_catalog"]["files"]:
            name = Path(path).name
            shutil.copyfile(OPTIONS.base / name, cls.base / name)
        for name, data in cls.files.items():
            p = cls.bundle / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(data)
        cls.cmd = [sys.executable, "-IB", str(gate.HERE / "check_delta.py"), "--base", str(cls.base),
                   "--bundle", str(cls.bundle)]

    def changed(self, fn):
        proposal = copy.deepcopy(self.compiled)
        fn(proposal)
        with self.assertRaises(ValueError):
            self.intake.core.compare(self.compiled, proposal)

    def bad_source(self, name, data):
        p = self.bundle / name
        try:
            p.write_bytes(data)
            with self.assertRaises(ValueError):
                gate.Intake(self.base, bundle=self.bundle)
        finally:
            p.write_bytes(self.files[name])

    def test_baseline_replay(self):
        self.assertEqual(gate.sha(self.intake.core.encode(self.old)), gate.BASE_CATALOG_SHA)
        self.assertEqual(self.old["verified_files"], 453)
        self.assertEqual(self.old["verified_bytes"], 20_683_719)
        self.assertEqual(set(self.old["blocking_source_holds"]), set(gate.HOUSES))

    def test_current_replay(self):
        c = self.compiled
        self.assertEqual(c["verified_files"], EXPECTED_FILES)
        self.assertEqual(c["verified_bytes"], EXPECTED_BYTES)
        self.assertEqual(c["blocking_source_holds"], HELD)
        self.assertEqual(c["paired_source_preflight"], "HOLD" if HELD else "SOURCE_ONLY")
        self.assertEqual(c["shell_triangle_sum_excluding_leaves"], {"near": 20558, "far": 5688})
        self.assertEqual(c["persistent_ramp_triangles_excluding_shells"], 80)
        self.assertIs(c["placement_authorized"], False)
        self.assertIs(c["apk_authorized"], False)
        self.assertEqual(len(c["buildings"]), 8)
        self.assertEqual(c["device_acceptance"], "UNVERIFIED")
        self.assertEqual(c["native_acceptance"], "UNVERIFIED")

    def test_unchanged_legacy(self):
        for key in ("clinic", "visitor-office", "general", "grocery"):
            self.intake.core.compare(self.old["buildings"][key], self.compiled["buildings"][key])
        self.intake.core.compare(self.old["lineage_lr084"], self.compiled["lineage_lr084"])
        self.changed(lambda c: c["lineage_lr084"].update(restrictions=[]))

    def test_print_and_compare(self):
        data = subprocess.check_output(self.cmd + ["--print-catalog"])
        self.assertEqual(data, self.intake.core.encode(self.compiled))
        plan = self.test_dir / "candidate.json"
        plan.write_bytes(data)
        result = subprocess.run(self.cmd + ["--intake", "--compare", str(plan)], capture_output=True)
        self.assertEqual(result.returncode, 2 if HELD else 0, msg=result.stderr)
        self.assertEqual(json.loads(result.stdout)["blocking_source_holds"], HELD)
        for b in (self.intake.core.encode(self.old), data.replace(b'"apk_authorized": false',
                  b'"apk_authorized": true, "apk_authorized": false', 1)):
            plan.write_bytes(b)
            result = subprocess.run(self.cmd + ["--compare", str(plan)], capture_output=True)
            self.assertEqual(result.returncode, 1)
            self.assertIn(b"SOURCE_REFUSED", result.stderr)

    def test_modified_base_never_loaded(self):
        f = self.base / "check_catalog.py"
        saved = f.read_bytes()
        try:
            f.write_bytes(b'raise RuntimeError("must never load this file")\n')
            with self.assertRaisesRegex(ValueError, "wrong immutable bytes"):
                gate.baseline(self.base)
        finally:
            f.write_bytes(saved)

    def test_missing_v1_peer(self):
        f = self.base / "independent-evidence.json"
        saved = f.read_bytes()
        try:
            f.unlink()
            with self.assertRaises(FileNotFoundError):
                gate.baseline(self.base)
        finally:
            f.write_bytes(saved)

    def test_wrong_delta_lock(self):
        saved = gate.DELTA_SHA
        try:
            gate.DELTA_SHA = "0" * 64
            with self.assertRaises(ValueError):
                gate.baseline(self.base)
        finally:
            gate.DELTA_SHA = saved

    def test_missing_correction_from_bundle(self):
        for key in gate.PINS:
            name = next(iter(self.intake.lock["packages"][key]["files"]))
            f = self.bundle / name
            try:
                f.unlink()
                with self.assertRaises(ValueError):
                    gate.Intake(self.base, bundle=self.bundle)
            finally:
                f.write_bytes(self.files[name])

    def test_unapproved_overlay_in_bundle(self):
        p = self.bundle / "unverified.json"
        try:
            p.write_bytes(b"{}")
            with self.assertRaises(ValueError):
                gate.Intake(self.base, bundle=self.bundle)
        finally:
            p.unlink()

    def test_missing_inherited_blob(self):
        self.bad_source(gate.KIT + "clinic/suman_far.glb", b"")

    def test_executable_rejected_private_mode_ok(self):
        p = self.bundle / (gate.KIT + gate.SCHOOL + "school-proxies-v2.json")
        saved = p.stat().st_mode
        try:
            p.chmod(0o755)
            with self.assertRaises(ValueError):
                gate.Intake(self.base, bundle=self.bundle)
            p.chmod(0o600)
            gate.Intake(self.base, bundle=self.bundle).replay()
        finally:
            p.chmod(saved)

    def test_fail_on_mixed_player(self):
        a = self.intake.profiles["general_grocery"]["files"]["game/player.gd"]["verified_bytes_at"]
        b = self.intake.profiles["school"]["files"]["game/player.gd"]["verified_bytes_at"]
        self.bad_source(a, self.files[b])
        self.changed(lambda c: c["historical_evidence_profiles"]["school"]["files"].update(
            c["historical_evidence_profiles"]["general_grocery"]["files"]))

    def test_no_native_pair_substitution(self):
        self.changed(lambda c: c["historical_evidence_profiles"].update(runtime=True))
        self.changed(lambda c: c["historical_motion_inputs"].pop("candidate_requirement"))
        self.changed(lambda c: c["buildings"]["school"].update(
            historical_motion_commit=c["buildings"]["grocery"]["historical_motion_commit"]))

    def test_school_proxy_replacement(self):
        self.bad_source(gate.KIT + gate.SCHOOL + "school-proxies-v2.json",
                        self.files[gate.KIT + "school/school.json"])
        self.changed(lambda c: c["buildings"]["school"].update(
            proxy_contract=self.old["buildings"]["school"]["proxy_contract"]))
        self.changed(lambda c: c["buildings"]["school"].update(base_box_count=46))

    def test_school_route_not_terrain(self):
        self.changed(lambda c: c["buildings"]["school"].update(forecourt_verified=True))
        self.changed(lambda c: c["buildings"]["school"]["static_source_route"].update(start_z_m=4.35))
        self.changed(lambda c: c["buildings"]["school"].pop("route_peer"))
        self.changed(lambda c: c["buildings"]["school"].pop("lod_contract_pointer"))

    def test_no_discarded_compound(self):
        for k in gate.HOUSES:
            self.changed(lambda c: c["buildings"].pop(k))
            self.changed(lambda c: c["house_variants"]["stock_index"]["compounds"].pop(k))

    def test_index_wrong_stream_or_overhead(self):
        for filename in ("gil_i_safed_near_indexed.glb", "overhead.json", "review.json"):
            name = gate.KIT + gate.INDEX + filename
            data = self.files[name]
            self.bad_source(name, data[:-1] + bytes([data[-1] ^ 1]))

    def test_no_stock_blend(self):
        for name in gate.HOUSES:
            for tier in ("near", "far"):
                self.changed(lambda c: c["buildings"][name].update(
                    {tier: c["house_variants"]["stock_index"]["compounds"][name][tier]}))
            self.changed(lambda c: c["buildings"][name].update(near=self.old["buildings"][name]["near"]))
            self.changed(lambda c: c["buildings"][name].update(overhead=c["house_variants"]["stock_index"]["overhead"]))
        self.changed(lambda c: c["house_variants"]["stock_index"].update(selected=True))

    def test_same_name_old_threshold_input(self):
        name = "du_hujra_near.glb"
        self.bad_source(gate.KIT + "houses-threshold-v1/near/" + name, self.files[gate.KIT + "houses/" + name])

    def test_ramps_and_detached_entry(self):
        self.changed(lambda c: c["buildings"]["du_hujra"]["inward_directions_overriding_stock"].update(
            {"канорӣ_дар_1": [1, 0, 0]}))
        for name in gate.HOUSES:
            self.changed(lambda c: c["buildings"][name].pop("ramp"))
            self.changed(lambda c: c["buildings"][name].update(ramp_hulls=0))
            self.changed(lambda c: c["buildings"][name].pop("threshold_contract"))

    def test_no_implicit_resolution(self):
        self.changed(lambda c: c.update(paired_source_preflight="READY_FOR_PLAY"))
        self.changed(lambda c: c["house_variants"]["threshold"].update(selected=True))
        self.changed(lambda c: c["house_variants"]["corrected_entry_index"].update(selected=False))
        self.changed(lambda c: c["house_variants"].pop("corrected_entry_index"))

    def test_integration_explicitly_held(self):
        result = subprocess.run(self.cmd + ["--intake", "--integration"], capture_output=True)
        self.assertEqual(result.returncode, 2)
        holds = json.loads(result.stdout)["remaining_acceptance_holds"]
        self.assertEqual(set(holds), {"legacy_siting", "school_forecourt", "native",
                                     "mobile", "packaging", "release"})
        for key in holds:
            self.changed(lambda c: c["remaining_acceptance_holds"].pop(key))

    def test_exact_rebound_kit(self):
        h = [self.compiled["buildings"][name] for name in gate.HOUSES]
        self.assertEqual(sum(i["fixed_shape_count_including_ramps"] for i in h), 199)
        self.assertEqual(sum(i["new_overhead_boxes"] for i in h), 80)
        self.assertEqual(sum(i["remapped_triangle_starts"] for i in h), 37)
        self.assertEqual(sum(i["ramp_hulls"] for i in h), 5)
        self.assertEqual(sum(i[k]["bytes"] for i in h for k in ("near", "far", "ramp")), 494172)
        for item in h:
            self.assertIsNone(item["source_hold"])
            self.assertEqual(item["near"]["commit"], gate.PINS["entry_index"][0])
            self.assertEqual(item["overhead"]["commit"], gate.PINS["entry_index"][0])
            self.assertEqual(item["ramp"]["commit"], gate.PINS["threshold"][0])
            self.assertEqual(item["far"]["commit"], self.intake.pk["houses"]["commit"])

    def test_equivalent_but_unreviewed_unindexed_near(self):
        for key in gate.HOUSES:
            self.changed(lambda c: c["buildings"][key].update(
                near=c["buildings"][key]["corrected_unindexed_reference_only"]))
            self.changed(lambda c: c["buildings"][key].pop("overhead"))
            self.changed(lambda c: c["buildings"][key].update(remapped_triangle_starts=-1))
            self.changed(lambda c: c["buildings"][key].update(fixed_shape_count_including_ramps=0))

    def test_rehashing_stale_selector_does_not_prove_alignment(self):
        # Simulate metadata errors *inside* a prospective future review. Reach the geometry
        # check deliberately, without weakening the public locked-file verification.
        subject = copy.copy(self.intake)
        subject.files = dict(self.files)
        records = copy.deepcopy(self.old["buildings"])
        subject.threshold(records)
        d = "houses-entry-index-v2/"
        i, h, p = (d + name for name in ("entry-index-v2.json", "entry-overhead-v2.json",
                                         "independent-entry-index-result.json"))
        index, heights, peer = map(subject.document, (i, h, p))
        boxes = heights["compounds"]["du_hujra"]["additive_local_aabbs"]
        target = next(row for row in boxes if row["first_triangle"] != row["stock_first_triangle"])
        target["first_triangle"] = target["stock_first_triangle"]
        subject.files[gate.KIT + h] = subject.core.encode(heights)
        index["overhead_sha256"] = peer["overhead_manifest_sha256"] = subject.ref(h)["sha256"]
        subject.files[gate.KIT + i] = subject.core.encode(index)
        peer["index_manifest_sha256"] = subject.ref(i)["sha256"]
        subject.files[gate.KIT + p] = subject.core.encode(peer)
        with self.assertRaisesRegex(ValueError, "stale triangle selector|duplicate box"):
            subject.entry_binding(records)

    def test_rebind_does_not_accept_stock_overhead(self):
        self.bad_source(gate.KIT + "houses-entry-index-v2/entry-overhead-v2.json",
                        self.files[gate.KIT + gate.INDEX + "overhead.json"])
        self.bad_source(gate.KIT + "houses-entry-index-v2/du_hujra_entry_near_indexed.glb",
                        self.files[gate.KIT + gate.INDEX + "du_hujra_near_indexed.glb"])

    def test_no_native_or_release_claims(self):
        for k in ("device_acceptance", "native_acceptance"):
            self.changed(lambda c: c.update({k: "PASS"}))
        for k in ("apk_authorized", "placement_authorized"):
            for v in (0, True, "false", None):
                self.changed(lambda c: c.update({k: v}))
        self.changed(lambda c: c.update(device_fps=60))

    def test_legacy_then_current_package_omission(self):
        for key in ("grocery_canopy", "office_overhead", *gate.PINS):
            self.changed(lambda c: c["reviewed_corrections"].pop(key))
            self.changed(lambda c: c["package_pins"].pop(key))

    def test_unchanged_compatible_shops(self):
        self.changed(lambda c: c["buildings"]["general"].update(
            leaf=c["buildings"]["general"]["stock_leaf_reference_only"]))
        self.changed(lambda c: c["buildings"]["grocery"].update(overhead=c["buildings"]["general"]["overhead"]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    src = parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--bundle", type=Path)
    src.add_argument("--git", type=Path)
    parser.add_argument("--base", type=Path, default=gate.BASE_DIR)
    OPTIONS = parser.parse_args()
    unittest.main(argv=[sys.argv[0]], verbosity=2)
