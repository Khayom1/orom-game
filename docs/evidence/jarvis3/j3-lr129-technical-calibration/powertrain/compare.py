#!/usr/bin/env python3
"""Read the native receipt and evaluate a predeclared investigative screen, not road acceptance."""
import argparse
import json
from pathlib import Path
import math

from run import BASE, ENGINE, ENGINE_SHA, PINS, TRIMS, PLAN_SHA, digest, need


def delta(ref, sim, unit, floor, relative):
    if ref is None or sim is None:
        return {"published_value":ref,"native_value":sim,"unit":unit,"state":"HOLD_NO_NUMERIC_PAIR"}
    band = max(floor, abs(ref)*relative)
    diff = sim-ref
    return {"published_value":ref,"native_value":sim,"unit":unit,"delta_native_minus_reference":round(diff,5),
            "materiality_band":round(band,5),"state":"INSIDE_INVESTIGATIVE_BAND" if abs(diff)<=band else
            "OUTSIDE_INVESTIGATIVE_BAND"}


def analyze(base=BASE):
    source = base/"reference_matrix.json"
    receipt = base/"native_receipt.json"
    plan_path = base/"plan.json"
    need(digest(plan_path)==PLAN_SHA,"not the sealed plan")
    plan = json.loads(plan_path.read_bytes())
    refs = json.loads(source.read_bytes())
    native = json.loads(receipt.read_bytes())
    need(native["schema"]=="orom.lr129.detached_powertrain_receipt/1"
         and native["owner_request"]==plan["owner_request"] and native["engine"]==ENGINE
         and native["engine_sha256"]==ENGINE_SHA and native["input_sha256"]==PINS
         and native["same_result_native_replays"]==2 and refs["baseline_commit"]=="b6a011458cda6d88faa7b4540b2dc9a8e040f846"
         and set(native["observations"])==set(refs["models"])==set(TRIMS),"pinned comparison input")
    g=plan["gates"]
    out={"schema":"orom.lr129.powertrain.materiality_screen/1","source_matrix_sha256":digest(source),
         "native_receipt_sha256":digest(receipt),"sealed_plan_sha256":PLAN_SHA,"policy":"diagnostic_only",
         "road_performance_accepted":False,"physical_correction_applied":False,"models":{},"sensitivity":{}}
    for name,trim in TRIMS.items():
        n, r = native["observations"][name],refs["models"][name]
        need(n["trim_id"]==trim==r["trim_id"],"exact trim")
        v, w = n["at_hz"]["60"],n["at_hz"]["120"]
        gears=r["gear_source"]
        cs=n["native_powertrain"]
        needed_ratio={"gear_ratios":("candidate_ratios","ratio"),"reverse_ratio_magnitude":("candidate_reverse","ratio"),
                      "final_drive":("candidate_final","ratio"),"transfer_high":("candidate_transfer_high","ratio")}
        ratio_screen={}
        for k,(key,unit) in needed_ratio.items():
            rv=gears.get(key)
            nv=cs[k]
            if type(rv) is list:
                need(type(nv) is list and len(rv)==len(nv),"gear counts do not match")
                ratio_screen[k]=[delta(s,t,unit,.008,.003) for s,t in zip(rv,nv)]
            else:
                ratio_screen[k]=delta(rv,nv,unit,.008,.003)
        rate_acceleration_delta=abs(v["zero_100_s"]-w["zero_100_s"])
        rate_terminal_delta=abs(v["top_kmh"]-w["top_kmh"]) if v["top_kmh"] is not None and w["top_kmh"] is not None else None
        out["models"][name]={
            "trim_id":trim,
            "road_claim":"HOLD_MISSING_MATCHED_FACTORY_TEST_CONDITIONS",
            "at_60_hz":{
                "zero_100_s":dict(evidence_class=r["zero_100_s"]["classification"],
                    **delta(r["zero_100_s"]["value"],v["zero_100_s"],"s",g["reference_zero_100_s_abs_floor"],g["reference_zero_100_s_relative"])),
                "top_kmh":dict(evidence_class=r["top_kmh"]["classification"],
                    **delta(r["top_kmh"]["value"],v["top_kmh"],"km/h",g["reference_top_kmh_abs_floor"],g["reference_top_kmh_relative"])),
                "terminal_gear":v["top_gear"],"terminal_engine_rpm":v["top_engine_rpm"],
                "terminal_shaft_rpm":v["top_shaft_rpm"],"terminal_wheel_rad_s":v["top_wheel_rad_s"],
                "tire_rolling_radius_m":v["tire_rolling_radius_m"],"mass_kg":v["mass_kg"]},
            "between_hz":{
                "0–100_absolute_delta_s":round(rate_acceleration_delta,5),
                "0–100_within_repeatability_band":rate_acceleration_delta<=g["native_rate_zero_100_s_max_delta"],
                "terminal_speed_absolute_delta_kmh":None if rate_terminal_delta is None else round(rate_terminal_delta,5),
                "terminal_speed_within_repeatability_band":rate_terminal_delta is not None and rate_terminal_delta<=g["native_rate_top_kmh_max_delta"],
                "terminal_gear_60_120":[v["top_gear"],w["top_gear"]]},
            "ratio_screen_only":ratio_screen,
            "published_power_at_rpm":r["power_at_rpm"]["value"],
            "published_torque_at_rpm":r["torque_at_rpm"]["value"],
            "native_rated_power_at_rpm":[cs["power_kw_at_rated_power_rpm"],cs["rated_power_rpm"]],
            "native_rated_torque_at_rpm":[cs["peak_nm_at_rated_torque_rpm"],cs["rated_torque_rpm"]],
            "native_curve_status":"HOLD_NO_EXACT_PUBLISHED_FULL_DYNO_CURVE",
        }
    for model,cases in native["diagnostics"].items():
        baseline=native["observations"][model]["at_hz"]["60"]
        term = baseline["top_kmh"]
        row={}
        for case, b in cases.items():
            end=b["top_kmh"]
            row[case]={"terminal_kmh":end,
                       "top_delta_vs_baseline_kmh":round(end-term,5) if end is not None and term is not None else None,
                       "accel_delta_vs_baseline_s":round(b["zero_100_s"]-baseline["zero_100_s"],5),
                       "last_gear":b["top_gear"],"last_shaft_rpm":b["top_shaft_rpm"],"last_engine_rpm":b["top_engine_rpm"],
                       "extra_crank_loss_nm":b["extra_crank_loss_nm"],"cda_m2":b["cda_m2"]}
        out["sensitivity"][model]=row
    return out


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--capture",type=Path)
    args=p.parse_args()
    result=analyze()
    b=(json.dumps(result,sort_keys=True,ensure_ascii=False,allow_nan=False,indent=2)+"\n").encode()
    if args.capture:
        with args.capture.open("xb") as f:
            f.write(b)
    else:
        need((BASE/"comparison.json").read_bytes()==b,"frozen comparison screen does not match")
    print("PASS", len(result["models"]), "exact staged trim screens; no road certification")


if __name__=="__main__":
    main()
