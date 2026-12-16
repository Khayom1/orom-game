#!/usr/bin/env python3
"""Independent primary-source checks and caveated configured-declared comparisons."""
from __future__ import annotations
from pathlib import Path
import argparse
import hashlib
import json
import sys
from compare_calibration import BASE,FEED,SCHEMA,expected_identity,write_json

HERE=Path(__file__).resolve().parent
POLICY_SHA=hashlib.sha256((HERE/"acceptance_policy.py").read_bytes()).hexdigest()
TOYOTA="toyota_prado_120"
DOC="https://media.toyota.co.uk/revised-engines-for-toyota-land-cruiser/"
PRODUCER="9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f"

def row(metric,v,unit,role):
    return {"schema":FEED,"role":role,**expected_identity(TOYOTA),"metric":metric,"value":v,"unit":unit}

def compose(root):
    envelope=json.loads((root/"published-profile-inventory.json").read_text())
    if envelope["baseline_commit"]!=BASE or envelope["producer_sha256"]["lanes/powertrain/powertrain_specs.json"]!=PRODUCER:
        raise ValueError("source must be exact published profile inventory")
    toyota=envelope["models"][TOYOTA]["engine_calibration"]
    refs={}
    samples={}
    for metric,reference,unit,key,m_unit,loc in [
        ("peak_power",249,"PS","peak_power_kW","kW","4.0 VVT-i V6 / maximum output in DIN hp"),
        ("peak_power_rpm",5200,"rpm","peak_power_rpm","rpm","4.0 VVT-i V6 / maximum output engine speed"),
        ("peak_torque",380,"Nm","peak_torque_Nm","Nm","4.0 VVT-i V6 / maximum torque"),
        ("peak_torque_rpm",3800,"rpm","peak_torque_rpm","rpm","4.0 VVT-i V6 / maximum torque engine speed")]:
        src=row(metric,reference,unit,"reference")
        src.update(evidence_class="primary_manufacturer",conditions={"engine_output_convention":"quoted_manufacturer_engine_crank_maximum"},
           publication={"url":DOC,"document":"Toyota GB: Revised Engines For Toyota Land Cruiser, 22 December 2006",
            "page":"HTML Land Cruiser performance data", "locator":loc,
            "applicability":"exact_named_trim_without_cross_market_inference"})
        refs[metric]=src
        out=row(metric,toyota[key],m_unit,"measurement")
        out.update(evidence_class="pinned_parameter",conditions=src["conditions"],
           native={"baseline_commit":BASE,"producer_sha256":PRODUCER,"scope":"released_profile_declaration",
                   "result_observed":False},
           upstream_json_pointer="/models/toyota_prado_120/engine_calibration/"+key)
        samples[metric]=out
    for metric,v,s in [
        ("fuel_combined","22.8","combined"),
        ("fuel_urban","16.9","urban"),
        ("fuel_extraurban","28.8","extra-urban")]:
        src=row(metric,v,"mpg_UK","reference")
        src.update(evidence_class="primary_manufacturer",conditions={"fuel_cycle":"manufacturer published UK combined subcycles",
          "fuel_subcycle":s,"fuel_temp_c":None,"payload_kg":None,"conditioning":None,"fuel_metering":None},
          publication={"url":DOC,"document":"Toyota GB: Revised Engines For Toyota Land Cruiser, 22 December 2006",
           "page":"HTML fuel consumption & emissions table","locator":"4.0 petrol 5A/T 5-door — "+s,
           "applicability":"exact_named_trim_without_cross_market_inference"})
        refs[metric]=src
    write_json(root/"independent-reference-spotchecks.json",{"models":{TOYOTA:refs},"verified_scope":"selected exact published primary rows, not the complete eight-model source catalogue",
     "edition_guard":{"pre_Euro_IV_22_2_mpg_excluded":True,"euro_iv_2006_announcement_jan_2007_retail":True}})
    write_json(root/"independent-config-spotchecks.json",{"models":{TOYOTA:samples}})
    prefix="verification/evidence/"
    out={"schema":SCHEMA,"baseline_commit":BASE,"policy_sha256":POLICY_SHA,"artifacts":{},"cases":[]}
    for name,fname,role in [("independent_refs","independent-reference-spotchecks.json","reference"),
        ("independent_config","independent-config-spotchecks.json","measurement")]:
        out["artifacts"][name]={"role":role,"path":prefix+fname,
                                  "sha256":hashlib.sha256((root/fname).read_bytes()).hexdigest()}
    for metric in refs:
        pointer="/models/"+TOYOTA+"/"+metric
        out["cases"].append({"model_key":TOYOTA,"metric":metric,"reference":{"artifact_id":"independent_refs","pointer":pointer},
            "measurement":{"artifact_id":"independent_config","pointer":pointer} if metric in samples else None})
    write_json(root/"independent-comparison-bundle.json",out)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence-output-dir",type=Path,required=True)
    a=parser.parse_args()
    try:
        compose(a.evidence_output_dir)
    except (KeyError,TypeError,OSError,ValueError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2) from e
