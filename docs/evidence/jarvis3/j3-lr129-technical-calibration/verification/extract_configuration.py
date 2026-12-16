#!/usr/bin/env python3
"""Read exact published trim parameters without promoting them to native/road evidence."""
from __future__ import annotations
from hashlib import sha256
import argparse
import json
from pathlib import Path
import re
import sys

from acceptance_policy import MODELS
from compare_calibration import BASE,expected_identity,write_json

PINS={
 "lanes/powertrain/powertrain_specs.json":"9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f",
 "lanes/chassis/chassis_catalog.gd":"fad2e30c558a4c5ba9c8f93bba2b97f21b463feeb156c097504b8db7db79644b",
 "integration_public/src/profiles/trim_profiles.gd":"97e19d72b4ccc33bf50477ebb92962bb3819c041a0e75a3a89127d7d17e81032",
}
NUM=r"([0-9]+(?:\.[0-9]+)?)"

def need(ok,detail):
    if not ok:
        raise ValueError(detail)

def extract(path):
    pins={}
    sources={}
    for rel,h in PINS.items():
        p=path/rel
        need(p.is_file() and not p.is_symlink(),"not an ordinary exact producer file "+rel)
        data=p.read_bytes()
        pins[rel]=sha256(data).hexdigest()
        need(pins[rel]==h,"exact b6a0114 producer bytes changed "+rel)
        sources[rel]=data.decode("utf8")
    p=json.loads(sources["lanes/powertrain/powertrain_specs.json"])["models"]
    chassis=sources["lanes/chassis/chassis_catalog.gd"]
    trim_config=sources["integration_public/src/profiles/trim_profiles.gd"]
    fuel_config={str(k):[int(x) for x in a.split(",")] for k,a in
        re.findall(r'^\s+"([a-z0-9_/]+)":\["gasoline","named_fixture",\[([0-9,]+)\]\],',trim_config,re.M)}
    physical={k:b for k,b in re.findall(r'^\t"([a-z0-9_]+)": \{(.*?)^\t\},',chassis,re.M|re.S)}
    need(set(fuel_config)=={f"{m}/{v[0]}" for m,v in MODELS.items()} and set(physical)==set(MODELS) and set(p)==set(MODELS),
         "published exact trim universe must be unchanged")
    def scalar(block,name):
        got=re.search('"'+name+r'": '+NUM,block)
        need(got is not None,"missing exact scalar "+name)
        return float(got[1])
    def vector(block,name,n):
        got=re.search('"'+name+r'": Vector'+str(n)+r'\('+r", ".join([NUM]*n)+r"\)",block)
        need(got is not None,"missing exact vector "+name)
        return [float(x) for x in got.groups()]
    models={}
    for model,dval in MODELS.items():
        trim=dval[0]
        c=p[model]
        body=physical[model]
        need(c["trim_id"]==trim and f'"trim_id": "{trim}"' in body,"profile cannot alias "+model)
        w,h,l=vector(body,"dims",3)
        target=fuel_config[model+"/"+trim]
        models[model]={
         "identity":expected_identity(model),"configuration_not_road_measurement":True,"authored_display_edition":c["trim"],
         "engine_calibration":{"peak_power_kW":c["power_kw"],"peak_power_rpm":c["power_rpm"],"peak_torque_Nm":c["peak_torque_nm"],
          "peak_torque_rpm":c["peak_torque_rpm"],"gear_ratios":c["gear_ratios"],"reverse_ratio":c["reverse_ratio"],"final_drive_ratio":c["final_drive"],
          "transfer_high_ratio":c["transfer_high"],"drive_layout":c["drive_layout"],"transmission_code":c["transmission_code"],
          "curve_knots_rpm_Nm":c["net_torque_curve_nm"],"estimate_fields":c["estimate_fields"]},
         "chassis_calibration":{"configured_mass_kg":scalar(body,"mass"),"collision_dimension_width_height_length_m":[w,h,l],
          "wheelbase_m":scalar(body,"wb"),"track_front_rear_m":vector(body,"track",2),"loaded_radius_parameter_m":scalar(body,"radius"),
          "loaded_radius_is_not_exact_tire_fitment":True,"bump_front_rear_m":vector(body,"bump",2),"droop_front_rear_m":vector(body,"droop",2),
          "frequency_front_rear_Hz":vector(body,"freq",2),"damping_ratio_front_rear":vector(body,"damp",2)},
         "fuel_calibration":{"tank_mL":target[0],"base_moving_mL_per_km":target[1],"base_idle_mL_per_h":target[2],
           "rolling_wear_permyriad":target[3],"factory_fuel_cycle_measured":False}}
    return {"schema":"orom.lr129.published-calibration-inventory/1","baseline_commit":BASE,"producer_sha256":pins,
            "models":models,"class":"pinned_parameter_only","predecessor_modified":False}

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--subtree",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    try:
        value=extract(a.subtree)
        write_json(a.output,value)
        print(len(value["models"]),"exact trims, modeled parameters only")
    except (OSError,ValueError,KeyError) as ex:
        print("HOLD:",ex,file=sys.stderr)
        raise SystemExit(2) from ex
