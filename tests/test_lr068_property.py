#!/usr/bin/env python3
"""Exercise LR-068 authority joins and fail-closed review/promotion limits."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
MOD=importlib.util.spec_from_file_location("orom_property",ROOT/"tools/check_lr068_property.py")
CHECK=importlib.util.module_from_spec(MOD)
MOD.loader.exec_module(CHECK)


class PropertyAuthority(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        directory=os.environ.get("LR068_EVIDENCE_DIR")
        cls.directory=Path(directory) if directory else None
        cls.sources=CHECK.read_evidence(ROOT,cls.directory)
        cls.expected=CHECK.project_index(cls.sources)
        cls.index=CHECK.json_text(CHECK.INDEX.read_text(encoding="utf-8"))

    def test_exact_projected_index_and_totals(self):
        CHECK.validate_index(self.index,self.expected)
        self.assertEqual(self.index["stats"],{
            "awaiting_home":29,"beach_shared":1,"candidate_livestock_households":12,
            "community_pool":17,"households":40,"known_private_rides":3,"planned_livestock_animals":48,
            "source_bound_homes":11,"verified_land_parcels":0,"verified_lr060_owned_animals":0,
        })

    def row(self, data, key):
        return next(r for r in data["households"] if r["household_id"]==key)

    def test_exact_old_and_pilot_home_ready_meaning(self):
        expected=self.expected
        self.assertEqual(self.row(expected,"family_01")["home"],{"state":"source_bound_legacy","id":"home_01"})
        self.assertEqual(self.row(expected,"household_p021")["home"],
                         {"state":"source_bound_bogiston_review_pilot","id":"bog_infill_01"})
        self.assertEqual(self.row(expected,"household_p022")["home"],
                         {"state":"source_bound_bogiston_review_pilot","id":"bog_infill_02"})
        self.assertEqual(self.row(expected,"household_p023")["home"],
                         {"state":"awaiting_placement","planned_plot_key":"p023"})

    def test_only_exact_private_owners(self):
        found={r["household_id"]:r["vehicles"]["claims"][0] for r in self.expected["households"] if r["vehicles"]["claims"]}
        self.assertEqual(found,{
            "family_01":{"id":"family_01_car","owner_resident_id":"navruz","home_id":"home_01"},
            "family_03":{"id":"family_03_car","owner_resident_id":"bahrom","home_id":"home_03"},
            "bog_family_03":{"id":"bogiston_pickup","owner_resident_id":"bog_aziz","home_id":"bog_home_03"},
        })

    def test_shared_claims_cannot_be_attached(self):
        for bad_id in ["beach","pool_sarband_01","unknown_hired_fleet"]:
            variant=copy.deepcopy(self.index)
            self.row(variant,"family_01")["vehicles"]["claims"][0]["id"]=bad_id
            with self.subTest(bad_id=bad_id),self.assertRaises(CHECK.GateError):
                CHECK.validate_index(variant,self.expected)

    def test_wrong_actor_home_pair_fails_source_join(self):
        variant=dict(self.sources)
        variant["fleet_main"]=variant["fleet_main"].replace(
            '"owner":"bog_aziz","home":"bog_home_03"','"owner":"navruz","home":"bog_home_03"',1)
        with self.assertRaisesRegex(CHECK.GateError,"owner/home mismatch"):
            CHECK.project_index(variant)

    def test_duplicate_fleet_source_conflict_detected(self):
        variant=dict(self.sources)
        variant["fleet_main"]=variant["fleet_main"].replace('"id":"bogiston_pickup"','"id":"family_01_car"',1)
        with self.assertRaisesRegex(CHECK.GateError,"vehicle conflict"):
            CHECK.project_index(variant)

    def test_p023_cannot_be_promoted_by_review_json(self):
        variant=copy.deepcopy(self.index)
        self.row(variant,"household_p023")["home"]={"state":"source_bound_bogiston_review_pilot","id":"bog_infill_03"}
        with self.assertRaises(CHECK.GateError):
            CHECK.validate_index(variant,self.expected)

    def test_world_site_mismatch_is_rejected_before_properties(self):
        variant=dict(self.sources)
        variant["infill"]=variant["infill"].replace('"site":"bogiston","household":"household_p021"',
                                                  '"site":"chashmasor","household":"household_p021"',1)
        with self.assertRaisesRegex(CHECK.GateError,"site/household mismatch"):
            CHECK.project_index(variant)

    def test_duplicate_review_household_or_home_rejected(self):
        variant=copy.deepcopy(self.index)
        variant["households"].append(variant["households"][0])
        with self.assertRaises(CHECK.GateError):
            CHECK.validate_index(variant,self.expected)
        variant=copy.deepcopy(self.index)
        self.row(variant,"family_02")["home"]=self.row(variant,"family_01")["home"]
        with self.assertRaises(CHECK.GateError):
            CHECK.validate_index(variant,self.expected)

    def test_duplicate_roster_identity_rejected(self):
        variant=dict(self.sources)
        roster=json.loads(variant["roster"])
        roster["households"][1]["members"][0]["id"]=roster["households"][0]["members"][0]["id"]
        variant["roster"]=json.dumps(roster)
        with self.assertRaisesRegex(CHECK.GateError,"duplicate resident identity"):
            CHECK.project_index(variant)

    def test_no_authority_for_parcel_or_livestock_activation(self):
        bad_states=[
            ("land",{"state":"owned","parcel_ids":["fictional_orchard"]}),
            ("livestock",{"state":"verified","verified_ownership_ids":["lr060_family_01_sheep_01"]}),
            ("other_resources",{"state":"owned","ids":["fictional_equipment"]}),
        ]
        for key,value in bad_states:
            variant=copy.deepcopy(self.index)
            self.row(variant,"family_01")[key]=value
            with self.subTest(key=key),self.assertRaises(CHECK.GateError):
                CHECK.validate_index(variant,self.expected)

    def test_livestock_built_cannot_be_claimed_via_source_mismatch(self):
        variant=dict(self.sources)
        plan=json.loads(variant["livestock"])
        plan["households"][0]["groups"][0]["shelter"]["state"]="built"
        with self.assertRaisesRegex(CHECK.GateError,"unproven shelter"):
            CHECK.project_index({**variant,"livestock":json.dumps(plan)})

    def test_input_authority_and_duplicate_json_keys(self):
        CHECK.decode_pin("roster",self.sources["roster"].encode())
        with self.assertRaisesRegex(CHECK.GateError,"immutable evidence mismatch"):
            CHECK.decode_pin("roster",self.sources["roster"].encode()+b" ")
        with self.assertRaisesRegex(CHECK.GateError,"duplicate JSON key"):
            CHECK.json_text('{"state":"checked","state":"owner"}')
        with self.assertRaisesRegex(CHECK.GateError,"invalid JSON number"):
            CHECK.json_text('{"area":NaN}')

    def test_exact_review_pass_and_playable_gate_refuses(self):
        args=["--index",str(CHECK.INDEX)]
        if self.directory:args+=["--evidence-dir",str(self.directory)]
        self.assertEqual(CHECK.run(args),0)
        self.assertEqual(CHECK.run(args+["--require-playable"]),3)
        variant=copy.deepcopy(self.index)
        variant["promotion"]["ready"]=True
        with self.assertRaises(CHECK.GateError):
            CHECK.validate_index(variant,self.expected)


if __name__=="__main__":
    unittest.main()
