"""Synthetic mutation controls for SC-001; exact repository inputs are tested separately."""
import copy
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from contextlib import redirect_stdout, redirect_stderr

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools" / "standard_chat"))
import check_population_composition as gate

A = "a" * 40
B = "b" * 40
C = "c" * 40


def fixture():
    roster = {"schema_version": 1, "population_id": "orom_rural_roster",
              "routine_templates": {"routine": [[0, "rest", "home"]]},
              "households": [
                  {"id": "h1", "site_id": "site", "home_binding": {"state": "existing_home", "home_id": "home1"},
                   "members": [{"id": "p1", "age_years": 30, "routine": "routine"}], "family_edges": []},
                  {"id": "h2", "site_id": "site", "home_binding": {"state": "awaiting_placement", "plot_key": "plot2"},
                   "members": [{"id": "p2", "age_years": 6, "routine": "routine"}], "family_edges": []}]}
    prop = {"schema": 1, "scope": "review_index_only_not_runtime",
            "evidence_pins": {"roster": {"path": "assets/population/roster.v1.json", "blob": A}},
            "households": [
                {"household_id": "h1", "site_id": "site", "home": {"state": "source_bound_legacy", "id": "home1"},
                 "vehicles": {"claims": [{"id": "v1", "owner_resident_id": "p1", "home_id": "home1"}]},
                 "livestock": {"planned_groups": []}},
                {"household_id": "h2", "site_id": "site", "home": {"state": "awaiting_placement", "planned_plot_key": "plot2"},
                 "vehicles": {"claims": []}, "livestock": {"planned_groups": [{"plan_group_id": "g2"}]}}]}
    return roster, copy.deepcopy(roster), prop


