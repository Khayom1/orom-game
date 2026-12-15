"""Exact-source version/skin acceptance fixtures; no engine or APK signature claim."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("delivery_contract17", ROOT / "tools/assemble_delivery.py")
pack = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(pack)

SKINS = {f"assets/characters/{name}.glb" for name in ("player", "player_arms", "visitor", "firuz")}
SOURCES = ["game/character_visual.gd", "game/vehicle.gd", "game/product_world.gd", "game/rural_driver.gd",
    "game/main.gd", "game/player.gd", "qa/hand_skin.gd", "qa/steering_quality_contacts.gd",
    "qa/cabin_quality_capture.gd", "qa/steering_grip_quality_test.gd",
    "assets/vehicles/sarband_4x4.glb", "assets/rural_vehicle/rural_pickup.glb",
    "assets/characters/player.glb", "assets/characters/player_arms.glb", "assets/characters/visitor.glb", "assets/characters/firuz.glb"]


class ExactSourceDeliveryContractTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="orom-delivery17-")
        self.root = Path(self.temp.name)
        self.repo = self.root / "repo"; self.repo.mkdir()
        self.git("init"); self.git("config", "user.name", "Delivery fixture")
        self.git("config", "user.email", "fixture@example.invalid")

    def tearDown(self):
        self.temp.cleanup()

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.repo), *args], stderr=subprocess.DEVNULL)

    def commit(self):
        self.git("add", "."); self.git("commit", "-m", "Synthetic acceptance inputs")
        return self.git("rev-parse", "HEAD").decode().strip()

    def preset(self, code="17", index=0, prefix="", suffix=""):
        text = prefix + f'[preset.{index}]\nname="Android"\nplatform="Android"\n\n[preset.{index}.options]\nversion/code={code}\nversion/name="0.5.0"\n' + suffix
        (self.repo / "export_presets.cfg").write_text(text)
        return self.commit()

    def test_selected_positive_integer_update_code_matches(self):
        commit = self.preset()
        proof = pack.verify_apk_version_code(self.repo, commit, "17")
        self.assertEqual(proof["apk_version_code"], 17)
        self.assertEqual(proof["export_presets_sha256"], pack.digest(self.repo / "export_presets.cfg"))

    def test_old_code16_is_rejected_for17_even_with_same_package_name_and_signer(self):
        commit = self.preset("17")
        # Signature validation is independent and remains unchanged. These are
        # the accepted old package/code fields, not a newly signed synthetic APK.
        badging = "package: name='com.orom.stillwaters' versionCode='16' versionName='0.5.0'"
        actual = re.search(r"versionCode='([^']+)'", badging)[1]
        with self.assertRaisesRegex(pack.Refusal, "differs from the exact selected"):
            pack.verify_apk_version_code(self.repo, commit, actual)

    def test_dirty_workspace_cannot_change_the_selected_commit_code(self):
        commit = self.preset("17")
        path = self.repo / "export_presets.cfg"; path.write_text(path.read_text().replace("version/code=17", "version/code=16"))
        self.assertEqual(pack.verify_apk_version_code(self.repo, commit, "17")["expected_version_code"], 17)
        with self.assertRaises(pack.Refusal): pack.verify_apk_version_code(self.repo, commit, "16")

    def test_android_preset_is_selected_by_name_not_index_or_first_code(self):
        commit = self.preset(index=3, prefix='[preset.0]\nname="Desktop"\nplatform="Linux"\n[preset.0.options]\nversion/code=999\n')
        self.assertEqual(pack.verify_apk_version_code(self.repo, commit, "17")["preset_section"], "preset.3")

    def test_ambiguous_or_non_android_preset_is_rejected(self):
        commit = self.preset(suffix='\n[preset.2]\nname="Android"\nplatform="Android"\n[preset.2.options]\nversion/code=17\n')
        with self.assertRaisesRegex(pack.Refusal, "unique Android"): pack.verify_apk_version_code(self.repo, commit, "17")
        path = self.repo / "export_presets.cfg"
        path.write_text('[preset.0]\nname="Android"\nplatform="Linux"\n[preset.0.options]\nversion/code=17\n')
        commit = self.commit()
        with self.assertRaisesRegex(pack.Refusal, "unique Android"): pack.verify_apk_version_code(self.repo, commit, "17")

    def test_source_code_must_be_unambiguous_integer(self):
        for code in ('"17"', "17.0", "true", "0", "-1", str(1 << 31), "017", "", "17\nversion/code=18"):
            commit = self.preset(code)
            with self.subTest(code=code), self.assertRaises(pack.Refusal): pack.verify_apk_version_code(self.repo, commit, "17")

    def test_badging_code_cannot_be_coerced_from_other_types(self):
        commit = self.preset()
        for code in (17, 17.0, True, "17.0", "0", "-17", str(1 << 31), "017", " 17", "17x", None):
            with self.subTest(code=code), self.assertRaises(pack.Refusal): pack.verify_apk_version_code(self.repo, commit, code)

    def test_ini_defaults_cannot_invent_godot_preset_fields(self):
        (self.repo / "export_presets.cfg").write_text('[DEFAULT]\nname="Android"\nplatform="Android"\nversion/code=17\n[preset.0]\n[preset.0.options]\n')
        commit = self.commit()
        with self.assertRaisesRegex(pack.Refusal, "cannot inherit INI defaults"):
            pack.verify_apk_version_code(self.repo, commit, "17")

    def grip_fixture(self, omit_tracked=None, extra=None):
        inventory = list(SOURCES) + ([extra] if extra else [])
        for name in inventory:
            if name in SKINS or name == omit_tracked or name == extra: continue
            path = self.repo / name; path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(("Synthetic bytes for acceptance test: " + name + "\n").encode())
        script = self.repo / "qa/steering_grip_quality_test.gd"
        script.write_text("const SOURCES := " + json.dumps(inventory) + "\n")
        workflow = self.repo / ".github/workflows/android.yml"; workflow.parent.mkdir(parents=True)
        workflow.write_text("timeout 120 godot --headless --verbose --audio-driver Dummy --fixed-fps 60 --path . --script res://qa/steering_grip_quality_test.gd 2>&1 | tee build/steering-grip-quality.log\n"
                            "grep -F OROM_STEERING_GRIP_QUALITY_OK build/steering-grip-quality.log\n")
        commit = self.commit()
        hashes = {name: pack.digest(self.repo / name) if (self.repo / name).exists() else hashlib.sha256(name.encode()).hexdigest() for name in inventory}
        report = {"phase": "after", "passed": True, "checks": [{"test": "synthetic source acceptance", "passed": True}],
                  "source_hashes": hashes, "source_unchanged": True}
        return commit, report

    def test_complete_declared_grip_inventory_allows_only_four_prepared_skins(self):
        commit, report = self.grip_fixture()
        proof = pack.verify_steering_grip_sources(self.repo, commit, report)
        self.assertEqual(set(proof["prepared_asset_hashes_recorded_by_CI"]), SKINS)
        self.assertEqual(len(proof["verified_git_files"]), 12)

    def test_before_phase_or_changed_source_is_rejected(self):
        commit, report = self.grip_fixture()
        for key, value in (("phase", "before"), ("phase", None), ("source_unchanged", False), ("source_unchanged", 1)):
            row = copy.deepcopy(report); row[key] = value
            with self.subTest(key=key, value=value), self.assertRaises(pack.Refusal):
                pack.verify_steering_grip_sources(self.repo, commit, row)

    def test_missing_or_added_declared_input_is_rejected(self):
        commit, report = self.grip_fixture()
        for name in SOURCES:
            row = copy.deepcopy(report); del row["source_hashes"][name]
            with self.subTest(missing=name), self.assertRaises(pack.Refusal): pack.verify_steering_grip_sources(self.repo, commit, row)
        report["source_hashes"]["assets/characters/other.glb"] = "a" * 64
        with self.assertRaises(pack.Refusal): pack.verify_steering_grip_sources(self.repo, commit, report)

    def test_untracked_vehicle_model_is_not_a_prepared_character_exception(self):
        commit, report = self.grip_fixture(omit_tracked="assets/vehicles/sarband_4x4.glb")
        with self.assertRaisesRegex(pack.Refusal, "non-character input"): pack.verify_steering_grip_sources(self.repo, commit, report)

    def test_declared_arbitrary_prepared_asset_is_still_rejected(self):
        commit, report = self.grip_fixture(extra="assets/unrelated.glb")
        with self.assertRaisesRegex(pack.Refusal, "non-character input"): pack.verify_steering_grip_sources(self.repo, commit, report)

    def test_untracked_runtime_is_never_a_prepared_asset(self):
        commit, report = self.grip_fixture(omit_tracked="game/vehicle.gd")
        with self.assertRaisesRegex(pack.Refusal, "Uncommitted source"): pack.verify_steering_grip_sources(self.repo, commit, report)

    def test_changed_tracked_model_or_runtime_hash_is_rejected(self):
        commit, report = self.grip_fixture()
        for name in ("assets/vehicles/sarband_4x4.glb", "game/character_visual.gd"):
            row = copy.deepcopy(report); row["source_hashes"][name] = "a" * 64
            with self.subTest(name=name), self.assertRaisesRegex(pack.Refusal, "Stale source hash"):
                pack.verify_steering_grip_sources(self.repo, commit, row)

    def test_required_floor_routes_the_actual_report_to_the_strict_grip_branch(self):
        commit, report = self.grip_fixture()
        native = self.root / "native"; native.mkdir(); product = self.root / "product"; product.mkdir()
        path = native / "steering-grip-quality.json"; path.write_text(json.dumps(report))
        (native / "steering-grip-quality.log").write_text("OROM_STEERING_GRIP_QUALITY_OK\n")
        floor = (("qa/steering_grip_quality_test.gd", "steering-grip-quality.log", "steering-grip-quality.json", "OROM_STEERING_GRIP_QUALITY_OK"),)
        with patch.object(pack, "REQUIRED_GATES", floor):
            accepted = pack.inspect_required_gates(self.repo, commit, native, product)
            self.assertEqual(set(accepted["required_reports"][path.name]["source_proof"]["prepared_asset_hashes_recorded_by_CI"]), SKINS)
            report["phase"] = "before"; path.write_text(json.dumps(report))
            with self.assertRaises(pack.Refusal): pack.inspect_required_gates(self.repo, commit, native, product)


if __name__ == "__main__":
    unittest.main()
