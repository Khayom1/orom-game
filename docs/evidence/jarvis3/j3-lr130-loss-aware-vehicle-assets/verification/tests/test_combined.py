"""Changed claims from real measured control evidence are still rejected."""
from pathlib import Path
from copy import deepcopy
import sys
import unittest
HERE=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(HERE))
from build_evidence_bundle import build
from final_compatibility import (Held, PACK, check_animation,check_independent,check_physical,
                                 check_textures,load)

class Combined(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cases, cls.result=build(HERE.parent)
        cls.d=load(HERE.parent,cls.cases)

    def expect(self,c,func,*a):
        with self.assertRaises(Held) as h:
            func(*a)
        self.assertEqual(h.exception.code,c)

    def test_measured_scopes_stay_separate(self):
        self.assertEqual(self.result["gates"]["physical_suffix_only"]["difference_beyond_tolerance_count"],0)
        self.assertFalse(self.result["gates"]["physical_suffix_only"]["progressive_loader_part_of_physical_stage"])
        self.assertEqual(self.result["gates"]["texture_auxiliary_only"]["production_texture_savings_bytes"],0)
        self.assertEqual(self.result["gates"]["texture_auxiliary_only"]["auxiliary_exact_repeat_native_rows"],13)
        self.assertEqual(self.result["gates"]["texture_auxiliary_only"]["auxiliary_bptc_native_structural_only_rows"],2)
    def test_dishonest_transport_claim(self):
        q=deepcopy(self.d["independent"])
        q["claims"]["device_a35_measured"]=True
        self.expect("UNSUPPORTED_SCOPE_PROMOTION",check_independent,q,self.d["stats"])
        q["claims"]["device_a35_measured"]=False
        q["claims"]["full_runtime_ram_improvement"]=True
        self.expect("UNSUPPORTED_SCOPE_PROMOTION",check_independent,q,self.d["stats"])
    def test_refusing_physical_handoff_forgery_and_incomplete_controls(self):
        n=deepcopy(self.d["physical_stage"])
        n["stage_input_tree_for_physical_guard_sha256"]="a"*64
        self.expect("PHYSICAL_STAGE_MISMATCH",check_physical,self.d["physical"],n)
        y=deepcopy(self.d["physical"])
        del y["negative_controls"]["seat_pose"]
        self.expect("PHYSICAL_NEGATIVES_INCOMPLETE",check_physical,y,self.d["physical_stage"])
    def test_texture_and_animation_claim_guard(self):
        t=deepcopy(self.d["textures"])
        t["baseline_art"]["production_texture_savings_bytes"]=10
        tex=(self.d["texture_native"], self.d["texture_desktop_variance"], self.d["texture_software"])
        self.expect("TEXTURE_FIXTURE_OR_DEVICE_SCOPE",check_textures,t,*tex)
        fake=deepcopy(self.d["texture_software"])
        fake["actual_physical_gpu_measured"]=True
        self.expect("TEXTURE_SOFTWARE_SCOPE",check_textures,self.d["textures"],tex[0],tex[1],fake)
        rig=deepcopy(self.d["rig_rejects"])
        rig["production_primitive"]["morph_only"]["disposition"]="admitted"
        self.expect("SKIN_MORPH_SUPPORT_PROMOTION",check_animation,self.d["visual_sequence"],rig)

if __name__=="__main__":
    unittest.main()
