#!/usr/bin/env python3
"""Offline bridge for exact stock DeviceBenchmark v1 JSON, never a device claim."""
import argparse
from math import isfinite
from pathlib import Path
from analyze_perf import BASE, ENGINE, Refused, canonical, integer, need, strict_json

MODE="monotonic_rendering_server_frame_post_draw"
SCENARIOS={"walking_running","swimming","village_drive","residents","interior","landscape",
           "weather_night","phone","sustained"}
MAX_CAPTURE=40000

def ingest(d):
    need(type(d) is dict and type(d.get("version")) is int and d["version"]==1 and
         d.get("kind")=="owner_operated_shipping_playtest" and
         d.get("scenario_source")=="owner_selected_label_not_automatic_activity_verification",
         "not the exact stock shipping benchmark schema")
    need(d.get("scenario") in SCENARIOS and d.get("timing_source")==MODE and type(d.get("presentation_frame_timing")) is dict and
         d["presentation_frame_timing"].get("available") is False,"unrecognized timing provenance")
    cap=d.get("initial_state",{}).get("settings",{}).get("effective_frame_cap")
    need(type(cap) is int and cap in (30,60,120),"stock initial configured cap not recorded")
    build=d.get("build",{})
    need(type(build) is dict and build.get("source_commit")==BASE and build.get("embedded_build_info") is True,
         "no exact #90 embedded build identity; cannot attribute raw timings to this cut")
    claimed_device=d.get("device",{})
    need(type(claimed_device) is dict and
         claimed_device.get("renderer")=="mobile" and claimed_device.get("rendering_driver")=="vulkan" and
         claimed_device.get("platform")=="Android" and claimed_device.get("architecture")=="arm64" and
         claimed_device.get("engine")==ENGINE+"-stable (official)" and
         claimed_device.get("physical_device_independently_verified") is False,
         "renderer/engine evidence not the historical exact shipping profile")
    a=d.get("raw_frame_intervals_ms")
    b=d.get("raw_settings_menu_flags")
    need(type(a) is list and type(b) is list and 1<=len(a)==len(b)<=MAX_CAPTURE and
         all(type(v) in (float,int) and isfinite(v) and 1.0<=v<=10000.0 for v in a) and
         all(type(v) is int and v in (0,1) for v in b),"invalid raw timing or policy flags")
    # Cut neither long active samples nor in-game autosave. Keep menu in its own series.
    cooked=[round(x*1000) for x in a]
    frames={name:[x for x,flag in zip(cooked,b) if flag==i]
            for i,name in enumerate(("gameplay","menu"))}
    def measure(raw):
        if not raw: return {"available":False,"count":0}
        # analyzer's bounded trial arrays are smaller; stock v1 allows up to 40k.
        n=len(raw); ordered=sorted(raw); total=sum(raw)
        return {"available":True,"count":n,"duration_us":total,
                "mean_interval_us":(total+n//2)//n,
                "p50_us":ordered[(n*50+99)//100-1],"p95_us":ordered[(n*95+99)//100-1],
                "p99_us":ordered[(n*99+99)//100-1],"max_us":ordered[-1],
                "callback_fps_milli":n*1000000000//total,
                "over_50ms":sum(x>50000 for x in raw),"over_100ms":sum(x>100000 for x in raw),
                "over_250ms":sum(x>250000 for x in raw),"over_150pct_configured_cap_budget":sum(x*cap>1500000 for x in raw)}
    for key in ("peak_sampled_engine_static_bytes","peak_sampled_reported_video_bytes"):
        need(d.get(key) is None or integer(d.get(key),0,1<<45),"invalid stock memory counter")
    def positive(key):
        v=d.get(key)
        return v if integer(v,1,1<<45) else None
    need(type(d.get("configuration_changed")) is bool,"configuration trace flag absent")
    return {"schema":"orom.lr103.stock-v1-timing-import/1","exact_source_commit":BASE,
            "origin":"unattested_owner_capture_bytes_or_fixture_not_a_validated_device_run",
            "observable_route_verified":False,"stock_scenario_label":d["scenario"],
            "configuration_changed":d["configuration_changed"],"paired_candidate_eligible":False,
            "reason":"single run, owner scenario label, no independent device/thermal/presentation/counter attestations",
            "stock_configured_cap":cap,"frame_timing_source":MODE,"display_present_verified":False,
            "gpu_completion_verified":False,"physical_device_verified":False,
            "engine_static_bytes_peak":positive("peak_sampled_engine_static_bytes"),
            "renderer_reported_video_bytes_peak":positive("peak_sampled_reported_video_bytes"),
            "android_process_rss_peak":None,"android_process_pss_peak":None,"native_thermal":None,
            "gameplay":measure(frames["gameplay"]),"menu":measure(frames["menu"])}

if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("report",type=Path)
    args=ap.parse_args()
    try: print(canonical(ingest(strict_json(args.report,4*1024*1024))).decode(),end="")
    except (Refused,OSError,TypeError,KeyError,IndexError,AttributeError) as e: raise SystemExit("REFUSED: "+str(e)) from None

