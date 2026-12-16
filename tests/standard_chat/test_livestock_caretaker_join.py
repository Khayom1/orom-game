#!/usr/bin/env python3
"""SC-001 regression tests: small independent fixtures; optional pinned real replay."""
from contextlib import redirect_stderr, redirect_stdout
import copy
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

TOP = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(TOP / "tools/standard_chat"))
import check_livestock_caretaker_join as join

EXACT = os.environ.get("OROM_SC001_EXACT_FIXTURES")
REFERENCE_PATHS = {
    "composition": "check_population_composition.py",
    "roster": "check_population_roster.py",
    "lr068": "check_lr068_property.py",
    "lr060": "check_lr060_livestock_inventory.py",
}
CASE_FAMILY = "household_p023"
CASE_CARE = "p023_n01"
CASE_GROUP = "lr060_household_p023_sheep"
STABLE_OTHER = "family_01"
POOL_GROUP = "lr060_family_01_sheep"


def installed(name):
    if EXACT:
        return Path(EXACT) / REFERENCE_PATHS[name]
    if name == "composition":
        return TOP / "tools/standard_chat" / REFERENCE_PATHS[name]
    if name == "roster":
        return TOP / "tools" / REFERENCE_PATHS[name]
    raise RuntimeError("The separate historical validators are only required for exact fixture replay.")


def member(pid, role, routine, age, stage, name):
    return {"id": pid, "name": name, "age_years": age, "life_stage": stage,
            "day_role": role, "routine": routine}


def hh(id, site, home, member_rows):
    return {"id": id, "site_id": site, "home_binding": home, "members": member_rows, "family_edges": []}


def property_row(r, groups):
    old = r["home_binding"]
    field = ({"state":"awaiting_placement","planned_plot_key":old["plot_key"]} if "plot_key" in old else
             {"state":"source_bound_legacy","id":old["home_id"]})
    return {
        "household_id": r["id"], "site_id": r["site_id"], "home": field,
        "vehicles": {"claims":[]},
        "livestock": {
            "state": "proposed_side_review_only" if groups else "no_candidate_in_pinned_plan",
            "verified_ownership_ids": [], "planned_groups": copy.deepcopy(groups),
        },
    }


def group(gid, name):
    return {"plan_group_id": gid, "planned_shelter_id":gid+"_shelter",
            "species_id":name, "planned_counts_by_age":{"adult":2,"lamb":1}}


