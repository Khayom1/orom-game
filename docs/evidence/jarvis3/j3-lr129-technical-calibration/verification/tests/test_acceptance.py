"""Typed format controls only; these are deliberately invented, never calibration evidence."""
from copy import deepcopy
from pathlib import Path
import json
import subprocess
import sys
import tempfile
import unittest

HERE=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(HERE))
from compare_calibration import (BASE,ENGINE,FEED,SCHEMA,evaluate,expected_identity,sha,report,write_json,Hold)
from acceptance_policy import METRICS

MODEL="toyota_prado_120"
FACTORY={"url":"https://example.org/invented-catalog.pdf","document":"Invented format-test document",
 "page":"9","locator":"Table Q, fictional calibration case","applicability":"exact_named_trim_without_cross_market_inference"}
NATIVE={"baseline_commit":BASE,"engine_sha256":ENGINE,"producer_sha256":"1"*64,
 "scope":"isolated_synthetic_vehicle","physics_hz":60,"result_observed":True,
 "stable_terminal_window_observed":True,"threshold_physically_crossed":True}
TOP={"payload_kg":75,"road_surface":"dry_asphalt","road_grade_pct":"0",
 "tire_code":"265/65R17","transmission_mode":"D5","speed_method":"hypothetical paired-lidar","direction_count":"2"}

def obs(role,metric,value,unit,conds):
    start={"schema":FEED,"role":role,**expected_identity(MODEL),"metric":metric,
           "value":value,"unit":unit,"conditions":deepcopy(conds)}
    if role=="reference":
        return dict(start,evidence_class="primary_manufacturer",publication=deepcopy(FACTORY))
    return dict(start,evidence_class="native_measurement",native=deepcopy(NATIVE))

