"""Exact projection checks; no candidate package or live NPC count claim."""
import copy
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("contract", ROOT / "tools/check_population_roster.py")
contract = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(contract)
TARGET = {"household_p021": "bog_infill_01", "household_p022": "bog_infill_02"}


def check_projection(roster, actual):
    people = set()
    expected = []
    for household in roster["households"]:
        hid = household["id"]
        if hid not in TARGET:
            continue
        contract.need(household["site_id"] == "bogiston" and household["home_binding"] == {
            "state": "existing_home", "home_id": TARGET[hid]}, "Unplaced or mismatched pilot home")
        members = household["members"]
        for member in members:
            pid = member["id"]
            contract.need(pid not in people and "legacy_profile" not in member, "Repeated or legacy ID")
            people.add(pid)
        expected.append({"id": hid, "home_id": TARGET[hid], "members": members})
    contract.need(len(people) == 10 and len(expected) == 2 and actual == expected, "Projection differs from exact roster")
    return people


class InfillRegistry(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.roster = contract.read_roster((ROOT / contract.ROSTER).read_bytes())
        cls.projection = contract.list_literal(ROOT, "game/infill_household_registry.gd", "HOUSEHOLDS")

    def test_exact_exportable_projection_and_links(self):
        ids = check_projection(self.roster, self.projection)
        actual = contract.validate(self.roster, contract.source_contract(ROOT))
        self.assertEqual(len(ids), 10)
        self.assertEqual(actual["preserved_legacy_profiles"], 18)
        self.assertEqual(actual["placement"]["awaiting_placement_households"], 28)
        self.assertEqual(actual["placement"]["existing_home_households"], 12)
        self.assertFalse(any(pid.startswith("p023_") for pid in ids))
        self.assertNotIn("bog_infill_03", {row["home_id"] for row in self.projection})

    def test_unbound_families_never_pass(self):
        roster = copy.deepcopy(self.roster)
        row = next(h for h in roster["households"] if h["id"] == "household_p021")
        row["home_binding"] = {"state": "awaiting_placement", "plot_key": "p021"}
        with self.assertRaisesRegex(contract.InvalidRoster, "Unplaced"):
            check_projection(roster, self.projection)

    def test_legacy_substitution_is_not_allowed(self):
        source = copy.deepcopy(self.projection)
        source[0]["members"][0]["id"] = "navruz"
        with self.assertRaisesRegex(contract.InvalidRoster, "differs"):
            check_projection(self.roster, source)

    def test_duplicate_and_changed_age_do_not_match(self):
        source = copy.deepcopy(self.projection)
        source[0]["members"][1] = source[0]["members"][0]
        with self.assertRaisesRegex(contract.InvalidRoster, "differs"):
            check_projection(self.roster, source)
        source = copy.deepcopy(self.projection)
        source[1]["members"][2]["age_years"] += 1
        with self.assertRaisesRegex(contract.InvalidRoster, "differs"):
            check_projection(self.roster, source)


if __name__ == "__main__":
    unittest.main()
