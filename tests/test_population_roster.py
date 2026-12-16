"""Roster contract, legacy invariants and strict missing-home gate."""
import copy
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("population_contract", ROOT / "tools/check_population_roster.py")
roster = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(roster)


class PopulationRosterTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.real = roster.read_roster((ROOT / roster.ROSTER).read_bytes())
        cls.contract = roster.source_contract(ROOT)

    def clone(self):
        return copy.deepcopy(self.real)

    def refused(self, value, pattern):
        with self.assertRaisesRegex(roster.InvalidRoster, pattern):
            roster.validate(value, self.contract)

    def test_real_seed_and_preserved_source(self):
        actual = roster.validate(self.real, self.contract)
        self.assertEqual((actual["households"], actual["resident_identities"]), (40, 159))
        self.assertEqual(actual["preserved_legacy_profiles"], 18)
        self.assertEqual(actual["placement"], {"existing_home_households": 11,
            "existing_home_members": 47, "awaiting_placement_households": 29,
            "awaiting_placement_members": 112})
        self.assertFalse(actual["runtime_verified"])
        self.assertFalse(actual["all_homes_linked"])
        self.assertGreater(actual["family_edge_counts"]["grandparent_of"], 0)
        self.assertGreater(actual["family_edge_counts"]["guardian_of"], 0)

    def test_cli_is_deterministic_and_strict_refuses(self):
        command = [sys.executable, "-B", str(ROOT / "tools/check_population_roster.py")]
        a = subprocess.run(command, check=True, capture_output=True)
        b = subprocess.run(command, check=True, capture_output=True)
        self.assertEqual(a.stdout, b.stdout)
        self.assertEqual(json.loads(a.stdout)["households"], 40)
        strict = subprocess.run(command + ["--require-all-homes"], capture_output=True)
        self.assertEqual(strict.returncode, 1)
        self.assertIn(b"29 households have no real home", strict.stderr)
        self.assertEqual(strict.stdout, b"")

    def test_pending_plot_cannot_masquerade_as_house_or_coordinate(self):
        v = self.clone()
        v["households"][9]["home_binding"] = {"state": "existing_home", "home_id": "p010"}
        self.refused(v, "Home mismatch")
        v = self.clone()
        v["households"][9]["home_binding"]["world_x"] = 99
        self.refused(v, "Invalid fields")

    def test_plot_reservation_cannot_repeat(self):
        v = self.clone()
        v["households"][10]["home_binding"] = v["households"][9]["home_binding"]
        self.refused(v, "Duplicate or false")

    def test_two_infill_bindings_must_resolve_to_their_own_physical_source_table(self):
        _, homes, _ = self.contract
        self.assertEqual(homes[("bogiston", "bog_infill_01")], "household_p021")
        self.assertEqual(homes[("bogiston", "bog_infill_02")], "household_p022")
        v = self.clone()
        home = next(h for h in v["households"] if h["id"] == "household_p021")
        home["home_binding"]["home_id"] = "bog_infill_02"
        self.refused(v, "Home mismatch")

    def test_existing_household_cannot_be_relocated(self):
        v = self.clone()
        v["households"][0]["home_binding"]["home_id"] = "home_03"
        self.refused(v, "Home mismatch")

    def test_duplicate_resident_across_sites(self):
        v = self.clone()
        v["households"][9]["members"][0]["id"] = "navruz"
        self.refused(v, "Duplicate/invalid resident")

    def test_corrupted_role_or_voice_on_legacy_profile(self):
        for field, value in (("voice", "generic"), ("name", "Наврӯзбек"), ("model", 7)):
            with self.subTest(field=field):
                v = self.clone()
                v["households"][0]["members"][0]["legacy_profile"][field] = value
                self.refused(v, "Changed legacy profile")

    def test_existing_source_addition_cannot_be_ignored(self):
        sites, homes, old = copy.deepcopy(self.contract)
        old["someone_new"] = old["navruz"]
        with self.assertRaisesRegex(roster.InvalidRoster, "Existing residents missing"):
            roster.validate(self.real, (sites, homes, old))

    def test_legacy_partner_cannot_be_reassigned_as_sibling(self):
        v = self.clone()
        v["households"][0]["family_edges"][0][0] = "sibling"
        self.refused(v, "Legacy family link lost")

    def test_cross_household_kin_detected(self):
        v = self.clone()
        v["households"][1]["family_edges"][0][2] = "navruz"
        self.refused(v, "cross-household kin")

    def test_reverse_duplicate_partner_detected(self):
        v = self.clone()
        v["households"][0]["family_edges"].append(["partner", "mehrona", "navruz"])
        self.refused(v, "reversed")

    def test_no_parent_with_implausible_age_gap(self):
        v = self.clone()
        v["households"][0]["family_edges"].append(["parent_of", "navruz", "mehrona"])
        self.refused(v, "Implausible")

    def test_minor_cannot_work_even_if_role_variants_are_customized(self):
        v = self.clone()
        v["households"][0]["members"][2]["routine"] = "paid_early"
        self.refused(v, "minor")

    def test_minor_needs_parent_or_guardian_not_just_social_link(self):
        v = self.clone()
        family = v["households"][10]
        family["family_edges"] = [row for row in family["family_edges"] if row[0] != "guardian_of"]
        self.refused(v, "Minor without co-resident caregiver")

    def test_unknown_schedule_location_or_out_of_order_time_refused(self):
        v = self.clone()
        v["routine_templates"]["school_am"][2][2] = "imaginary_school"
        self.refused(v, "Unknown symbolic")
        v = self.clone()
        v["routine_templates"]["school_am"][2][0] = 359
        self.refused(v, "minute range/order")

    def test_invalid_household_size_and_truncated_roster(self):
        v = self.clone()
        v["households"] = v["households"][:-1]
        self.refused(v, "At least 40")
        v = self.clone()
        v["households"][10]["members"].pop()
        self.refused(v, "Household size")

    def test_duplicate_json_key_refused(self):
        with self.assertRaisesRegex(roster.InvalidRoster, "Duplicate JSON key"):
            roster.read_roster(b'{"schema_version":1,"schema_version":2}')


if __name__ == "__main__":
    unittest.main()