class Acceptance(unittest.TestCase):
    def setUp(self):
        self.r=obs("reference","top_speed","175","km/h",TOP)
        self.m=obs("measurement","top_speed","177","km/h",TOP)
    def assertCode(self,code,ref=None,measurement=None,metric="top_speed",policy=METRICS):
        got=evaluate(MODEL,metric,self.r if ref is None else ref,self.m if measurement is None else measurement,policy)
        self.assertEqual(got["code"],code,got)
        return got
    def test_tolerance_and_witnesses(self):
        self.assertCode("PASS_COMPARABLE")
        self.assertCode("DEVIATION_COMPARABLE",measurement=dict(self.m,value="189"))
        self.assertCode("HOLD_TOLERANCE_MISSING",policy={})
        self.assertCode("HOLD_EXACT_TRIM_MISMATCH",measurement=dict(self.m,trim_id="adjacent-catalog"))
        self.assertCode("HOLD_EXACT_TRIM_MISMATCH",ref=dict(self.r,market="JP"))
        self.assertCode("HOLD_REFERENCE_SOURCE_CLASS",ref=dict(self.r,evidence_class="estimate"))
        self.assertCode("HOLD_REFERENCE_SOURCE_CLASS",ref=dict(self.r,evidence_class="native_measurement"))
        self.assertCode("HOLD_UNIT_MISMATCH",measurement=dict(self.m,unit="mph_fake"))
        self.assertCode("HOLD_INVALID_VALUE",measurement=dict(self.m,value=True))
        self.assertCode("HOLD_CONDITIONS_NOT_COMPARABLE",ref=dict(self.r,conditions=dict(TOP,payload_kg=20)))
        no_surface=dict(TOP); del no_surface["road_surface"]
        self.assertCode("HOLD_CONDITIONS_MISSING",ref=dict(self.r,conditions=no_surface))
        self.assertCode("HOLD_REFERENCE_LOCATOR",ref=dict(self.r,publication=dict(FACTORY,page="unknown")))
        self.assertCode("HOLD_REFERENCE_NOT_EXACT",ref=dict(self.r,publication=dict(FACTORY,applicability="larger sample")))
        self.assertCode("HOLD_MEASUREMENT_SOURCE_CLASS",measurement=dict(self.m,evidence_class="native_signal_proxy"))
        self.assertCode("HOLD_NOT_NATIVE_OBSERVATION",measurement=dict(self.m,evidence_class="pinned_parameter"))
        self.assertCode("HOLD_NO_SETTLED_TERMINAL_SPEED",
                        measurement=dict(self.m,native=dict(NATIVE,stable_terminal_window_observed=False)))
        self.assertEqual(evaluate(MODEL,"top_speed",None,self.m)["code"],"HOLD_NO_QUALIFIED_REFERENCE")
        self.assertEqual(evaluate(MODEL,"top_speed",self.r,None)["code"],"HOLD_NO_QUALIFIED_MEASUREMENT")
    def test_units_and_curve(self):
        self.assertCode("PASS_COMPARABLE",measurement=dict(self.m,unit="m/s",value="48.6"))
        curve=[{"rpm":v,"Nm":v/20} for v in [1000,2000,3000,4000]]
        c={"engine_output_convention":"exact-gross-test","curve_load":"WOT"}
        r=obs("reference","torque_curve",curve,"Nm@rpm",c)
        m=obs("measurement","torque_curve",curve,"Nm@rpm",c)
        self.assertCode("PASS_COMPARABLE",ref=r,measurement=m,metric="torque_curve")
        curve2=deepcopy(curve)
        curve2[1]["rpm"]=2100
        self.assertCode("HOLD_CURVE_KNOT_MISMATCH",ref=r,measurement=dict(m,value=curve2),metric="torque_curve")
    def test_fuel_cycle_and_audio_proxy(self):
        qc={"fuel_cycle":"historical-cycle","fuel_subcycle":"combined","fuel_temp_c":"23","payload_kg":"75",
            "conditioning":"soak-ambient","fuel_metering":"lab"}
        f=obs("reference","fuel_combined","28","mpg_UK",qc)
        x=obs("measurement","fuel_combined","10.1","L/100km",qc)
        self.assertCode("HOLD_REAL_CYCLE_NOT_REPLAYED",ref=f,measurement=x,metric="fuel_combined")
        self.assertCode("PASS_COMPARABLE",ref=f,measurement=dict(x,native=dict(NATIVE,specified_cycle_replayed_in_full=True)),
                        metric="fuel_combined")
        ac={"microphone_point":"stated","audio_sample_rate_hz":"44100","engine_rpm":"750",
          "audio_gear":"neutral","audio_load":"0.0","audio_signal_kind":"PCM"}
        x=obs("measurement","audio_idle_fundamental","80","Hz",ac)
        self.assertCode("HOLD_PCM_NOT_MEASURED",ref=obs("reference","audio_idle_fundamental","80","Hz",ac),
                        measurement=x,metric="audio_idle_fundamental")
    def test_exact_bound_cli_and_rehashed_tamper(self):
        with tempfile.TemporaryDirectory() as t:
            d=Path(t)
            write_json(d/"reference.json",{ "r" : self.r})
            write_json(d/"native.json",{ "r" : self.m})
            refs={a:{"sha256":sha((d/(a+".json")).read_bytes()),"path":a+".json","role":r}
                  for a,r in [("reference","reference"),("native","measurement")]}
            bundle={"schema":SCHEMA,"baseline_commit":BASE,"policy_sha256":sha((HERE/"acceptance_policy.py").read_bytes()),
                    "artifacts":refs,"cases":[{"model_key":MODEL,"metric":"top_speed",
                       "reference":{"artifact_id":"reference","pointer":"/r"},"measurement":{"artifact_id":"native","pointer":"/r"}}]}
            write_json(d/"in.json",bundle)
            cmd=[sys.executable,"-BO",str(HERE/"compare_calibration.py"),"--bundle",str(d/"in.json"),
                 "--artifact-root",str(d),"--receipt",str(d/"report.json")]
            result=subprocess.run(cmd,text=True,capture_output=True)
            self.assertEqual(result.returncode,0,result.stderr)
            self.assertEqual(json.loads((d/"report.json").read_text())["models"][MODEL]["metrics"]["top_speed"]["status"],"PASS_COMPARABLE")
            (d/"native.json").write_text("{}")
            result=subprocess.run(cmd,text=True,capture_output=True)
            self.assertEqual(result.returncode,2)
            self.assertIn("INTAKE_ARTIFACT_HASH",result.stderr)
            changed={"r":dict(self.m,model_key="lada_niva_4x4")}
            write_json(d/"native.json",changed)
            bundle["artifacts"]["native"]["sha256"]=sha((d/"native.json").read_bytes())
            write_json(d/"in.json",bundle)
            now=report(bundle,d)
            self.assertEqual(now["models"][MODEL]["metrics"]["top_speed"]["code"],"HOLD_EXACT_TRIM_MISMATCH")

if __name__=="__main__":
    unittest.main()
