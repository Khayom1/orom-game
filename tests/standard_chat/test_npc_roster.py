"""SC-001 supplemental contract tests; fixtures are deliberately synthetic."""
from copy import deepcopy
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("sc001", ROOT / "tools/standard_chat/check_npc_roster.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)
audit, identity_hash = MODULE.audit, MODULE.identity_hash


class SupplementTests(unittest.TestCase):
    def setUp(self):
        self.data = {"routine_templates": {"r": [[0,"rest","home"],[600,"family","home"],[700,"garden","home_yard"]]},
                     "households": [{"id":"household_p010", "site_id":"sarband",
                        "home_binding":{"state":"existing_home","home_id":"h1"},
                        "members":[{"id":i,"age_years":a,"life_stage":s,"routine":"r","day_role":"gardening"}
                                   for i,a,s in [("a",70,"elder"),("b",40,"adult"),("c",10,"child")]],
                        "family_edges":[["parent_of","a","b"],["parent_of","b","c"]]}]}
        self.homes = {("sarband","h1"):"household_p010"}
        self.pin = identity_hash(self.data["households"])

    def run_audit(self):
        return audit(self.data, self.homes, counts=(1,3), fingerprint=self.pin)

    def test_positive(self):
        self.assertEqual(self.run_audit()["linked_residents"], 3)

    def test_reordered(self):
        self.data["households"][0]["members"].reverse()
        self.assertEqual(self.run_audit()["residents"], 3)

    def test_valid_pending(self):
        self.homes.clear()
        self.data["households"][0]["home_binding"] = {"state":"awaiting_placement","plot_key":"p010"}
        self.assertEqual(self.run_audit()["pending_households"], 1)

    def test_mutations(self):
        cases = [
            ("count", lambda h,d,m: h["members"].pop()),
            ("duplicate resident", lambda h,d,m: h["members"][1].update(id="a")),
            ("identity", lambda h,d,m: h["members"][1].update(id="replacement")),
            ("unknown source", lambda h,d,m: m.update({("sarband","h2"):"other"})),
            ("multiple source", lambda h,d,m: m.update({("sarband","h2"):h["id"]})),
            ("hidden", lambda h,d,m: h.update(home_binding={"state":"awaiting_placement","plot_key":"p010"})),
            ("unowned", lambda h,d,m: m.clear()),
            ("grandparent", lambda h,d,m: h["family_edges"].append(["parent_of","a","c"])),
            ("dangling", lambda h,d,m: h["family_edges"].append(["sibling","a","missing"])),
            ("duplicate family", lambda h,d,m: h["family_edges"].append(h["family_edges"][0])),
            ("invalid age", lambda h,d,m: h["members"][0].update(age_years=True)),
            ("age stage", lambda h,d,m: h["members"][0].update(life_stage="adult")),
            ("family time", lambda h,d,m: d["routine_templates"]["r"].pop(1)),
            ("garden intent", lambda h,d,m: d["routine_templates"]["r"].pop()),
        ]
        original, owners = deepcopy(self.data), self.homes.copy()
        for message, mutate in cases:
            with self.subTest(message=message):
                self.data, self.homes = deepcopy(original), owners.copy()
                mutate(self.data["households"][0], self.data, self.homes)
                with self.assertRaisesRegex(ValueError, message):
                    self.run_audit()

    def test_plot_renamed(self):
        self.homes.clear()
        self.data["households"][0]["home_binding"] = {"state":"awaiting_placement","plot_key":"p999"}
        with self.assertRaisesRegex(ValueError, "reservation"):
            self.run_audit()



if __name__ == "__main__":
    unittest.main()
