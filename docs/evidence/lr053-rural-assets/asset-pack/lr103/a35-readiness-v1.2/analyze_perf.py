#!/usr/bin/env python3
"""LR-103 deterministic, synthetic-only A/B/A render-scale evidence. Stdlib."""
import argparse
import hashlib
import json
import math
from collections import Counter
import os
from pathlib import Path

BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
ENGINE = "4.6.3"
STOCK_LOCK_SHA = "6768649cd2a090faaa5307567c6c6d8552d9727fe36228e08999fb530755fb42"
SCHEMA = "orom.lr103.synthetic-aba/2"
PROFILE_SCHEMA = "orom.lr103.source-perf-receipt/2"
ROUTES = {"dense_fog", "dense_clear", "drive_crossing", "npc_detour"}
PHASES = ("A0", "B", "A1")
CAPS = (30, 60, 120)
PROVENANCE = "synthetic_generated_no_engine_no_device"
TIMING = "synthetic_monotonic_post_draw_intervals_not_presentation"
THERMAL_AGE_US = 20_000_000
MIN_WINDOW_US = 2_000_000
MAX_WINDOW_US = 30_000_000
MAX_FRAMES = 4000
MAX_TRACES = 40
MAX_FILE = 4_000_000
KEEP_PAIRS = 3
IDENTITY_MAX = 2**31-1
PROTECTED_KEYS = ("audio_enabled", "npc_simulation", "streaming", "fog_original")
RENDER_KEYS = ("cap_fps", "paced_goal_fps", "adaptive", "quality", "display_hz", "framebuffer",
               "physics_ticks_per_second", *PROTECTED_KEYS)
SEVERE_TAILS = ("over_100ms", "over_250ms")
HANDSET_FRAMEBUFFER = (2340, 1080) # official display dimensions; hypothetical full native buffer in calculation

class Refused(ValueError):
    pass

def need(ok, reason):
    if not ok:
        raise Refused(reason)

def integer(v, lo, hi):
    return type(v) is int and lo <= v <= hi

def exact(d, keys, what):
    need(type(d) is dict and set(d) == set(keys), f"{what}: wrong fields or types")

def sha256(b):
    return hashlib.sha256(b).hexdigest()

def git_blob(b):
    return hashlib.sha1(f"blob {len(b)}\0".encode() + b).hexdigest()

def strict_json(path, maximum=MAX_FILE):
    p=Path(os.path.abspath(path))
    need(p.is_file() and not p.is_symlink() and p.resolve() == p and p.stat().st_size <= maximum, "JSON input not bounded regular source")
    def unique(pairs):
        result={}
        for key,value in pairs:
            need(key not in result,"duplicate JSON key: "+key)
            result[key]=value
        return result
    def invalid(token):
        raise Refused("nonfinite JSON token: "+token)
    def finite(token):
        value=float(token)
        need(math.isfinite(value),"nonfinite JSON number")
        return value
    return json.loads(p.read_bytes(),object_pairs_hook=unique,parse_constant=invalid,parse_float=finite)

def canonical(obj):
    return (json.dumps(obj, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False)+"\n").encode("utf-8")

