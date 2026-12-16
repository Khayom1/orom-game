#!/usr/bin/env python3
"""Audit exact LR129 peer receipts without converting synthetic diagnostics into OEM passes."""
from __future__ import annotations

import argparse
from decimal import Decimal
import json
from pathlib import Path
import sys
from compare_calibration import BASE,ENGINE,MODELS,expected_identity,json_read,sha,write_json,need

def close(a,b,band):
    return abs(a-b)<=band

def D(v,q="0.001"):
    return Decimal(str(v)).quantize(Decimal(q))

def receive(path,expected):
    raw,r=json_read(path)
    need(sha(raw)==expected,"PEER_SOURCE_CHANGED","peer receipt digest differs: "+path.name)
    return r

def modelcheck(found):
    need(set(found)==set(MODELS),"PEER_MODEL_COVERAGE","eight exact producer model keys")
    for key,row in found.items():
        need(row["trim_id"]==MODELS[key][0],"PEER_TRIM_ID","peer trim not exact "+key)
    return found

def fuel_report(payload,seal):
    need(seal["native_trace_sha256"] and seal["sanitized_runtime_commit"]==BASE and seal["engine_sha256"]==ENGINE and
         seal["checks"]==payload["checks"] and seal["native_fresh_processes"]==2 and seal["recordings"]==0 and
         seal["real_road_or_device_measurements"]==0 and seal["separate_modeled_vs_published_protocols"] is True,
         "FUEL_PEER_BINDING","fuel/control sealed evidence provenance not justified")
    rows={}
    for model,m in modelcheck(payload["models"]).items():
        c=m["audio_controls"]
        routes={"output":"empty","wrong_trim_output":"identity","bad_readback_output":"bad_readback",
                "unsupported_engine_output":"unsupported_engine"}
        need(c["fuel_ml"]==0 and c["raw_rpm_milli"]>0 and c["tail_muted_ticks"]>100 and not c["calibrated_recording"],
             "FUEL_CUT_CONTROL","no genuine pre-mute positive producer sample / muted tail")
        for key,wanted in routes.items():
            x=c[key]
            need(x["ok"] is False and x["reason"]==wanted and
                 sum(abs(x[k]) for k in ("master_bp","rpm_bp","load_bp","overrun_bp","engine_rpm_milli","four_stroke_event_rate_millihz"))==0,
                 "FUEL_AUDIO_NEGATIVE","invalid control or depleted still produces routed signal")
        sc=m["scenarios"]
        need(sc["idle"]["distance_mm"]==0 and sc["idle"]["powered_ticks"]==0 and
             sc["cruise"]["distance_mm"]==sc["loaded"]["distance_mm"]==1_200_000 and
             sc["cruise"]["speed_mm_s"]==sc["loaded"]["speed_mm_s"]==20_000,
             "FUEL_ROLLER_DOMAIN","nonidentical or not declared virtual wheel conditions")
        need(sc["loaded"]["wheel_power_mw_mean"]>sc["cruise"]["wheel_power_mw_mean"]>0>
             sc["coast"]["wheel_power_mw_mean"] and sc["coast"]["engine_braking_ticks"]>0 and sc["coast"]["powered_ticks"]==0,
             "FUEL_SIGNED_DUTY","loaded/cruise/coast ordering or signed work unexpectedly changed")
        need(sc["loaded"]["fuel_used_q90m_ml"]>sc["cruise"]["fuel_used_q90m_ml"]>0,
             "FUEL_CONSISTENCY","fixed-distance load did not increase modeled fuel")
        digest={}
        for label,row in sc.items():
            need(row["fuel_denominator"]==90_000_000 and row["ticks"]==(300 if label=="coast" else 3600) and
                 row["fuel_used_q90m_ml"]>0,"FUEL_FIXED_POINT","unexpected fuel numerator dimensions")
            for stage in ("audio_initial","audio_final"):
                v=row[stage]
                calc=Decimal(v["engine_rpm_milli"]*m["cylinders"])/120
                need(v["master_bp"]==10000 and close(Decimal(v["four_stroke_event_rate_millihz"]),calc,Decimal("1")),
                     "FUEL_EVENT_RATE_IDENTITY","readback proxy did not follow four-stroke event calculation")
            ml=Decimal(row["fuel_used_q90m_ml"])/row["fuel_denominator"]
            seconds=Decimal(row["ticks"])/payload["hz"]
            liters_per=(ml*100000/row["distance_mm"]) if row["distance_mm"] else None
            digest[label]={"duration_s":D(seconds),"simulated_fuel_ml":D(ml),
             "virtual_roll_L_per_100_km":D(liters_per) if liters_per is not None else None,
             "simulated_idle_ml_per_h":D(ml*3600/seconds) if label=="idle" else None,
             "mean_engine_rpm":D(Decimal(row["rpm_milli_mean"])/1000),
             "mean_wheel_power_W":D(Decimal(row["wheel_power_mw_mean"])/1000),
             "routed_four_stroke_event_rate_Hz":D(Decimal(row["audio_mean"]["four_stroke_event_rate_millihz"])/1000)}
        rows[model]={"trim_id":m["trim_id"],"registered_tank_L":D(Decimal(m["tank_ml"])/1000),
         "modelled_distinct_fixture_scenarios":digest,"bound_routes_muted":routes,
         "same_tick_readback_before_mute_was_positive":True,
         "factory_cycle_match":"HOLD_NO_REAL_MATCHED_CYCLE","audible_or_acoustic_waveform":"HOLD_NO_PCM_OR_CALIBRATED_REFERENCE"}
    return rows

