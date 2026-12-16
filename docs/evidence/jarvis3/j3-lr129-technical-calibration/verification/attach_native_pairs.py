#!/usr/bin/env python3
"""Bind actual observations to metric proof slots while preserving unmatched methods."""
from __future__ import annotations
import argparse
from pathlib import Path
import sys
from compare_calibration import BASE,ENGINE,FEED,MODELS,expected_identity,json_read,need,sha,write_json

HERE=Path(__file__).resolve().parent

def observed(model,metric,value,unit,native,conditions,klass="native_measurement"):
    return {"schema":FEED,"role":"measurement",**expected_identity(model),"metric":metric,
            "unit":unit,"value":value,"conditions":conditions,"evidence_class":klass,"native":native}

def attach(root,peer_path):
    _,p=json_read(peer_path)
    _,r=json_read(root/"reviewed-comparison-bundle.json")
    _,raw_refs=json_read(root/"merged-reviewed-references.json")
    need(p["baseline_commit"]==r["baseline_commit"]==BASE and p["real_road_or_device_acceptance"] is False,
         "NATIVE_PEER_LINK","typed peer evidence must bind exact published branch")
    by_case={(c["model_key"],c["metric"]):c for c in r["cases"]}
    notes={}
    rows={}
    for model,observed_drive in p["powertrain"].items():
        need(observed_drive["trim_id"]==MODELS[model][0],"NATIVE_PEER_TRIM","trim ID changed")
        e=observed_drive["native_rate_readings"]["60"]
        z=p["loaded_chassis"][model]["clear_fixture_modes"]
        audio=p["fuel_audio"][model]["modelled_distinct_fixture_scenarios"]["idle"]
        power_pin=p["input_sha256"]["power_native"]
        chassis_pin=p["input_sha256"]["chassis"]
        audio_pin=p["input_sha256"]["fuel_native"]
        def native(pin,**more):
            return {"baseline_commit":BASE,"engine_sha256":ENGINE,"producer_sha256":pin,"physics_hz":60,
                    "scope":"isolated_synthetic_vehicle","result_observed":True,**more}
        ctx={"road_surface":"dry_asphalt_fixture","road_grade_pct":"0","tire_code":None,"payload_kg":"0",
             "transmission_mode":"isolated_calibrated_powertrain_policy","speed_method":"native_body_velocity_single_direction",
             "direction_count":"1","launch_protocol":"dedicated_synthetic_driver_not_factory_protocol"}
        native_rows={}
        if e["zero_100_s"] is not None:
            native_rows["zero_to_100"]=observed(model,"zero_to_100",e["zero_100_s"],"s",
                native(power_pin,threshold_physically_crossed=True),ctx)
        if e["top_kmh"] is not None and not e["terminal_censored"]:
            native_rows["top_speed"]=observed(model,"top_speed",e["top_kmh"],"km/h",
                native(power_pin,stable_terminal_window_observed=True),ctx)
        native_rows["loaded_mass"]=observed(model,"loaded_mass",z["laden"]["actual_fixture_mass_kg"],"kg",
            native(chassis_pin),{"mass_convention":"actual fixture loaded center mass, not gross/legal axle homologation",
            "driver_present":False,"fuel_fraction":None,"payload_kg":str(float(z["laden"]["actual_fixture_mass_kg"])-float(z["curb"]["actual_fixture_mass_kg"]))})
        native_rows["braking_distance"]=observed(model,"braking_distance",z["laden"]["measured_different_surfaces_stop_m"]["dry"],"m",
            native(chassis_pin),{"start_kmh":"80","end_kmh":"0","payload_kg":native_rows["loaded_mass"]["conditions"]["payload_kg"],
            "road_surface":"dry_asphalt_fixture","road_grade_pct":"0","tire_code":None,"brake_protocol":"simultaneous_native_service_brake",
            "water_depth_mm":"0","abs_mode":"model_brake_not_verified_oem_abs"})
        native_rows["audio_idle_fundamental"]=observed(model,"audio_idle_fundamental",audio["routed_four_stroke_event_rate_Hz"],"Hz",
            native(audio_pin,pcm_measured=False),{"audio_signal_kind":"formula_only_not_PCM","engine_rpm":audio["mean_engine_rpm"]},"native_signal_proxy")
        rows[model]=native_rows
        notes[model]={"native_top_speed":"HELD_NATIVE_UNSETTLED" if e["terminal_censored"] else "STABLE_SYNTHETIC_NOT_MATCHED_SOURCE",
          "max_observed_kmh_not_factory_speed":e["highest_observed_kmh_not_accepted_terminal"],
          "metric_limit_examples":{"maximum_authorized_mass":"fixture loaded mass is not an OEM administrative limit",
            "audio_idle_fundamental":"four-stroke calculated event rate, not waveform","audio_idle_level":"not emitted/calibrated without matched PCM and physical reference",
            "fuel_combined":"virtual steady roller not real combined cycle","braking_distance":"several synthetic surfaces and weights tested, no exact matched braking protocol"}}
        for metric in native_rows:
            # Curb mass, fuel cycle and static profile acceptances already stay in their own source roles.
            case=by_case.setdefault((model,metric),{"model_key":model,"metric":metric,"reference":None,"measurement":None})
            case["measurement"]={"artifact_id":"reviewed_isolated_observation","pointer":f"/models/{model}/{metric}"}
    write_json(root/"reviewed-isolated-observations.json",{"models":rows,"not_direct_road_acceptance":True})
    write_json(root/"method-limit-index.json",{"schema":"orom.lr129.method-limit-index/1","models":notes})
    r["artifacts"]["reviewed_isolated_observation"]={"path":"verification/evidence/reviewed-isolated-observations.json",
      "sha256":sha((root/"reviewed-isolated-observations.json").read_bytes()),"role":"measurement"}
    r["cases"]=list(by_case.values())
    write_json(root/"final-comparison-bundle.json",r)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--evidence-dir",type=Path,required=True)
    p.add_argument("--peer-report",type=Path,required=True)
    a=p.parse_args()
    try:
        attach(a.evidence_dir,a.peer_report)
    except (ValueError,OSError,KeyError,TypeError) as e:
        print("HOLD:",getattr(e,"code","ATTACH_NATIVE"),str(e),file=sys.stderr)
        raise SystemExit(2) from e