def nearest(a, p):
    need(len(a)>0 and integer(p,1,100),"empty quantile or bad percentile")
    return sorted(a)[(len(a)*p+99)//100-1]

def stock_limits(width, height, quality, adaptive):
    need(all(integer(x,1,8192) for x in (width,height)) and integer(quality,0,2) and type(adaptive) is bool,
         "invalid stock policy input")
    q, s, l=quality, min(width,height), max(width,height)
    base=(680,850,1000)[q]
    scale=base
    if q<2 and adaptive:
        scale=min(scale, (540,720)[q]*1000//s, (1200,1600)[q]*1000//l)
    return {"floor":min(600,scale),"ceiling":scale,"raw_base_milli":base,
            "quantization":"conservative floor to 0.001; exact Godot float differs at most 0.001"}

def frame_stats(frame_us, goal_fps):
    need(type(frame_us) is list and 1<=len(frame_us)<=MAX_FRAMES and
         all(integer(v,1000,10_000_000) for v in frame_us),"bad bounded frame samples")
    need(goal_fps in CAPS and type(goal_fps) is int,"bad profile goal")
    total=sum(frame_us)
    return {"count":len(frame_us),"duration_us":total,
            "mean_interval_us":(total+len(frame_us)//2)//len(frame_us),
            "p50_us":nearest(frame_us,50),"p95_us":nearest(frame_us,95),"p99_us":nearest(frame_us,99),
            "max_us":max(frame_us),
            "synthetic_callback_fps_milli":len(frame_us)*1_000_000_000//total,
            "over_50ms":sum(v>50_000 for v in frame_us),
            "over_100ms":sum(v>100_000 for v in frame_us),
            "over_250ms":sum(v>250_000 for v in frame_us),
            "over_150pct_goal_budget":sum(v*goal_fps>1_500_000 for v in frame_us)}

def lossy_clock_ranges(frames, t):
    need(type(frames) is list and len(frames)<=MAX_FRAMES+1 and 2<=len(frames),"frame count metadata wrong")
    need(all(integer(v,0,10**15) for v in frames) and frames[0]==t,
         "frame origin not matching named phase")
    result=[b-a for a,b in zip(frames,frames[1:])]
    need(all(v>0 for v in result),"duplicate, rewound or reordered frame clock")
    return result

def window(raw, goal_fps):
    exact(raw,("phase","epoch","window","policy_token","render_context","begin_us","frames_us","foreground","panel",
               "paced_goal_confirmed","observed_goal_fps","scale_milli","physics_us","thermal","memory"),"phase")
    need(raw["phase"] in PHASES and all(integer(raw[k],1,IDENTITY_MAX) for k in
         ("epoch","window","policy_token")) and
         integer(raw["begin_us"],0,10**15) and integer(raw["scale_milli"],1,1000) and
         all(type(raw[k]) is bool for k in ("foreground","panel","paced_goal_confirmed")),"phase scalar types")
    f=raw["frames_us"]
    render_context(raw["render_context"])
    need(type(raw["observed_goal_fps"]) is int and
         raw["observed_goal_fps"]==raw["render_context"]["paced_goal_fps"],"phase budget goal not matching capture context")
    intervals=lossy_clock_ranges(f,raw["begin_us"])
    # The common authorized goal sets the budget. A changed row context is held before its stats
    # can qualify; the original goal remains explicit so context contamination cannot alter gates.
    output=frame_stats(intervals,goal_fps)
    need(MIN_WINDOW_US<=output["duration_us"]<=MAX_WINDOW_US and output["count"]>=40,"undersampled phase")
    physics=raw["physics_us"]
    need(type(physics) is list and 3<=len(physics)<=40 and
         all(v is None or integer(v,1,2_000_000) for v in physics),"physics sampling format")
    output["physics_p95_us"]=nearest(physics,95) if all(v is not None for v in physics) else None

    therm=raw["thermal"]
    exact(therm,("status","headroom_milli","sample_us"),"thermal")
    if therm["sample_us"] is None:
        need(therm["status"] is None and therm["headroom_milli"] is None,"unsupported thermal data falsely populated")
    else:
        need(integer(therm["sample_us"],0,f[-1]) and
             (therm["status"] is None or integer(therm["status"],0,6)) and
             (therm["headroom_milli"] is None or integer(therm["headroom_milli"],0,3000)),
             "thermal time or value wrong")
    output["thermal_age_us"]=None if therm["sample_us"] is None else f[-1]-therm["sample_us"]
    output["thermal_status"]=therm["status"]
    output["headroom_milli"]=therm["headroom_milli"]
    output["thermal_ready"]=output["thermal_age_us"] is not None and output["thermal_age_us"]<=THERMAL_AGE_US and \
        therm["status"] is not None and therm["headroom_milli"] is not None and therm["headroom_milli"]>0
    output["clean"]=raw["foreground"] is True and raw["panel"] is False and raw["paced_goal_confirmed"] is True

    mem=raw["memory"]
    exact(mem,("samples","rss_bytes","pss_bytes","engine_static_bytes","renderer_video_bytes"),"memory")
    n=mem["samples"]
    need(integer(n,1,40),"bad memory sample count")
    for key in ("rss_bytes","pss_bytes","engine_static_bytes","renderer_video_bytes"):
        samples=mem[key]
        need(type(samples) is list and len(samples)==n and
             all(v is None or integer(v,1,1<<45) for v in samples),"bad memory series: "+key)
        # Do not reinterpret debug-only zero/unavailable as measured zero.
        output[key+"_peak"]=max(samples) if all(v is not None for v in samples) else None
    need(all(r is None or p is None or p<=r for p,r in zip(mem["pss_bytes"],mem["rss_bytes"])),
         "inconsistent simultaneous RSS/PSS fixture")
    return output, intervals

def render_context(c):
    exact(c,RENDER_KEYS,"pinned render context")
    need(all(type(c[k]) is int and c[k] in CAPS for k in ("cap_fps","paced_goal_fps")) and
         integer(c["quality"],0,2) and integer(c["display_hz"],30,360) and type(c["adaptive"]) is bool and
         type(c["framebuffer"]) is list and len(c["framebuffer"])==2 and
         all(integer(x,1,8192) for x in c["framebuffer"]) and
         all(c[k] is True for k in PROTECTED_KEYS) and
         type(c["physics_ticks_per_second"]) is int and c["physics_ticks_per_second"]==60,
         "scope requires unchanged theatre, physics, AI and original audio/weather")
    need(c["paced_goal_fps"]<=c["cap_fps"] and c["paced_goal_fps"]<=c["display_hz"],
         "unachievable target compared with current owner cap and display metadata")
    return stock_limits(*c["framebuffer"],c["quality"],c["adaptive"])

def settings(c):
    exact(c,(*RENDER_KEYS,"epoch","policy_token"),"trace configuration and ABA identity")
    need(all(integer(c[k],1,IDENTITY_MAX) for k in ("epoch","policy_token")),"invalid ABA identity")
    return render_context({k:c[k] for k in RENDER_KEYS})

def no_worse_ratio(b,key,a,pct):
    # Compare counts normalized by observed wall duration, using integers.
    return b[key]*a["duration_us"]*100 <= a[key]*b["duration_us"]*pct

def evaluate(conditions, stats):
    a0,b,a1=stats
    if not all(x["clean"] for x in stats):
        return "hold_transitional_unpaced_window"
    if not all(x["thermal_ready"] for x in stats):
        return "hold_missing_or_stale_thermal"
    if any(x["thermal_status"]>=2 or x["headroom_milli"]>=850 for x in stats):
        return "hold_thermal_pressure"
    if max(x["headroom_milli"] for x in stats)-min(x["headroom_milli"] for x in stats)>120:
        return "hold_thermal_drift"
    if any(x["physics_p95_us"] is None for x in stats):
        return "hold_missing_physics_monitor"
    goal=conditions["paced_goal_fps"]
    if any(x["physics_p95_us"]*goal>=650_000 for x in stats):
        return "hold_cpu_or_physics_pressure"
    if any(x["p95_us"]*goal<1_150_000 for x in (a0,a1)):
        return "hold_baseline_frame_budget_already_ok"
    if abs(a0["p95_us"]-a1["p95_us"])*100>min(a0["p95_us"],a1["p95_us"])*6:
        return "hold_unstable_baseline_brackets"
    if max(x["duration_us"] for x in stats)*100>min(x["duration_us"] for x in stats)*120:
        return "hold_window_lengths_do_not_match"
    if any(not no_worse_ratio(b,key,a,100) for a in (a0,a1) for key in SEVERE_TAILS):
        return "revert_severe_tail_regression"
    if any(b["p95_us"]*100>a["p95_us"]*92 or b["p99_us"]*100>a["p99_us"]*102 or
           not no_worse_ratio(b,"over_50ms",a,100) or not no_worse_ratio(b,"over_150pct_goal_budget",a,100)
           for a in (a0,a1)):
        return "revert_no_stable_tail_gain"
    if any(x["pss_bytes_peak"] is None or x["rss_bytes_peak"] is None for x in stats):
        return "hold_unmeasured_android_process_memory"
    if any(b[key]*100>min(a0[key],a1[key])*105+16*1024*1024*100 for key in ("pss_bytes_peak","rss_bytes_peak")):
        return "revert_process_memory_regression"
    return "synthetic_pair_eligible_only"

def analyze_trace(t):
    exact(t,("route","visit","pattern","conditions","windows"),"trace")
    need(t["route"] in ROUTES and integer(t["visit"],1,MAX_TRACES) and
         t["pattern"] in ("steady","physics_bound","thermal_hot","thermal_unknown","thermal_stale","no_gain",
                          "surface_rebase","unstable_bracket","memory_pressure","unpaced","missing_pss","auto_floor",
                          "plateau","menu_overlap","cap_above_pace","counter_unavailable","active_stall",
                          "severe_under_p99_100","severe_under_p99_250","context_rebase",
                          "token_rebase","eco_headroom","render_profile_split","raw_triplet_alias"),
         "trace identity")
    c=t["conditions"]
    budget=settings(c)
    windows=t["windows"]
    need(type(windows) is list and len(windows)==3,"exact A/B/A sandwich required")
    captured=[window(x,c["paced_goal_fps"]) for x in windows]
    stats, raw_intervals=map(list,zip(*captured))
    need([x["phase"] for x in windows]==list(PHASES) and
         all(b["begin_us"]>a["frames_us"][-1] and b["window"]>a["window"] for a,b in zip(windows,windows[1:])),
         "overlapping phase clocks or old/reused window serial")
    context={k:c[k] for k in RENDER_KEYS}
    # Intentionally exclude absolute clocks, visit/route IDs, token, epoch, serial, and labels.
    # This detects cloned raw timing; it cannot attest independent physical visits.
    raw_fingerprint=sha256(canonical(raw_intervals))
    a0,b,a1=(x["scale_milli"] for x in windows)
    need(a0==a1 and budget["floor"]<=b<=a0<=budget["ceiling"],"out of exact stock policy bounds")
    area_ref=(c["framebuffer"][0]*a0//1000)*(c["framebuffer"][1]*a0//1000)
    area_trial=(c["framebuffer"][0]*b//1000)*(c["framebuffer"][1]*b//1000)
    if any(w["epoch"]!=c["epoch"] for w in windows):
        result="hold_surface_or_context_epoch_changed"
    elif any(w["policy_token"]!=c["policy_token"] or w["render_context"]!=context for w in windows):
        result="hold_live_render_context_changed"
    elif b==a0 and c["adaptive"] and (c["quality"]==1 or (c["quality"]==0 and a0==budget["floor"])):
        # Eco floor remains explanatory; it does not enable an Eco proposal.
        result="hold_no_stock_scale_headroom"
    elif not c["adaptive"] or c["quality"]!=1:
        result="hold_balanced_adaptive_opt_in_only"
    elif a0-b!=min(60,a0-budget["floor"]):
        result="hold_wrong_single_knob_trial"
    else:
        result=evaluate(c,stats)
    return {"route":t["route"],"visit":t["visit"],"pattern":t["pattern"],"decision":result,
            "cap_fps":c["cap_fps"],"paced_goal_fps":c["paced_goal_fps"],"qualities":{"quality":c["quality"],"adaptive":c["adaptive"]},
            "render_context":context,"scale_milli":[a0,b,a1],"approx_surface_pixels":[area_ref,area_trial,area_ref],
            "ordered_window_identity":{w["phase"]:{"epoch":w["epoch"],"policy_token":w["policy_token"],
                                                  "serial":w["window"]} for w in windows},
            "raw_timing_fingerprint_sha256":raw_fingerprint,"phases":dict(zip(PHASES,stats))}
 
def analyze(doc):
    exact(doc,("schema","provenance","timing_source","baseline","tree","engine_reference",
               "actual_device","traces"),"evidence envelope")
    need((doc["schema"],doc["provenance"],doc["timing_source"],doc["baseline"],doc["tree"],doc["engine_reference"],doc["actual_device"])
         ==(SCHEMA,PROVENANCE,TIMING,BASE,TREE,ENGINE,None),
         "this offline artifact accepts synthetic traces only; do not relabel handset data")
    need(type(doc["traces"]) is list and 1<=len(doc["traces"])<=MAX_TRACES,"raw trace count")
    reports=[analyze_trace(t) for t in doc["traces"]]
    need(len({(t["route"],t["visit"]) for t in reports})==len(reports),"duplicated route visit")
    fingerprints=Counter(r["raw_timing_fingerprint_sha256"] for r in reports)
    # Repetition is meaningful only with complete parity in the stable render context.
    # Opaque visit identities are intentionally *not* in the profile key.
    groups={}
    for r in reports:
        profile=r["render_context"]
        k=(r["route"],tuple(r["scale_milli"][:2]),canonical(profile))
        r["raw_triplet_reused"]=fingerprints[r["raw_timing_fingerprint_sha256"]]>1
        groups.setdefault(k,[]).append(r)
    aggregated=[]
    for (route,scales,_),rs in sorted(groups.items()):
        profile=rs[0]["render_context"]
        wins=sum(r["decision"]=="synthetic_pair_eligible_only" for r in rs)
        eligible=sum(r["decision"]=="synthetic_pair_eligible_only" and not r["raw_triplet_reused"] for r in rs)
        reused=sum(r["raw_triplet_reused"] for r in rs)
        aggregated.append({"route":route,"cap_fps":profile["cap_fps"],"paced_goal_fps":profile["paced_goal_fps"],
                           "stock_trial_scale_milli":list(scales),"render_context":profile,
                           "seen_visits":len(rs),"synthetic_eligible_pairs":wins,
                           "unique_eligible_raw_triplets":eligible,"reused_raw_triplet_rows":reused,
                           "stable_fixture_signal_only":eligible>=KEEP_PAIRS and eligible==len(rs) and reused==0})
    return {"schema":PROFILE_SCHEMA,"source":PROVENANCE,"baseline":BASE,"tree":TREE,"engine_reference":ENGINE,
            "physical_device_verified":False,"independent_physical_visits_verified":False,
            "android_present_verified":False,"actual_gpu_time_verified":False,
            "real_memory_or_thermal_verified":False,"native_patch_activated":False,
            "metrics_keep_unavailable_as_null":True,"results":reports,"repetition":aggregated}

def pin_stock(lockfile, directory):
    contents=Path(lockfile).read_bytes()
    need(sha256(contents)==STOCK_LOCK_SHA,"unknown public source lock")
    lock=strict_json(lockfile,100_000)
    need(lock["commit"]==BASE and lock["tree"]==TREE,"wrong exact stock base")
    source_dir=Path(os.path.abspath(directory))
    need(source_dir.is_dir() and not source_dir.is_symlink() and source_dir.resolve()==source_dir,
         "reference root must be a real directory, not an alias")
    for name,meta in lock["sources"].items():
        p=source_dir/name
        need(p.is_file() and not p.is_symlink() and p.resolve()==p.absolute(),"aliased stock file "+name)
        data=p.read_bytes()
        need((len(data),sha256(data),git_blob(data))==(meta["bytes"],meta["sha256"],meta["git_blob"]),
             "stock file matches neither exact byte nor Git preimage: "+name)
    def require(file,*tokens):
        body=(source_dir/file).read_text()
        for token in tokens: need(token in body,"stock source behavior changed: "+file)
    require("project.godot",'config/features=PackedStringArray("4.6", "Mobile")',
            'renderer/rendering_method="mobile"','window/stretch/mode="canvas_items"','common/physics_ticks_per_second=60')
    require(".github/workflows/android.yml","GODOT_VERSION: '4.6.3'",
            'Validation override: Android Swappy frame pacing disabled only for this x86_64 export',
            'ARM64 delivery: exported earlier with original production frame-pacing defaults')
    require("game/performance_meter.gd","const CAPS := [30,60,120]","RenderingServer.frame_post_draw",
            '"presentation_timing":false')
    require("game/main.gd",'{"quality":1,"fps":0,"show_fps":false,"adaptive":true','if sample_clock>=5.0',
            'Engine.get_frames_per_second()', 'fps<target*0.84','fps>target*0.96','healthy_windows>=3',
            'adaptive_scale-0.06','adaptive_scale+0.035','[22.0,42.0,64.0][q]', 'Viewport.MSAA_2X if q==2')
    require("game/render_budget.gd","BASE_SCALES:=[0.68,0.85,1.0]","SHORT_EDGES:=[540.0,720.0]",
            "LONG_EDGES:=[1200.0,1600.0]","minf(0.60,ceiling)","current/maxf(old_ceiling,.0001)")
    require("game/device_benchmark.gd",'"kind":"owner_operated_shipping_playtest"',
            '"raw_frame_intervals_ms":Array(_intervals)','"thermal":{"available":false','"owner_selected_label_not_automatic_activity_verification"')
    require("game/atmosphere.gd","env.fog_density","rain.multimesh.visible_instance_count", "sunlight.shadow_enabled")
    require("game/world_stream.gd","MAIN_BUDGET_US","finalize_batch_over_budget","main_stage_budget_is_soft")
    return {"stock_commit":BASE,"stock_tree":TREE,"engine":ENGINE,"source_lock_sha256":STOCK_LOCK_SHA,
            "source_files":len(lock["sources"]),"source_bytes":sum(x["bytes"] for x in lock["sources"].values()),
            "stock_held":True,
            "hypothetical_full_buffer":[stock_limits(*HANDSET_FRAMEBUFFER,q,True) for q in range(3)]}

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("trace",type=Path)
    ap.add_argument("--reference",type=Path,required=True)
    ap.add_argument("--lock",type=Path,default=Path(__file__).with_name("stock.lock.json"))
    args=ap.parse_args()
    out=analyze(strict_json(args.trace))
    out["stock"]=pin_stock(args.lock,args.reference)
    print(canonical(out).decode(),end="")

if __name__=="__main__":
    try: main()
    except (Refused,OSError,TypeError,KeyError,IndexError) as e: raise SystemExit("REFUSED: "+str(e)) from None