def chassis_report(payload):
    need(payload["predecessor_commit"]==BASE and "Jolt" in payload["native_backend"] and
         payload["physics_hz"]==60 and payload["checks"]>0 and not payload["execution_failures"],
         "CHASSIS_PEER_BINDING","chassis exact native predecessor or check counters")
    unique={}
    for m in payload["models"]:
        need(m["id"] not in unique,"CHASSIS_DUPLICATE","same independent chassis appears twice")
        unique[m["id"]]=m
    rows={}
    for key,m in modelcheck(unique).items():
        out={}
        for label in ("curb","laden"):
            s=m["static"][label]
            brakes=m["brakes_80_kmh"][label]
            grade=m["grade_10deg"][label]
            cleat=m["cleat"][label]
            need(s["native_mass_kg"]>0 and close(s["native_mass_kg"],sum(s["axle_front_rear_equivalent_kg"]),s["native_mass_kg"]*Decimal(".035")),
                 "CHASSIS_STATIC_FORCE","approximate axle force balance not achieved")
            for k,b in brakes.items():
                need(close(b["entry_mps"],Decimal("22.222222"),Decimal("0.13")) and b["stop_distance_m"]>0 and
                     b["wheel_grounded_samples"]>0,"CHASSIS_BRAKE_INTEGRITY","actual matched 80 km/h model entry/measurements")
            need(grade["grade_deg"]==10 and grade["actual_drive_minus_neutral_m"]>0 and
                 cleat["isolated_front_right_patch_h_m"]==Decimal(".07") and cleat["tagged_tyre_samples"]>0,
                 "CHASSIS_GRADE_OR_CLEAT_INTEGRITY","comparison had no actual grade/cleat witness")
            out[label]={"actual_fixture_mass_kg":D(s["native_mass_kg"]),
                        "observed_normal_force_axle_equivalence_kg":[D(y) for y in s["axle_front_rear_equivalent_kg"]],
                        "observed_body_hull_box_plane_clearance_mm":D(s["body_hull_box_min_plane_clearance_m"]*1000),
                        "measured_different_surfaces_stop_m":{k:D(v["stop_distance_m"]) for k,v in brakes.items()},
                        "relative_grade_drive_minus_neutral_m":D(grade["actual_drive_minus_neutral_m"]),
                        "observed_side_patch_m":D(cleat["isolated_front_right_patch_h_m"])}
        need(out["laden"]["actual_fixture_mass_kg"]>out["curb"]["actual_fixture_mass_kg"],
             "CHASSIS_LOAD_NOT_APPLIED","loaded/curb body same actual mass")
        rows[key]={"trim_id":m["trim_id"],"clear_fixture_modes":out,
                   "source_comparisons":m["source_comparisons"],
                   "wet_gravel_and_grade_validation":"HOLD_NO_MATCHED_REAL_ROAD_PROTOCOL"}
    return rows

