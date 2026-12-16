"""Independent dimensional/fixed-point checks over the exact frozen native rows."""
from __future__ import annotations
from fractions import Fraction
import json
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
E=ROOT/"evidence"
DEN=90_000_000
MODES={"cruise","loaded","idle","coast"}


def ensure(test,why):
    if not test:
        raise ValueError(why)


def fuel_error(m,phase):
    # Derived from mL/km × millimetres × load permyriad plus mL/h × ticks.
    # The native row's ratio uses a 90M rational denominator (folded subcarry).
    want_num = 27*m["toy_moving_ml_km"]*phase["distance_weighted_bp_mm"] + (
        50*25000*m["toy_idle_ml_h"]*phase["nonpowered_running_ticks"])
    return abs(Fraction(want_num,3000)-phase["fuel_used_q90m_ml"])


def validate_native(m):
    ensure(set(m["scenarios"])==MODES,"scenario contract")
    for key,p in m["scenarios"].items():
        ensure(p["fuel_denominator"]==DEN and p["fuel_used_q90m_ml"]>0 and fuel_error(m,p)<1,
               "fuel carry failed")
        ensure(p["nonpowered_running_ticks"]+p["powered_ticks"]==p["ticks"],"duty gaps")
        ensure(0<=p["powered_distance_mm"]<=p["distance_mm"],"physically impossible powered distance")
        ensure(abs(p["audio_mean"]["four_stroke_event_rate_millihz"]-
                   Fraction(p["rpm_milli_mean"]*m["cylinders"],120))<=2,"event rate is not RPM-derived")
        if key in {"cruise","loaded"}:
            ensure(p["speed_mm_s"]==20_000 and p["distance_mm"]==p["powered_distance_mm"]==1_200_000
                   and p["ticks"]==3600 and p["wheel_power_mw_mean"]>0,"not equal powertrain test")
        elif key=="coast":
            ensure(p["distance_mm"]==100_000 and p["ticks"]==300 and p["powered_distance_mm"]==0
                   and p["wheel_power_mw_mean"]<0 and p["audio_final"]["overrun_bp"]>p["audio_initial"]["overrun_bp"],
                   "overrun snapped or untested")
        else:
            ensure(p["speed_mm_s"]==p["distance_mm"]==p["powered_distance_mm"]==0 and p["ticks"]==3600,
                   "idle travelled")
    idle=m["scenarios"]["idle"]
    ensure(Fraction(idle["fuel_used_q90m_ml"],DEN)*60==m["toy_idle_ml_h"],"idle unit conversion")
    y=m["audio_controls"]
    for k,reason in (("output","empty"),("wrong_trim_output","identity"),
                    ("bad_readback_output","bad_readback"),("unsupported_engine_output","unsupported_engine")):
        a=y[k]
        ensure(a["reason"]==reason and all(a[q]==0 for q in ("master_bp","rpm_bp","load_bp","overrun_bp",
                "engine_rpm_milli","four_stroke_event_rate_millihz")),"unsafe audio controls")
    ensure(y["raw_rpm_milli"]>0 and y["tail_muted_ticks"]>60 and y["calibrated_recording"] is False,
           "empty mute lacks physical raw rpm or false recording claim")


class Evidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.models=json.loads((E/"native.json").read_bytes())["models"]
        cls.official=json.loads((E/"references.json").read_bytes())["models"]

    def test_all_exact_native_and_fuel_accounting(self):
        self.assertEqual(len(self.models),8)
        for model,m in self.models.items():
            with self.subTest(trim=m["trim_id"]):
                self.assertEqual(self.official[model]["trim_id"],m["trim_id"])
                validate_native(m)

    def test_modeled_vs_published_no_equivalence(self):
        self.assertEqual(len(self.official),8)
        for ref in self.official.values():
            self.assertIs(ref["consumption"]["comparable_to_native_72_km_h_roll"],False)
            for field in ("tank","consumption"):
                a=ref[field]["source"]
                self.assertTrue(a["locator"].strip() and a["document_market"].strip() and a["url"].startswith("https://"))
        x=self.official["vaz_2107"]["consumption"]
        self.assertFalse(x["values"])
        self.assertEqual(x["excluded_context"]["norm_cL_per_100_km"],890)
        self.assertEqual(self.official["vaz_2106"]["consumption"]["values"],{"fixed_80_km_h":850})
        self.assertNotIn("combined",self.official["daewoo_nexia"]["consumption"]["values"])

    def test_imperial_conversion_and_market_discrepancies(self):
        toy=self.official["toyota_prado_120"]["consumption"]
        factor=Fraction(454609,100000)*100/Fraction(1609344,1000000)
        derived={k:round(factor/Fraction(v,10)*100) for k,v in toy["values"].items()}
        self.assertEqual(derived,toy["converted_cL_per_100_km"])
        self.assertEqual(derived["combined"],1239)
        self.assertEqual(toy["alternate_context"]["combined_cL_per_100_km"],1270)
        s=self.official["mercedes_s_class_1999"]["consumption"]
        self.assertEqual(s["values"]["combined"],1150)
        self.assertEqual(s["alternate_context"]["values"]["combined"],1100)

    def test_load_increase_not_rpm_proxy_and_off_scope(self):
        for model in self.models.values():
            a,b=(model["scenarios"][k] for k in ("cruise","loaded"))
            self.assertGreater(b["wheel_power_mw_mean"],a["wheel_power_mw_mean"]*3)
            self.assertGreater(b["audio_mean"]["load_bp"],a["audio_mean"]["load_bp"])
            self.assertGreater(b["fuel_used_q90m_ml"],a["fuel_used_q90m_ml"])
        astra=self.models["opel_astra_g"]["scenarios"]
        self.assertLess(astra["loaded"]["rpm_milli_mean"]-astra["cruise"]["rpm_milli_mean"],20_000)

    def test_negative_mutations(self):
        changes=(
            lambda m:m["scenarios"]["cruise"].update(distance_mm=1_199_999),
            lambda m:m["scenarios"]["loaded"].update(nonpowered_running_ticks=3),
            lambda m:m["scenarios"]["idle"].update(fuel_used_q90m_ml=4),
            lambda m:m["scenarios"]["coast"]["audio_final"].update(overrun_bp=0),
            lambda m:m["audio_controls"]["output"].update(master_bp=1),
            lambda m:m["scenarios"]["idle"]["audio_mean"].update(four_stroke_event_rate_millihz=1),
        )
        for i,fn in enumerate(changes):
            mutated=json.loads(json.dumps(self.models["opel_astra_g"]))
            fn(mutated)
            with self.subTest(i=i),self.assertRaises(ValueError):
                validate_native(mutated)


if __name__=="__main__":
    unittest.main(verbosity=2)
