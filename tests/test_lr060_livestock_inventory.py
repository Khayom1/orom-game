"""Synthetic negative controls around the exact draft plan and pinned roster."""
import contextlib
import copy
import io
import json
from pathlib import Path
import sys
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/"tools"))
import check_lr060_livestock_inventory as gate


class Inventory(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.raw = (ROOT/gate.MANIFEST_PATH).read_bytes()
        cls.roster = (ROOT/gate.ROSTER_PATH).read_bytes()
        cls.doc = json.loads(cls.raw)

    def altered(self, edit, reason):
        doc = copy.deepcopy(self.doc)
        edit(doc)
        with self.assertRaisesRegex(gate.Rejected, reason):
            gate.validate(json.dumps(doc).encode(), self.roster)

    def group(self, doc, species):
        return next(g for h in doc["households"] for g in h["groups"] if g["species_id"]==species)

    def test_exact_inputs_are_plan_only(self):
        r = gate.validate(self.raw,self.roster)
        self.assertEqual(
            (r["status"],r["planned_households"],r["registry_home_links"],r["planned_enclosures"],
             r["functional_enclosures_verified"],r["planned_individuals"],r["owned_animals_activated_by_manifest"]),
            ("PLAN_VALID_ONLY",12,11,16,0,48,0),
        )
        self.assertEqual(r["unplaced_home_ids"],["household_p023"])
        self.assertEqual(r["planned_species_counts"],{"cattle":8,"cat":1,"chicken":20,
                         "dog":1,"domestic_duck":3,"goat":6,"sheep":9})

    def test_modified_roster_exact_byte_pin(self):
        with self.assertRaisesRegex(gate.Rejected,"unapproved roster bytes"):
            gate.validate(self.raw,self.roster+b"\n")

    def test_wrong_commit_in_manifest(self):
        self.altered(lambda x:x["roster"].update(commit="0"*40),"roster provenance")

    def test_duplicate_or_outside_household_identity(self):
        self.altered(lambda x:x["households"].__setitem__(1,x["households"][0]),"unknown or duplicate household")
        self.altered(lambda x:x["households"][1].update(household_id="household_p024"),"unknown or duplicate household")

    def test_invented_awaiting_home_or_cross_site(self):
        self.altered(lambda x:x["households"][-1]["home_binding"].update(
            state="existing_home",home_id="imaginary_plot"),"invented home binding")
        self.altered(lambda x:x["households"][0].update(site_id="chashmasor"),"site not from roster")

    def test_a_child_or_other_familys_adult_is_not_the_caretaker(self):
        self.altered(lambda x:x["households"][0].update(caretaker_id="family_01_n01"),"caretaker")
        self.altered(lambda x:x["households"][0].update(caretaker_id="shirin"),"caretaker")

    def test_spoofed_active_fields_and_built_pen_are_refused(self):
        self.altered(lambda x:x.update(active_count=48),"inventory fields")
        self.altered(lambda x:x.update(intent="spawn_all"),"runtime activation")
        self.altered(lambda x:self.group(x,"cattle")["shelter"].update(state="functional"),"misrepresented pen")

    def test_corrupted_species_scope_or_unreviewed_citation(self):
        self.altered(lambda x:x["species"].pop("house_sparrow"),"species scope")
        self.altered(lambda x:x["species"]["goat"].update(location_refs=["made_up"]),"unknown evidence")
        self.altered(lambda x:x["species"]["domestic_goose"].update(status="core_candidate"),"eligibility")

    def test_wild_visitor_cannot_be_allocated(self):
        self.altered(lambda x:self.group(x,"sheep").update(species_id="mallard"),"unapproved or wild")

    def test_wrong_shelter_or_overcapacity(self):
        self.altered(lambda x:self.group(x,"cattle")["shelter"].update(capacity=1),"overcapacity")
        self.altered(lambda x:self.group(x,"chicken")["shelter"].update(inside_m=[1,2]),"indoor capacity")
        self.altered(lambda x:self.group(x,"sheep")["shelter"].update(outside_m=[1,2]),"outdoor capacity")
        self.altered(lambda x:self.group(x,"chicken")["shelter"].update(separate_from_other_species=False),"isolation")

    def test_young_cannot_follow_own_foreign_or_male_actor(self):
        def foreign(x):
            a=self.group(x,"cattle")["animals"]
            a[1]["guardian_id"]=a[1]["id"]
        self.altered(foreign,"missing same-pen adult")
        self.altered(lambda x:self.group(x,"cattle")["animals"][0].update(sex="male"),"missing same-pen adult")
        self.altered(lambda x:self.group(x,"cattle")["animals"][1].update(life_stage="lamb"),"impossible age")

    def test_abnormal_brood_dependants_are_capped(self):
        def overcrowd(x):
            g=self.group(x,"chicken")
            g["animals"][2].update(life_stage="chick",sex="unspecified",guardian_id=g["animals"][0]["id"])
            g["animals"].append(dict(g["animals"][-1],id=g["id"]+"_06"))
        self.altered(overcrowd,"too many dependants")

    def test_same_species_group_needs_compatible_adults(self):
        def one_adult(x):
            animals=self.group(x,"goat")["animals"]
            animals[1].update(life_stage="kid",sex="unspecified",guardian_id=animals[0]["id"])
        self.altered(one_adult,"companionship shortfall")

    def test_duplicated_animals_or_shelters(self):
        self.altered(lambda x:self.group(x,"cattle")["animals"].__setitem__(1,
            self.group(x,"cattle")["animals"][0]),"duplicate/foreign animal ID")
        self.altered(lambda x:self.group(x,"goat")["shelter"].update(
            id=self.group(x,"sheep")["shelter"]["id"]),"duplicate/shared shelter")

    def test_cattle_variant_slots_have_no_repeat(self):
        def repeat(x):
            rows=[g for h in x["households"] for g in h["groups"] if g["species_id"]=="cattle"]
            rows[-1]["animals"][1]["appearance_slot"]=rows[0]["animals"][1]["appearance_slot"]
        self.altered(repeat,"duplicate/missing proposed cattle")

    def test_improper_feed_or_incomplete_water_is_invalid(self):
        self.altered(lambda x:self.group(x,"cattle")["care"].update(young_feed_separated=False),"young feed")
        self.altered(lambda x:self.group(x,"domestic_duck")["care"]["water"].update(
            locations=["shelter"]),"no independent clean water")
        self.altered(lambda x:self.group(x,"domestic_duck")["care"]["water"].update(
            kind="river_only"),"no independent clean water")

    def test_roaming_escape_or_omitted_return_is_refused(self):
        self.altered(lambda x:self.group(x,"goat")["range"].update(radius_m=90),"unsafe stated range")
        self.altered(lambda x:self.group(x,"goat")["range"].update(no_road_or_river_crossing=False),"unsafe stated range")
        self.altered(lambda x:x["daily_minutes"].__setitem__(5,[1020,"bounded_day_yard"]),"return or night closure")

    def test_direct_nonfinite_and_boolean_sizes(self):
        self.altered(lambda x:self.group(x,"goat")["shelter"].update(gate_width_m=float("nan")),"non-finite")
        self.altered(lambda x:self.group(x,"goat")["shelter"].update(capacity=True),"proposed capacity")

    def test_json_duplicate_keys_not_silently_overwritten(self):
        raw = self.raw.replace(b'"schema_version": 1,',b'"schema_version": 1, "schema_version": 1,',1)
        with self.assertRaisesRegex(gate.Rejected,"duplicate JSON key"):
            gate.validate(raw,self.roster)

    def test_strict_gate_deliberately_blocks(self):
        out,err=io.StringIO(),io.StringIO()
        with mock.patch.object(gate,"read_small",side_effect=[self.raw,self.roster]):
            with contextlib.redirect_stdout(out),contextlib.redirect_stderr(err):
                self.assertEqual(gate.main(["--require-functional"]),1)
        report=json.loads(out.getvalue())
        self.assertEqual(report["status"],"BLOCKED_FUNCTIONAL_EVIDENCE")
        self.assertEqual(report["functional_enclosures_verified"],0)
        self.assertEqual(report["owned_animals_activated_by_manifest"],0)
        self.assertEqual(err.getvalue(),"")


if __name__ == "__main__":
    unittest.main()