def power_report(payload,references):
    need(references["baseline_commit"]==BASE,"POWERTRAIN_REFERENCE_PIN","reference matrix differs from baseline")
    need(payload["engine_sha256"]==ENGINE and "Jolt" in payload["native_backend"] and
         type(payload["same_result_native_replays"]) is int and payload["same_result_native_replays"]>=2,
         "POWERTRAIN_NATIVE_BINDING","exact binary, live backend, and independent repeated results required")
    rows={}
    ref=modelcheck(references["models"])
    for key,r in modelcheck(payload["observations"]).items():
        readers={}
        for hz in ("60","120"):
            x=r["at_hz"][hz]
            # A sample value can remain available even when it never settles.
            # No proof of terminal speed is inferred from a printed peak.
            vmax=x.get("top_kmh")
            zero=x.get("zero_100_s")
            need(zero is None or 0<zero<240,"POWERTRAIN_0_100_VALUE","native sprint measurement outside bounds")
            need(vmax is None or 0<vmax<360,"POWERTRAIN_VMAX_VALUE","native available maximum outside bounds")
            readings={"zero_100_s":D(zero) if zero is not None else None,
                      "top_kmh":D(vmax) if vmax is not None else None,
                      "top_window_delta_kmh":x.get("top_window_delta_kmh"),
                      "highest_observed_kmh_not_accepted_terminal":x.get("max_observed_kmh"),
                      "terminal_censored":vmax is None, "limiter_frames":x.get("limiter_frames"),
                      "top_gear":x.get("top_gear"),
                      "top_engine_rpm":x.get("top_engine_rpm"),
                      "deviation_from_paper_is_diagnostic_only":True}
            for metric,obs in (("top_kmh",vmax),("zero_100_s",zero)):
                claimed=ref[key].get(metric) or {}
                v=claimed.get("value")
                if v is not None and type(v) in (int,Decimal) and obs is not None:
                    readings[metric+"_minus_paper_value"]=D(obs-v)
            readers[hz]=readings
        rows[key]={"trim_id":r["trim_id"],"native_rate_readings":readers,
                   "paper_anchors_separate":{k:ref[key].get(k) for k in ("top_kmh","zero_100_s","power_at_rpm","torque_at_rpm")},
                   "road_curve_or_matched_terminal_test":"HOLD_NO_MATCHED_REAL_ROAD_PROTOCOL"}
    return rows

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for flag in ("fuel-native","fuel-seal","chassis","power-native","power-reference"):
        p.add_argument("--"+flag,type=Path,required=True)
        p.add_argument("--"+flag+"-sha256",required=True)
    p.add_argument("--receipt",type=Path,required=True)
    a=p.parse_args()
    try:
        collected={k:receive(getattr(a,k),getattr(a,k+"_sha256")) for k in ("fuel_native","fuel_seal","chassis","power_native","power_reference")}
        need(a.fuel_native_sha256==collected["fuel_seal"]["native_trace_sha256"],"FUEL_RAW_FROZEN_HASH","fuel seal/native trace SHA disagreement")
        result={"schema":"orom.lr129.independent-native-peer-review/1","baseline_commit":BASE,
                "published_predecessor_changed":False,"real_road_or_device_acceptance":False,
                "fuel_audio":fuel_report(collected["fuel_native"],collected["fuel_seal"]),
                "loaded_chassis":chassis_report(collected["chassis"]),
                "powertrain":power_report(collected["power_native"],collected["power_reference"]),
                "input_sha256":{k:getattr(a,k+"_sha256") for k in collected}}
        write_json(a.receipt,result)
        print("8 exact trims in 3 native peer receipts; calibrated real-road equivalence explicitly HELD")
        return 0
    except (ValueError,OSError,KeyError,TypeError,ArithmeticError) as ex:
        print("HOLD:",getattr(ex,"code","PEER_REVIEW"),str(ex),file=sys.stderr)
        return 2

if __name__=="__main__":
    raise SystemExit(main())
