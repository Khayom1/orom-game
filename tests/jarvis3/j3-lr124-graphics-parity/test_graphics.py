"""Independent shader adapter, precision and authoritative custody tests."""
import copy
import math
import os
from pathlib import Path
import re
import struct
import unittest

import input_pins as ip
import shader_adapter as a
import software_parity as s


class PathAndInputs(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.payload,cls.pins=ip.source_set(Path(os.environ["OROM_GRAPHICS_PRODUCER_GIT"]))
        cls.stock=cls.payload["base"]["shaders/rural_stream.gdshader"].decode()
        cls.candidate=cls.payload["ripple"][ip.RIPPLE+"author/candidate/rural_stream_ring.fragment.txt"].decode()

    def test_selected_exact_reference_packets(self):
        c=ip.custody(self.payload,self.pins)
        self.assertEqual(sum(len(x) for x in self.payload.values()),24)
        self.assertEqual((c["synthetic_reported_frame_intervals"],c["physical_device_frames"]),(10521,0))
        self.assertFalse(c["physical_source_candidate_activated"])
        self.assertTrue(c["v11_frozen_24_physical_cases_with_zero_real_witnesses"])

    def test_refuse_artificial_real_device_override(self):
        p=copy.deepcopy(self.payload)
        key=ip.A35+"fixtures/synthetic-aba.json"
        p["a35"][key]=p["a35"][key].replace(b'"actual_device": null',b'"actual_device": "A35"')
        with self.assertRaisesRegex(ValueError,"synthetic witness identity"):
            ip.custody(p,self.pins)

    def test_refuse_false_physical_queue_activation(self):
        p=copy.deepcopy(self.payload)
        key=ip.PHYS+"author/handoff.NON_RUNNABLE.json"
        p["physical"][key]=p["physical"][key].replace(b'"candidate_activation": false',b'"candidate_activation": true')
        with self.assertRaisesRegex(ValueError,"physical custody"):
            ip.custody(p,self.pins)

    def test_verify_only_guard_changes_legal(self):
        original,revised,frag=a.parse(self.stock,self.candidate)
        self.assertEqual(revised,original.replace("\n","\n"+a.GUARD,1))
        full_v,full_f=a.program_sources(original,frag)
        change_v,change_f=a.program_sources(revised,frag)
        self.assertEqual(full_v,change_v)
        self.assertEqual(change_f.replace(a.GUARD.encode(),b"",1),full_f)
        self.assertIn(frag.encode(),full_f)
        self.assertIn(b"texture(bed_albedo,world_xz*.65)",full_f)

    def test_reject_visual_difference_beyond_guard(self):
        revised=self.candidate.replace("16.0","18.0",1)
        with self.assertRaisesRegex(ValueError,"more than guard"):
            a.parse(self.stock,revised)

    def test_reject_wrong_six_slot_uniform_defaults(self):
        with self.assertRaisesRegex(ValueError,"defaults"):
            a.parse(self.stock.replace("vec4(0,0,100,0);","vec4(0,0,99,1);",1),self.candidate)

    def test_fragment_domain_excludes_weather(self):
        _,_,f=a.parse(self.stock,self.candidate)
        self.assertNotRegex(f,re.compile(r"\b(rain_wetness|fog_density|discard)\b"))
        altered=self.stock.replace("ROUGHNESS=.4;","float fog = 0.3; ROUGHNESS=.4;")
        with self.assertRaisesRegex(ValueError,"fragment effects"):
            a.parse(altered,self.candidate)

    def test_all_points_trace_to_exact_source_layout(self):
        centres=a.scene_centres(self.payload["base"]["game/rural_layout.gd"].decode())
        cases=a.cases(centres)
        self.assertEqual(len(centres),20)
        self.assertEqual(len(cases),8)
        self.assertTrue(all(len(v[3])==6 for v in cases.values()))
        self.assertEqual(cases["cold_default_source"][3],[a.DEFAULT]*6)
        self.assertEqual(sum(x[3]>0 for x in cases["all_six_live_upper"][3]),6)
        self.assertEqual(sum(x[3]>0 for x in cases["mixed_live_near_bogiston"][3]),3)
        self.assertGreater(cases["seam_near_inland_clipped_sample"][0][1],5.)
        self.assertEqual(cases["age_rounds_to_six_live_power"][3][0][2],6.)

    def test_gating_before_float32_quantization(self):
        # Both ages become the same f32, but their CPU lifetime result is different.
        p=a.stock_upload(-140,735,math.nextafter(6.,0.),.7)
        q=a.stock_upload(-140,735,6.,.7)
        self.assertEqual(p[2],q[2])
        self.assertGreater(p[3],0.)
        self.assertEqual(q[3],0.)

    def test_finite_dimensions_and_strength_input(self):
        for v in ((0,100,float("nan"),0.2),(0,100,0,True),(0,5,1,.5),(0,2301,0,1),(1024,100,1,.5),(-1,15,-1,.4)):
            with self.subTest(v=v),self.assertRaises(ValueError):
                a.stock_upload(*v)

    def test_saturated_strength_not_age(self):
        self.assertEqual(a.stock_upload(0,100,.2,-1.)[3],0.)
        self.assertEqual(a.stock_upload(0,100,.2,3.)[3],1.)
        self.assertEqual(a.stock_upload(0,100,6.,3.)[3],0.)


class FloatingPointAdjudication(unittest.TestCase):
    @staticmethod
    def f(*args):
        return struct.pack("<"+"f"*len(args),*args)

    def test_raw_signed_zero_kept_separate(self):
        one=s.compare(self.f(+0.0,0.7),self.f(-0.0,0.7))
        self.assertEqual((one["different_bits"],one["different_real_values"],one["opposite_signed_zero_components"]),(1,0,1))
        s.admit_material_or_explain([], [one])

    def test_two_ulps_only_in_material_channels(self):
        origin=struct.pack("<I",0x3F000000)
        two_steps=struct.pack("<I",0x3F000002)
        out=s.compare(origin,two_steps)
        self.assertEqual(out["maximum_binary32_ulp_difference_excluding_zero_sign"],2)
        s.admit_material_or_explain([out],[])
        with self.assertRaisesRegex(RuntimeError,"raw envelope"):
            s.admit_material_or_explain([], [out])

    def test_three_ulps_and_nonfinite_rejected(self):
        over=s.compare(struct.pack("<I",0x3F000001),struct.pack("<I",0x3F000004))
        with self.assertRaisesRegex(RuntimeError,"envelope"):
            s.admit_material_or_explain([over],[])
        with self.assertRaisesRegex(ValueError,"nonfinite"):
            s.compare(self.f(float("nan")),self.f(0.0))

    def test_malformed_float_readback_refused(self):
        with self.assertRaisesRegex(ValueError,"invalid float capture"):
            s.compare(b"abcd",b"abc")

    def test_rgb8_conversion_not_float_assertion(self):
        x=self.f(0.1,0.2,0.3,0.4)
        y=self.f(0.10000001,0.2,0.3,0.4)
        self.assertEqual(s.rgb8_metrics(x,y,True)["converted_rgb8_pixels_differing"],0)
        self.assertEqual(s.compare(x,y)["different_real_values"],1)


if __name__=="__main__":
    unittest.main()