class CompositionTests(unittest.TestCase):
    def setUp(self):
        self.old, self.new, self.prop = fixture()

    def run_gate(self, candidate=A):
        return gate.audit(self.old, self.new, self.prop, A, candidate, C)

    def codes(self, candidate=A):
        return {row["code"] for row in self.run_gate(candidate)["findings"]}

    def test_exact_pin_compatible_without_runtime_claim(self):
        report = self.run_gate()
        self.assertTrue(report["composition_compatible"])
        self.assertFalse(report["runtime_verified"])
        self.assertFalse(report["ownership_granted"])
        self.assertEqual(report["counts"]["candidate_residents"], 2)

    def test_pin_only_change_is_not_compatible(self):
        self.assertEqual(self.codes(B), {"PROPERTY_ROSTER_PIN_MISMATCH"})

    def test_plot_to_home_reports_affected_group(self):
        self.new["households"][1]["home_binding"] = {"state": "existing_home", "home_id": "home2"}
        report = self.run_gate(B)
        self.assertFalse(report["composition_compatible"])
        drift = report["findings"][1]
        self.assertEqual(drift["code"], "HOME_BINDING_DRIFT")
        self.assertEqual(drift["affected_planned_groups"], ["g2"])

    def test_changed_home_invalidates_vehicle_join(self):
        self.new["households"][0]["home_binding"]["home_id"] = "other"
        self.assertIn("VEHICLE_OWNER_HOME_DRIFT", self.codes(B))

    def test_foreign_vehicle_owner(self):
        self.prop["households"][0]["vehicles"]["claims"][0]["owner_resident_id"] = "p2"
        self.assertIn("VEHICLE_OWNER_HOME_DRIFT", self.codes())

    def test_pinned_property_inconsistent(self):
        self.prop["households"][0]["home"]["id"] = "other"
        self.assertIn("PINNED_PROPERTY_HOME_MISMATCH", self.codes())

    def test_missing_household(self):
        self.new["households"].pop()
        self.assertIn("HOUSEHOLD_COVERAGE_DRIFT", self.codes(B))

    def test_extra_property_household(self):
        extra = copy.deepcopy(self.prop["households"][0])
        extra["household_id"] = "extra"
        self.prop["households"].append(extra)
        self.assertIn("HOUSEHOLD_COVERAGE_DRIFT", self.codes())

    def test_age_record_drift(self):
        self.new["households"][0]["members"][0]["age_years"] += 1
        self.assertIn("RESIDENT_RECORD_DRIFT", self.codes(B))

    def test_member_routine_drift(self):
        self.new["households"][0]["members"][0]["routine"] = "different"
        self.assertIn("RESIDENT_RECORD_DRIFT", self.codes(B))

    def test_template_drift(self):
        self.new["routine_templates"]["routine"][0][0] = 1
        self.assertIn("ROUTINE_TEMPLATE_DRIFT", self.codes(B))

    def test_family_edge_drift(self):
        self.new["households"][0]["family_edges"] = [["guardian_of", "p1", "p2"]]
        self.assertIn("FAMILY_EDGE_DRIFT", self.codes(B))

    def test_site_drift(self):
        self.new["households"][0]["site_id"] = "other"
        self.assertIn("SITE_DRIFT", self.codes(B))

    def test_duplicate_resident_refused(self):
        self.new["households"][1]["members"][0]["id"] = "p1"
        with self.assertRaisesRegex(ValueError, "ambiguous resident"):
            self.run_gate()

    def test_duplicate_household_refused(self):
        self.new["households"][1]["id"] = "h1"
        with self.assertRaisesRegex(ValueError, "duplicate"):
            self.run_gate()

    def test_wrong_previous_pin_refused(self):
        self.prop["evidence_pins"]["roster"]["blob"] = B
        with self.assertRaisesRegex(ValueError, "pinned source"):
            self.run_gate()

    def test_unknown_home_state_refused(self):
        self.new["households"][0]["home_binding"]["state"] = "unknown"
        with self.assertRaisesRegex(ValueError, "unknown home state"):
            self.run_gate()

    def test_ambiguous_home_refused(self):
        self.new["households"][0]["home_binding"]["plot_key"] = "plot1"
        with self.assertRaisesRegex(ValueError, "ambiguous home"):
            self.run_gate()

    def test_invalid_claims_container_refused(self):
        self.prop["households"][1]["vehicles"]["claims"] = {}
        with self.assertRaisesRegex(ValueError, "vehicle claims"):
            self.run_gate()

    def test_empty_collection_refused(self):
        self.new["households"] = []
        with self.assertRaisesRegex(ValueError, "collection"):
            self.run_gate()

    def test_load_duplicate_key_nonfinite_and_oversize(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "input.json"
            for raw in (b'{"id":1,"id":2}', b'{"id":NaN}', b' ' * (gate.LIMIT + 1), b''):
                with self.subTest(raw=raw[:30]):
                    path.write_bytes(raw)
                    with self.assertRaises(ValueError):
                        gate.load(path)

    def test_cli_0_2_1_and_no_input_mutation(self):
        with tempfile.TemporaryDirectory() as tmp:
            paths = [Path(tmp) / f"{n}.json" for n in range(3)]
            paths[0].write_text(json.dumps(self.old), encoding="utf-8")
            paths[1].write_bytes(paths[0].read_bytes())
            self.prop["evidence_pins"]["roster"]["blob"] = gate.blob(paths[0].read_bytes())
            paths[2].write_text(json.dumps(self.prop), encoding="utf-8")
            args = ["--previous-roster", str(paths[0]), "--candidate-roster", str(paths[1]),
                    "--property-index", str(paths[2])]
            before = [p.read_bytes() for p in paths]
            with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
                self.assertEqual(gate.main(args), 0)
                self.assertEqual([p.read_bytes() for p in paths], before)
                self.assertEqual(gate.main(args + ["--expect-candidate-blob", B]), 1)
                self.new["households"][1]["home_binding"] = {"state": "existing_home", "home_id": "home2"}
                paths[1].write_text(json.dumps(self.new), encoding="utf-8")
                self.assertEqual(gate.main(args), 2)


if __name__ == "__main__":
    unittest.main()
