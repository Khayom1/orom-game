import copy
from dataclasses import FrozenInstanceError
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCOPE = "j3-119-traction-freshness"
ROOT = Path(__file__).resolve().parents[3]
MODULE = ROOT/"prototypes"/"jarvis3"/SCOPE/"traction_freshness.py"
FIXTURE = ROOT/"docs"/"evidence"/"jarvis3"/SCOPE/"boundary-fixture.json"
EXACT_INDEPENDENT_SOURCE_PAIR_PIN = "37e31012c380ba250d4de659fc2bf77aa999352ed0e48b2a5b54d040e2a66ee7"
sys.path.insert(0,str(MODULE.parent))
import traction_freshness as f


class FreshnessTests(unittest.TestCase):
    def setUp(self):
        fixture = json.loads(FIXTURE.read_bytes())
        self.source = fixture["source_pair"]
        self.cache = fixture["cached_observation"]
        self.pin = fixture["expected_source_pair_sha256"]
        self.assertEqual(self.pin, EXACT_INDEPENDENT_SOURCE_PAIR_PIN)
        self.assertEqual(f.sha256_wire(self.source), self.pin)

    def result(self, observed, code, *, binding=False, single=False):
        output=f.evaluate(observed,self.source,self.pin)
        self.assertEqual(output["reason"],code)
        self.assertEqual(output["binding_verified"],binding)
        self.assertEqual(output["uninterrupted_one_surface_source_candidate"],single)
        self.assertEqual(output["status"],"HOLD_NO_NATIVE_OR_WET_AUTHORITY")
        for field in ("native_admitted","wet_attribution","contact_support_identity_proved",
                      "tyre_load_or_slip_measured","physics_result","stock_modified"):
            self.assertIs(output[field],False)
        return output

    def bad(self, path, value, code):
        row=copy.deepcopy(self.source)
        obj=row
        for key in path[:-1]: obj=obj[key]
        obj[path[-1]]=value
        self.result(row,code)

    def test_exact_positive_renewal_reveals_mixed_boundary_and_holds(self):
        out=self.result(self.source,"RENEWED_BOUNDARY_OR_MIXED_SURFACE_HOLD",binding=True)
        self.assertEqual(out["labels_prior"],["sand"]*4)
        self.assertEqual(out["labels_renewed"],["sand","sand","ground","sand"])
        self.assertEqual(out["observed_tick_span"],[41,42])
        self.assertEqual(out["confirmed_generation_span"],[901,902])
        self.assertNotEqual(out["prior_cut_sha256"],out["renewed_cut_sha256"])
        self.assertFalse(out["equal_point_words"])

    def test_equal_stale_labels_and_moved_chassis_do_not_prove_freshness(self):
        self.assertEqual([p["surface"] for p in self.cache["renewed"]["patches"]],["sand"]*4)
        self.result(self.cache,"RENEWED_CUT_MISMATCH")

    def test_original_stale_single_or_all_write_markers(self):
        for count in (1,2,3,4):
            changed=copy.deepcopy(self.source)
            for i in range(count):
                changed["renewed"]["patches"][i]=copy.deepcopy(changed["prior"]["patches"][i])
            self.result(changed,"STALE_PATCH_WRITE")

    def test_point_labels_compression_and_spin_all_bound_against_cut(self):
        original=self.source["renewed"]["patches"]
        for i in range(4):
            for key,value in (("surface","gravel"),("compression_f32",f.f32_word(.19)),
                              ("spin_f32",f.f32_word(.352)),
                              ("point_f32",[f.f32_word(-1.1),*original[i]["point_f32"][1:]])):
                with self.subTest(i=i,key=key):
                    self.bad(("renewed","patches",i,key),value,"RENEWED_CUT_MISMATCH")

    def test_tick_and_generation_cannot_be_repeating_skipped_or_reverse(self):
        for key, patch_key, bad_values, code in (
            ("tick","write_tick",(40,41,43,47),"GAP_OR_REUSED_TICK"),
            ("generation","write_generation",(900,901,903,905),"GAP_OR_REUSED_GENERATION")):
            for value in bad_values:
                with self.subTest(key=key,value=value):
                    changed=copy.deepcopy(self.source)
                    changed["renewed"][key]=value
                    for p in changed["renewed"]["patches"]: p[patch_key]=value
                    self.result(changed,code)
        for a,b,code in (("tick","write_tick","TICK_TYPE"),
                         ("generation","write_generation","GENERATION_TYPE")):
            self.bad(("renewed",a),True,code)
            self.bad(("renewed","patches",0,b),True,"PATCH_"+code)

    def test_duplicate_or_noncanonical_lineage_and_rolling_context(self):
        for val in (True, "0", "-0", "00", "0103", "9223372036854775808", "١", "101"):
            self.bad(("renewed","lineage",2),val,"LINEAGE_IDENTITY")
        for index in range(11):
            self.bad(("renewed","lineage",index),"2000","CONTEXT_IDENTITY_CHANGED")
        self.bad(("renewed","writer_epoch"),8,"WRITER_EPOCH_CHANGED")
        self.bad(("renewed","writer_epoch"),True,"WRITER_EPOCH")

    def test_context_same_shape_different_source_not_bound(self):
        for idx in range(11):
            other=copy.deepcopy(self.source)
            for stage in ("prior","renewed"): other[stage]["lineage"][idx]="2000"
            self.result(other,"SOURCE_CONTEXT_MISMATCH")
        other=copy.deepcopy(self.source)
        for stage in ("prior","renewed"): other[stage]["writer_epoch"]=8
        self.result(other,"SOURCE_CONTEXT_MISMATCH")

    def test_prior_immutable_not_only_current(self):
        self.bad(("prior","patches",0,"spin_f32"),f.f32_word(.04),"PRIOR_CUT_MISMATCH")
        self.bad(("prior","patches",0,"surface"),"ground","PRIOR_CUT_MISMATCH")
        self.bad(("prior","vehicle_rain_f32"),f.f32_word(-0.),"PRIOR_CUT_MISMATCH")

    def test_genuine_stationary_equal_bits_valid_with_distinct_writes(self):
        fixture=copy.deepcopy(self.source)
        for a,b in zip(fixture["prior"]["patches"],fixture["renewed"]["patches"]):
            for k in ("point_f32","surface","spin_f32","compression_f32"):
                b[k]=copy.deepcopy(a[k])
        pin=f.sha256_wire(fixture)
        one=f.evaluate(fixture,fixture,pin)
        self.assertEqual(one["reason"],"RENEWED_SINGLE_SURFACE_SOURCE_ONLY")
        self.assertTrue(one["equal_point_words"])
        self.assertTrue(one["uninterrupted_one_surface_source_candidate"])
        self.assertFalse(one["native_admitted"])
        self.assertNotEqual(one["prior_cut_sha256"],one["renewed_cut_sha256"])
        self.assertEqual(f.evaluate(fixture)["reason"],"NO_SEPARATE_PINNED_SOURCE_PAIR")

    def test_nonzero_wet_fields_never_promote_even_self_pinned(self):
        for frame in ("prior","renewed"):
            for field in ("vehicle_wetness_f32","vehicle_rain_f32"):
                for q in (f.f32_word(1.),1):
                    wet=copy.deepcopy(self.source)
                    wet[frame][field]=q
                    out=f.evaluate(wet,wet,f.sha256_wire(wet))
                    self.assertEqual(out["reason"],"UNEXPLAINED_BEACH_WEATHER_WRITE")
                    self.assertFalse(out["binding_verified"])
                    self.assertFalse(out["wet_attribution"])
                    self.assertFalse(out["native_admitted"])

    def test_bad_hit_order_arity_and_numeric_data(self):
        for j in range(4):
            for value in (False,1,"true",None):
                self.bad(("renewed","patches",j,"contact"),value,"NO_FRESH_HIT")
            self.bad(("renewed","patches",j,"write_tick"),41,"STALE_PATCH_WRITE")
            self.bad(("renewed","patches",j,"write_generation"),901,"STALE_PATCH_WRITE")
            self.bad(("renewed","patches",j,"wheel"),"OTHER","PATCH_WHEEL_ORDER")
            self.bad(("renewed","patches",j,"point_f32"),[1,2],"POINT_WORD_ARITY")
            for bad in (True,-1,1<<32,f.f32_word(float("inf")),f.f32_word(float("nan")),f.f32_word(9000)):
                self.bad(("renewed","patches",j,"point_f32",1),bad,"POINT_WORD_INVALID")
            for q in (0.,.46,.9,-.1,float("nan")):
                self.bad(("renewed","patches",j,"compression_f32"),f.f32_word(q),"COMPRESSION_UNRESOLVED")
            self.bad(("renewed","patches",j,"spin_f32"),f.f32_word(float("inf")),"SPIN_WORD_INVALID")
            self.bad(("renewed","patches",j,"surface"),"water","UNSUPPORTED_SURFACE")
        self.bad(("renewed","patches"),[],"PATCH_COUNT")

    def test_complete_prior_unaltered_source_must_be_separately_pinned(self):
        for ref,pin,reason in ((None,None,"NO_SEPARATE_PINNED_SOURCE_PAIR"), (self.source,None,"NO_SEPARATE_PINNED_SOURCE_PAIR"),
                               (None,self.pin,"NO_SEPARATE_PINNED_SOURCE_PAIR"),(self.source,True,"EXPECTED_DIGEST_FORMAT"),
                               (self.source,self.pin.upper(),"EXPECTED_DIGEST_FORMAT"),
                               (self.source,"0"*64,"PINNED_SOURCE_PAIR_MISMATCH"), (self.cache,self.pin,"PINNED_SOURCE_PAIR_MISMATCH")):
            out=f.evaluate(self.source,ref,pin)
            self.assertFalse(out["binding_verified"])
            self.assertEqual(out["reason"],reason)

    def test_snapshot_objects_frozen_from_original_fields(self):
        obj=copy.deepcopy(self.source)
        pair=f.Pair.parse(obj)
        obj["renewed"]["patches"][2]["point_f32"][0]=9
        obj["prior"]["lineage"][0]="99"
        self.assertNotEqual(pair.renewed.patches[2].point_f32[0],9)
        self.assertNotEqual(pair.prior.lineage[0],"99")
        with self.assertRaises(FrozenInstanceError):
            pair.renewed.tick=1
        with self.assertRaises(FrozenInstanceError):
            pair.prior.patches[0].surface="ground"

    def test_raw_json_distinguishes_integers_duplicate_keys_and_nonfinite(self):
        for raw,reason in ((b'{"a":1,"a":2}',"DUPLICATE_JSON_KEY"),(b'{"a":1.0}',"RAW_VALUES_MUST_BE_INTEGER_WORDS"),
                           (b'{"a":NaN}',"RAW_VALUES_MUST_BE_INTEGER_WORDS"),(b'{"a":12e1}',"RAW_VALUES_MUST_BE_INTEGER_WORDS"),
                           (b'"x"',"TOP_LEVEL_OBJECT"),(b'{'*(f.JSON_CAP+1),"INPUT_LIMIT"),(b'{"a":"\xff"}',"BAD_JSON")):
            with self.subTest(raw=raw[:60]),self.assertRaisesRegex(f.Refusal,reason):
                f.decode(raw)

    def test_bad_stock_fleet_clock_and_outside_fixture_origin(self):
        for key,val in (("vehicle","pickup"),("stock","a"*40),("slot",False),("slot",1),("hz",120)):
            self.bad(("renewed",key),val,"BAD_STOCK_IDENTITY")
        self.bad(("evidence_origin",),"NATIVE_AUTHENTICATED","SOURCE_ORIGIN")
        self.bad(("schema",),"other","SOURCE_ORIGIN")
        with_extra=copy.deepcopy(self.source)
        with_extra["renewed"]["native_authorized"]=True
        self.result(with_extra,"CUT_SCHEMA")

    def test_public_cli_positive_binding_and_inert_holds(self):
        env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"}
        args=[sys.executable,str(MODULE)]
        if sys.flags.optimize: args.insert(1,"-O")
        with tempfile.TemporaryDirectory() as d:
            source=Path(d)/"source.json"
            source.write_bytes(f.canonical(self.source))
            def cli(data,pin=None):
                more=[] if pin is None else ["--source-pair",str(source),"--expected-source-pair-sha256",pin]
                out=subprocess.run([*args,"-",*more],input=f.canonical(data),capture_output=True,env=env,check=False)
                self.assertEqual(out.stderr,b"")
                return out.returncode,json.loads(out.stdout)
            rc,good=cli(self.source,self.pin)
            self.assertEqual(rc,0)
            self.assertTrue(good["binding_verified"])
            self.assertFalse(good["uninterrupted_one_surface_source_candidate"])
            self.assertFalse(good["native_admitted"])
            rc,held=cli(self.cache,self.pin)
            self.assertEqual(rc,2)
            self.assertEqual(held["reason"],"RENEWED_CUT_MISMATCH")
            rc,blocked=cli(self.source)
            self.assertEqual(rc,2)
            self.assertEqual(blocked["reason"],"NO_SEPARATE_PINNED_SOURCE_PAIR")


if __name__=="__main__":
    unittest.main(verbosity=2)