class JoinRules(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.validators = join.Validators(
            join.pinned_helper("composition", installed("composition")),
            join.pinned_helper("roster", installed("roster")), None, None,
        )

    def setUp(self):
        schedules = {
            "garden": [[0,"rest","home"],[400,"family","home"],[500,"garden","home_yard"],
                       [900,"visit","community"],[1170,"rest","home"]],
            "paid_early": [[0,"rest","home"],[360,"family","home"],[450,"work","workplace"],
                           [975,"visit","community"],[1200,"rest","home"]],
        }
        p = hh(CASE_FAMILY,"bogiston",{"state":"awaiting_placement","plot_key":"p023"},
               [member(CASE_CARE,"gardening","garden",67,"elder","Заррина"),
                member("p023_n02","gardening","garden",42,"adult","Назира")])
        other = hh(STABLE_OTHER,"sarband",{"state":"existing_home","home_id":"home_01"},
                   [member("navruz","orchard_work","paid_early",37,"adult","Наврӯз")])
        previous = {"schema_version":1,"population_id":"orom_rural_roster",
                    "routine_templates":schedules,"households":[p,other]}
        self.prop = {"schema":1,"scope":"review_index_only_not_runtime",
                     "evidence_pins":{"roster":{"path":"assets/population/roster.v1.json","blob":join.PREVIOUS_BLOB}},
                     "households":[property_row(p,[group(CASE_GROUP,"sheep")]),
                                   property_row(other,[group(POOL_GROUP,"sheep")])]}
        proj = {CASE_FAMILY:[group(CASE_GROUP,"sheep")], STABLE_OTHER:[group(POOL_GROUP,"sheep")]}
        inventory = {"households":[{"household_id":CASE_FAMILY,"site_id":"bogiston","caretaker_id":CASE_CARE},
                                   {"household_id":STABLE_OTHER,"site_id":"sarband","caretaker_id":"navruz"}],
                     "daily_minutes":[[360,"feed_and_water_check"],[720,"shade_and_water_check"],
                                      [1060,"feed_and_water_check"]]}
        self.historical = join.Historical(previous, inventory, proj, {"synthetic_historical_projection_only":True}, 6)
        self.candidate = copy.deepcopy(previous)

    def report(self, prior_blob=None):
        return join.joined_view(self.validators, self.historical, self.candidate, self.prop,
                                prior_blob or join.PREVIOUS_BLOB, join.PROPERTY_BLOB)

    def family(self):
        return self.candidate["households"][0]

    def group(self):
        return self.prop["households"][0]["livestock"]["planned_groups"][0]

    def person(self):
        return self.family()["members"][0]

    def note(self, code, field="livestock_join_findings"):
        rows = [r for r in self.report()[field] if r["code"] == code]
        self.assertEqual(len(rows), 1, rows)
        return rows[0]

    def piece(self):
        return next(r for r in self.report()["planned_household_rows"] if r["household_id"] == CASE_FAMILY)

    def test_pending_source_consistency_is_not_a_livestock_or_home_right(self):
        report = self.report()
        self.assertTrue(report["source_consistent_for_these_exact_inputs_only"])
        self.assertEqual(report["counts"]["planned_groups_property_match"],2)
        p = self.piece()
        self.assertEqual(p["home_reference_status"],"matched_pending_plot_only")
        self.assertEqual(p["candidate_caretaker"]["id"],CASE_CARE)
        self.assertFalse(p["home_activation_permitted"])
        self.assertFalse(report["permit_property_repin"])
        self.assertFalse(report["runtime_verified"])
        self.assertFalse(report["ownership_granted"])

    def test_new_house_is_observed_but_not_re_stamped_onto_old_sheep_plan(self):
        self.family()["home_binding"]={"state":"existing_home","home_id":"bog_infill_03"}
        report = self.report(join.CANDIDATE_BLOB)
        codes = {v["code"] for v in report["inherited_composition"]["findings"]}
        self.assertTrue({"PROPERTY_ROSTER_PIN_MISMATCH","HOME_BINDING_DRIFT"} <= codes)
        self.assertEqual(self.note("CANDIDATE_LIVESTOCK_HOME_BINDING_HELD")["expected"],["plot","p023"])
        p = self.piece()
        self.assertEqual(p["candidate_home"],["home","bog_infill_03"])
        self.assertEqual(p["property_home"],["plot","p023"])
        self.assertEqual(p["home_reference_status"],"held_home_or_property_binding_drift")
        self.assertFalse(p["care_work_granted"])

    def test_no_alias_for_a_missing_historical_family(self):
        # Same caretaker spelling/id sits below a replacement family. Never
        # alter the historical family key or consult the alternate row.
        self.family()["id"]="household_proxy_023"
        self.note("CANDIDATE_LIVESTOCK_HOUSEHOLD_UNRESOLVED")
        p=self.piece()
        self.assertIsNone(p["candidate_home"])
        self.assertIsNone(p["candidate_caretaker"])

    def test_no_same_name_fallback_for_missing_stable_caretaker_id(self):
        self.person()["id"]="p023_forged_same_name"
        self.note("CANDIDATE_CARETAKER_ID_UNRESOLVED")
        self.assertIsNone(self.piece()["candidate_caretaker"])

    def test_exact_caretaker_id_under_another_household_is_rejected(self):
        moved=self.family()["members"].pop(0)
        self.candidate["households"][1]["members"].append(moved)
        self.assertEqual(self.note("CANDIDATE_CARETAKER_HOUSEHOLD_MISMATCH")["observed_household_id"],STABLE_OTHER)
        self.assertIsNone(self.piece()["candidate_caretaker"])

    def test_site_change_is_not_a_caretaker_authorization(self):
        self.family()["site_id"]="sarband"
        self.note("CANDIDATE_LIVESTOCK_SITE_MISMATCH")
        self.assertIsNone(self.piece()["candidate_caretaker"])

    def test_duplicate_caretaker_across_candidate_families_stops_join(self):
        self.candidate["households"][1]["members"].append(copy.deepcopy(self.person()))
        with self.assertRaisesRegex(ValueError,"ambiguous resident identity"):
            self.report()

    def test_duplicate_candidate_household_stops_join(self):
        self.candidate["households"].append(copy.deepcopy(self.family()))
        with self.assertRaisesRegex(ValueError,"duplicate id"):
            self.report()

    def test_minor_and_age_stage_lies_refused(self):
        for age, stage in ((17,"adult"),(17,"adolescent"),(66,"adult")):
            with self.subTest(age=age,stage=stage):
                self.person().update(age_years=age,life_stage=stage)
                self.note("CANDIDATE_CARETAKER_AGE_OR_STAGE_MISMATCH")
                self.assertIsNone(self.piece()["candidate_caretaker"])

    def test_bool_fraction_and_out_of_range_age_refused(self):
        for value in (True, 65.1, 106, "67", None):
            with self.subTest(value=value):
                self.person()["age_years"]=value
                self.note("CANDIDATE_CARETAKER_AGE_INVALID")

    def test_unknown_role_and_disallowed_school_role_refused(self):
        for role in ("shepherd_invented","study",30,None):
            with self.subTest(role=role):
                self.person()["day_role"]=role
                self.note("CANDIDATE_CARETAKER_ROLE_UNRESOLVED")

    def test_unknown_schedule_never_synthesizes_a_caretaker_shift(self):
        self.person()["routine"]="invented_schedule_slot"
        self.note("CANDIDATE_CARETAKER_ROUTINE_UNRESOLVED")
        self.assertEqual(self.piece()["symbolic_care_time_comparison"],[])

    def test_invalid_readback_slots_and_duplicate_minute_are_refused(self):
        routine = self.candidate["routine_templates"]["garden"]
        for changed in ([[0,"rest","home"],[0,"family","home"],[1170,"rest","home"]],
                        [[0,"rest","home"],[400,"feed","pen"],[1170,"rest","home"]],
                        [[0,"rest","home"],[1440,"rest","home"]]):
            with self.subTest(changed=changed):
                self.candidate["routine_templates"]["garden"]=changed
                self.note("CANDIDATE_CARETAKER_ROUTINE_INVALID")
        self.candidate["routine_templates"]["garden"]=routine

    def test_valid_routine_of_wrong_role_refused(self):
        self.person()["routine"]="paid_early"
        self.note("CANDIDATE_CARETAKER_ROLE_ROUTINE_MISMATCH")

    def test_numerical_age_drift_with_valid_metadata_still_holds(self):
        self.person()["age_years"]=68
        changed=self.note("CANDIDATE_CARETAKER_METADATA_OR_TIMETABLE_DRIFT")
        self.assertEqual((changed["previous"]["age_years"],changed["observed"]["age_years"]),(67,68))
        self.assertFalse(self.report()["source_consistent_for_these_exact_inputs_only"])

    def test_selected_role_routine_times_are_half_open_symbolic_not_a_grant(self):
        w=self.piece()["symbolic_care_time_comparison"]
        self.assertEqual([q["relation"] for q in w],
                         ["rest_not_care_authority","home_label_only_not_a_care_assignment","away_symbolically"])
        self.assertEqual(join._local_care_window(900,"feed_and_water_check",
                         self.candidate["routine_templates"]["garden"])["roster_activity"],"visit")
        self.assertFalse(self.report()["care_windows_are_assignments_or_simulation"])

    def test_changed_valid_routine_schedule_preserves_drift(self):
        self.candidate["routine_templates"]["garden"][2][0]=490
        self.note("CANDIDATE_CARETAKER_METADATA_OR_TIMETABLE_DRIFT")

    def test_property_species_shelter_count_type_and_case_alias_refuse(self):
        normal=copy.deepcopy(self.group())
        for key, value in (("species_id","goat"),("planned_shelter_id",CASE_GROUP+"_new_pen"),
                           ("planned_counts_by_age",{"adult":2,"lamb":True}),
                           ("planned_counts_by_age",{"adult":2,"Lamb":1}),
                           ("planned_counts_by_age",{"adult":2,"lamb":2})):
            with self.subTest(key=key,value=value):
                self.group().update(normal)
                self.group()[key]=value
                self.assertIn(key,self.note("PROPERTY_LIVESTOCK_GROUP_CONTENT_MISMATCH")["fields"])
                self.assertFalse(self.piece()["plan_groups"][0]["property_group_matches"])

    def test_property_group_removed_is_not_replaced_by_species_matching(self):
        self.prop["households"][0]["livestock"]["planned_groups"].clear()
        self.assertEqual(self.note("PROPERTY_LIVESTOCK_GROUP_MISSING")["plan_group_id"],CASE_GROUP)

    def test_equal_property_group_duplicate_even_under_other_family_is_refused(self):
        self.prop["households"][1]["livestock"]["planned_groups"].append(copy.deepcopy(self.group()))
        self.assertEqual(self.note("PROPERTY_LIVESTOCK_GROUP_DUPLICATE")["occurrence_household_ids"],[STABLE_OTHER,CASE_FAMILY])
        self.assertFalse(self.piece()["plan_groups"][0]["property_group_matches"])

    def test_property_group_rebound_under_other_family_held(self):
        swapped=self.prop["households"][0]["livestock"]["planned_groups"].pop()
        self.prop["households"][1]["livestock"]["planned_groups"].append(swapped)
        self.assertEqual(self.note("PROPERTY_LIVESTOCK_GROUP_HOUSEHOLD_MISMATCH")["observed_household_id"],STABLE_OTHER)

    def test_unknown_property_group_with_borrowed_species_not_trusted(self):
        self.group()["plan_group_id"]="another_authored_sheep_group"
        self.note("PROPERTY_LIVESTOCK_GROUP_UNKNOWN")
        self.note("PROPERTY_LIVESTOCK_GROUP_MISSING")

    def test_property_grant_even_one_id_does_not_join_or_activate(self):
        self.prop["households"][0]["livestock"]["verified_ownership_ids"].append("p023_new_animal")
        self.note("PROPERTY_LIVESTOCK_OWNERSHIP_UNSUPPORTED")
        self.assertFalse(self.piece()["plan_groups"][0]["property_group_matches"])
        self.assertFalse(self.report()["ownership_granted"])

    def test_property_live_state_cannot_print_promoted_group(self):
        self.prop["households"][0]["livestock"]["state"]="spawn_enabled"
        self.note("PROPERTY_LIVESTOCK_STATE_MISMATCH")
        self.assertFalse(self.piece()["plan_groups"][0]["property_group_matches"])
        self.assertFalse(self.report()["permit_native_placement"])

    def test_malformed_dup_and_nonfinite_json_rejected_by_existing_decoder(self):
        for raw in (b'{"households":[],"households":[]}', b'{"x":Infinity}'):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                join.decode(raw,self.validators.composition)

    def test_unpinned_python_is_not_executed(self):
        with tempfile.TemporaryDirectory(prefix="orom-sc001-helper-test-",dir="/tmp") as d:
            f=Path(d)/"changed.py"
            f.write_bytes(b'raise RuntimeError("must not execute")\n')
            with self.assertRaisesRegex(ValueError,"unverified helper"):
                join.pinned_helper("roster",f)


@unittest.skipUnless(EXACT, "set OROM_SC001_EXACT_FIXTURES for unchanged historical replay")
class ImmutableInputs(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.root=Path(EXACT)
        cls.v=join.Validators.from_paths(**{k:installed(k) for k in REFERENCE_PATHS})
        cls.old=(cls.root/"previous.json").read_bytes()
        cls.cur=(cls.root/"candidate.json").read_bytes()
        cls.prop=(cls.root/"property.json").read_bytes()
        cls.plan=(cls.root/"inventory.json").read_bytes()

    def test_baseline_older_property_group_authority_never_restamped(self):
        prior=join.run_exact(self.v,self.old,self.old,self.prop,self.plan)
        self.assertTrue(prior["source_consistent_for_these_exact_inputs_only"])
        self.assertEqual(prior["counts"]["planned_groups_property_match"],16)
        self.assertEqual(prior["counts"]["historical_planned_animals"],48)
        self.assertEqual(prior["counts"]["unresolved_candidate_caretaker_records"],0)
        self.assertFalse(prior["permit_property_repin"])

    def test_current_real_p023_caretaker_exists_and_metadata_verified_but_plot_is_held(self):
        cur=join.run_exact(self.v,self.old,self.cur,self.prop,self.plan)
        rows={r["household_id"]:r for r in cur["planned_household_rows"]}
        p=rows[CASE_FAMILY]
        self.assertEqual(p["candidate_caretaker"],{
            "id":CASE_CARE,"household_id":CASE_FAMILY,"age_years":67,"life_stage":"elder",
            "day_role":"gardening","routine":"garden"})
        self.assertEqual(p["candidate_home"],["home","bog_infill_03"])
        self.assertEqual(p["property_home"],["plot","p023"])
        self.assertFalse(p["home_activation_permitted"])
        self.assertEqual(cur["counts"]["stable_candidate_caretaker_records_observed"],12)
        self.assertEqual([cur["counts"][k] for k in ("symbolic_care_windows_checked","symbolic_care_windows_away",
                         "symbolic_care_windows_rest")],[36,21,7])
        self.assertFalse(cur["source_consistent_for_these_exact_inputs_only"])
        self.assertEqual({v["code"] for v in cur["inherited_composition"]["findings"]},
                         {"PROPERTY_ROSTER_PIN_MISMATCH","HOME_BINDING_DRIFT"})

    def test_unpinned_exact_files_refuse_no_fixture_or_profile_rewrite(self):
        for keyword,value in (("previous_raw",self.old+b" "),("candidate_raw",self.cur+b" "),
                              ("prop_raw",self.prop+b" "),("inventory_raw",self.plan+b" ")):
            with self.subTest(keyword=keyword):
                data={"previous_raw":self.old,"candidate_raw":self.cur,"prop_raw":self.prop,
                      "inventory_raw":self.plan}
                data[keyword]=value
                with self.assertRaises(ValueError):
                    join.run_exact(self.v,**data)
        self.assertEqual(self.prop,(self.root/"property.json").read_bytes())

    def test_cli_outcome_is_zero_two_one_without_rewrite(self):
        def call(candidate, inventory="inventory.json"):
            a=[("--previous-roster","previous.json"),("--candidate-roster",candidate),("--property-index","property.json"),
               ("--livestock-inventory",inventory),("--composition-validator","check_population_composition.py"),
               ("--roster-validator","check_population_roster.py"),("--lr068-validator","check_lr068_property.py"),
               ("--lr060-validator","check_lr060_livestock_inventory.py")]
            argv=[x for k,v in a for x in (k,str(self.root/v))]
            out,err=io.StringIO(),io.StringIO()
            with redirect_stdout(out),redirect_stderr(err):
                status=join.main(argv)
            return status,out.getvalue(),err.getvalue()
        old,raw,err=call("previous.json")
        self.assertEqual((old,err),(0,""))
        self.assertTrue(json.loads(raw)["source_consistent_for_these_exact_inputs_only"])
        cur,raw,err=call("candidate.json")
        self.assertEqual((cur,err),(2,""))
        self.assertFalse(json.loads(raw)["source_consistent_for_these_exact_inputs_only"])
        refused,raw,err=call("candidate.json","missing-inventory.json")
        self.assertEqual((refused,raw),(1,""))
        self.assertTrue(err.startswith("REFUSED:"))
