"""Proof of the fictional histories contract; never a native runtime check."""
import copy
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("history_contract", ROOT / "tools/check_household_histories.py")
h = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(h)


class FictionalHistoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.real, cls.roster, cls.places = h.load(ROOT)

    def clone(self):
        return copy.deepcopy(self.real)

    def refused(self, altered, reason):
        with self.assertRaisesRegex(h.InvalidHistory, reason):
            h.validate(altered, self.roster, self.places)

    def test_full_exact_pinned_roster_is_advisory_only(self):
        actual = h.validate(self.real, self.roster, self.places)
        self.assertEqual(actual, {
            "households": 40, "linked": 12, "unplaced": 28,
            "relationship_records": 40, "resident_threads": 159,
            "events": 80, "planning_hooks": 80, "regional_context_sources": 6,
            "advisory_only": True, "runtime_verified": False,
        })

    def test_cli_gives_repeatable_summary(self):
        a = subprocess.check_output([sys.executable, "-B", str(ROOT / "tools/check_household_histories.py")])
        b = subprocess.check_output([sys.executable, "-B", str(ROOT / "tools/check_household_histories.py"), "--repo", str(ROOT)])
        self.assertEqual(a, b)
        self.assertEqual(json.loads(a)["resident_threads"], 159)

    def test_duplicate_json_key(self):
        with self.assertRaisesRegex(h.InvalidHistory, "duplicate JSON key"):
            h.unique_json(b'{"scope":"fictional", "scope":"live"}')

    def test_source_must_stay_the_exact_reviewed_roster_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / h.ROSTER
            path.parent.mkdir(parents=True)
            path.write_bytes((ROOT / h.ROSTER).read_bytes() + b"\n")
            with self.assertRaisesRegex(h.InvalidHistory, "canonical roster differs"):
                h.load(Path(tmp))

    def test_source_metadata_cannot_be_spoofed(self):
        v = self.clone()
        v["roster_source_sha256"] = "a"*64
        self.refused(v, "roster identity")

    def test_no_override_of_static_scope(self):
        v = self.clone()
        v["scope"] = "active_gameplay"
        self.refused(v, "wrong scope")

    def test_owner_metadata_not_in_schema(self):
        for extra in [{"owned_vehicle": "sedan"}, {"livestock_count": 4}, {"activation": True}, {"next_day": "spring"}]:
            with self.subTest(extra=extra):
                v = self.clone()
                v["households"][0].update(extra)
                self.refused(v, "unexpected fields")

    def test_no_location_or_home_switch(self):
        v = self.clone()
        v["households"][0]["site_id"] = "chashmasor"
        self.refused(v, "site mismatch")
        v = self.clone()
        v["households"][0]["home_context"]["home_id"] = "home_02"
        self.refused(v, "unsupported home")

    def test_no_fake_physical_home_for_unplaced_family(self):
        v = self.clone()
        row = next(x for x in v["households"] if x["home_context"]["state"] == "awaiting_placement")
        row["home_context"] = {"state": "existing_home", "home_id": "home_02"}
        self.refused(v, "unsupported home/placement")

    def test_duplicate_or_missing_family(self):
        v = self.clone()
        v["households"][1] = v["households"][0]
        self.refused(v, "duplicate household")
        v = self.clone()
        v["households"].pop()
        self.refused(v, "exactly 40")

    def test_wrong_kinship_in_same_family_rejected(self):
        v = self.clone()
        v["households"][0]["kin_reference"][0] = "parent_of"
        self.refused(v, "unsupported kin edge")

    def test_borrowed_neighbor_kinship_is_rejected(self):
        v = self.clone()
        v["households"][0]["kin_reference"] = list(v["households"][1]["kin_reference"])
        self.refused(v, "unsupported kin edge")

    def test_fabricated_source_url_is_rejected(self):
        v = self.clone()
        v["regional_context"]["mvd_courtyard"] = "https://example.invalid/"
        self.refused(v, "unreviewed regional source")

    def test_valid_source_for_wrong_theme_is_also_rejected(self):
        v = self.clone()
        v["households"][0]["context_sources"] = ["unesco_chakan"]
        self.refused(v, "context source mismatch")

    def test_neighbor_occupation_age_and_life_stage_cannot_be_relabelled(self):
        for key, value in [("day_role", "baker"), ("age_years", 18), ("age_years", True), ("life_stage", "child")]:
            with self.subTest(key=key):
                v = self.clone()
                v["households"][0]["resident_threads"][0][key] = value
                self.refused(v, "identity age, role or life-stage drift")

    def test_other_family_perspective_or_duplicate_identity_refused(self):
        v = self.clone()
        v["households"][0]["resident_threads"][0] = v["households"][1]["resident_threads"][0]
        self.refused(v, "foreign resident")
        v = self.clone()
        v["households"][0]["resident_threads"][0] = v["households"][0]["resident_threads"][1]
        self.refused(v, "duplicate or foreign resident")

    def test_future_or_reversed_event_is_refused(self):
        for first, second in [(-2, 1), (2, 3), (2, 2), (True, 1)]:
            with self.subTest(first=first, second=second):
                v = self.clone()
                v["households"][0]["events"][0]["years_ago"] = first
                v["households"][0]["events"][1]["years_ago"] = second
                self.refused(v, "future or out-of-order memory")

    def test_year_when_witness_is_not_yet_born_is_refused(self):
        v = self.clone()
        event = v["households"][0]["events"][0]
        event["years_ago"] = 8
        event["member_ids"].append("family_01_n02")
        self.refused(v, "witness too young or not yet born")

    def test_event_cannot_claim_foreign_or_duplicated_witness(self):
        v = self.clone()
        v["households"][0]["events"][0]["member_ids"].append("shirin")
        self.refused(v, "mixed-household")
        v = self.clone()
        v["households"][0]["events"][0]["member_ids"].append("navruz")
        self.refused(v, "repeated witness")

    def test_reviewed_third_witness_is_present_and_cannot_be_omitted(self):
        target = next(x for x in self.real["households"] if x["household_id"] == "cha_family_02")
        self.assertIn("cha_family_02_n01", target["events"][0]["member_ids"])
        self.assertEqual(h.validate(self.real, self.roster, self.places)["events"], 80)
        v = self.clone()
        event = next(x for x in v["households"] if x["household_id"] == "cha_family_02")["events"][0]
        event["member_ids"].remove("cha_family_02_n01")
        self.refused(v, "named resident not declared")

    def test_canonical_named_witness_spelling_cannot_be_lost(self):
        v = self.clone()
        event = next(x for x in v["households"] if x["household_id"] == "household_p039")["events"][1]
        self.assertIn("p039_n05", event["member_ids"])
        self.assertIn("Шабистони", event["text_tg"])
        event["text_tg"] = event["text_tg"].replace("Шабистони", "Шабистонӣ")
        self.refused(v, "noncanonical resident name spelling")

    def test_symbolic_school_building_and_neighbor_place_not_invented(self):
        for anchor in ["school", "workshop", "home_01", "my_new_stable"]:
            with self.subTest(anchor=anchor):
                v = self.clone()
                v["households"][0]["events"][0]["location"]["anchor"] = anchor
                self.refused(v, "unsupported location")

    def test_hook_references_own_memory_and_own_eligible_actor(self):
        for key, value in [
            ("memory_id", "family_02_memory"),
            ("resident_id", "shirin"),
            ("intent", "spawn_actor"),
            ("intent", "set_clock"),
        ]:
            with self.subTest(key=key):
                v = self.clone()
                v["households"][0]["planning_hooks"][0][key] = value
                self.refused(v, "unsupported planning hook")

    def test_copying_resident_or_history_prose_refused(self):
        v = self.clone()
        src = v["households"][0]["resident_threads"][0]["perspective_tg"]
        v["households"][1]["resident_threads"][0]["perspective_tg"] = src.upper()
        self.refused(v, "duplicate prose")
        v = self.clone()
        v["households"][1]["events"][0]["text_tg"] = v["households"][0]["events"][0]["text_tg"]
        self.refused(v, "duplicate prose")

    def test_place_allowlist_does_not_create_game_entities(self):
        self.assertEqual(self.places["sarband"], {"village", "teahouse"})
        self.assertEqual(self.places["bogiston"], {"bogiston", "bakery", "orchard", "farm"})
        self.assertEqual(self.places["chashmasor"], {"chashmasor", "workshop"})
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "game"
            path.mkdir()
            for fname in ["village_layout.gd", "rural_layout.gd"]:
                src = (ROOT / "game" / fname).read_text(encoding="utf-8")
                (path / fname).write_text(src.replace('"id":"orchard"', '"id":"not_an_orchard"'), encoding="utf-8")
            with self.assertRaisesRegex(h.InvalidHistory, "unsupported Bogiston markers"):
                h.source_places(Path(tmp))


if __name__ == "__main__":
    unittest.main()
