#!/usr/bin/env python3
"""Independent frozen A35 v1.2 peer; no GDScript engine, APK, or device."""
import argparse
from collections import Counter
from copy import deepcopy
from fractions import Fraction
import hashlib
from itertools import accumulate
import json
from math import ceil
import os
from pathlib import Path
import re
from subprocess import run
import sys

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OLD="2d133fd14861d00c9dd0dba94a85d64bfc68b8f100a0303076ecce50050d955a"
EXPECTED_STOCK="6768649cd2a090faaa5307567c6c6d8552d9727fe36228e08999fb530755fb42"
RUNTIME_FILES=("game/lr103_perf/a35_frame_windows.gd","game/lr103_perf/a35_render_trial.gd","qa/lr103_trial_contract.gd")

def need(ok, why):
    if not ok: raise RuntimeError(why)
def sha(x): return hashlib.sha256(x).hexdigest()
def git(x): return hashlib.sha1(f"blob {len(x)}\0".encode()+x).hexdigest()
def read(f):
    need(f.is_file() and not f.is_symlink(),"cannot read exact file: "+str(f))
    return f.read_bytes()
def source(text,name):
    m=re.search(r"(?m)^(?:static )?func "+re.escape(name)+r"\(.*?(?=^func |^static func |\Z)",text,flags=re.M|re.S)
    need(m is not None,f"source contract missing {name}"); return m[0]
def sequence(text,*parts):
    offset=-1
    for p in parts:
        offset=text.find(p,offset+1)
        need(offset!=-1,"missing/out-of-order source gate "+p)

def integrity(root,ref,manifest_pin,parser):
    b=read(root/"freeze-manifest.json")
    need(sha(b)==manifest_pin and sha(b)!=OLD,"wrong amended artifact identity")
    m=json.loads(b)
    expected=m["candidate_files"]
    paths={str(f.relative_to(root)) for f in root.rglob("*") if f.is_file()}
    need(paths==set(expected)|{"freeze-manifest.json"},"unexpected staged file")
    files={}
    for k,v in expected.items():
        z=read(root/k); files[k]=sha(z)
        need((len(z),files[k])==(v["bytes"],v["sha256"]),"bad frozen file "+k)
    seed=read(root/"stock.lock.json")
    need(sha(seed)==EXPECTED_STOCK,"stock source lock changed from exact #90")
    stock=json.loads(seed)
    need(stock["commit"]==BASE and stock["tree"]==TREE,"wrong exact public provenance")
    for k,v in stock["sources"].items():
        z=read(ref/k)
        need((len(z),sha(z),git(z))==(v["bytes"],v["sha256"],v["git_blob"]),"stock byte preimage differs: "+k)
    env=os.environ|{"LR103_REFERENCE":str(ref),"PYTHONPATH":str(parser),"PYTHONDONTWRITEBYTECODE":"1"}
    normal=run([sys.executable,"-B","test_perf.py"],cwd=root,env=env,check=True,capture_output=True)
    amt=re.search(rb"Ran (\d+) tests",normal.stdout+normal.stderr)
    need(amt is not None,"no authored unit receipt")
    for mode in ("-IB","-IOB"):
        replay=run([sys.executable,mode,"analyze_perf.py","fixtures/synthetic-aba.json","--reference",str(ref)],
                   cwd=root,env=env,check=True,capture_output=True)
        need(replay.stdout==read(root/"source-replay.json"),"raw replay mismatch")
    for mode in ("-IB","-IOB"):
        checked=run([sys.executable,mode,"qa/replay_source_guards.py"],cwd=root,env=env,check=True,capture_output=True)
        need(checked.stdout==read(root/"qa/source-guards-replay.json"),"authored source-only fragment replay mismatch")
    maker=run([sys.executable,"-B","generate_fixtures.py"],cwd=root,env=env,check=True,capture_output=True)
    need(maker.stdout==read(root/"fixtures/synthetic-aba.json"),"raw generator drift")
    run([sys.executable,"-B",str(parser/"bin/gdparse"),*RUNTIME_FILES],cwd=root,env=env,check=True,capture_output=True)
    return {"source_files":len(stock["sources"]),"source_bytes":sum(s["bytes"] for s in stock["sources"].values()),
            "authored_files":len(paths),"bytes":len(b)+sum((root/p).stat().st_size for p in expected),
            "authored_test_suites":int(amt[1]),"exact_normal_and_optimized":True,"standalone_syntax_files":3,
            "hashes":dict(sorted(files.items()))}

def experimental(root):
    sys.path.insert(0,str(root))
    import analyze_perf as a
    raw=json.loads(read(root/"fixtures/synthetic-aba.json")); rep=json.loads(read(root/"source-replay.json"))
    checked=0; intervals=0; tail=0
    for sample,analyzed in zip(raw["traces"],rep["results"],strict=True):
        hz=sample["conditions"]["paced_goal_fps"]
        for w,x in zip(sample["windows"],("A0","B","A1"),strict=True):
            timestamps=w["frames_us"]
            src=[t-s for s,t in zip(timestamps,timestamps[1:])]
            ordered=sorted(src)
            def pct(k): return ordered[ceil(Fraction(k,100)*len(src))-1]
            expected={"count":len(src),"duration_us":timestamps[-1]-timestamps[0],
                      "p50_us":pct(50),"p95_us":pct(95),"p99_us":pct(99),"max_us":max(src),
                      "over_50ms":sum(v>50_000 for v in src),"over_100ms":sum(v>100_000 for v in src),
                      "over_250ms":sum(v>250_000 for v in src),"over_150pct_goal_budget":sum(v*hz>1_500_000 for v in src)}
            need(all(analyzed["phases"][x][k]==v for k,v in expected.items()),"independent numeric witness unequal")
            checked+=len(expected); intervals+=len(src); tail+=4
    baseline=[x for x in raw["traces"] if x["route"]=="dense_fog" and x["pattern"]=="steady"]
    envelope=lambda selected: raw|{"traces":selected}
    pos=a.analyze(envelope(deepcopy(baseline)))
    need(len(baseline)==3 and any(x["stable_fixture_signal_only"] for x in pos["repetition"]),
         "exact three even context visits should count")
    observed=[]
    for v in ({"framebuffer":[1920,1080]}, {"framebuffer":[1080,2340]}, {"display_hz":60},
              {"cap_fps":120}, {"paced_goal_fps":30}, {"framebuffer":[1920,1080],"display_hz":60}):
        t=deepcopy(baseline)
        t[2]["conditions"].update(v)
        for w in t[2]["windows"]:
            w["render_context"].update(deepcopy(v))
            if "paced_goal_fps" in v: w["observed_goal_fps"]=v["paced_goal_fps"]
        result=a.analyze(envelope(t))
        need(sorted(g["seen_visits"] for g in result["repetition"])==[1,2] and
             not any(g["stable_fixture_signal_only"] for g in result["repetition"]),
             "mixed live framebuffers/refresh/caps qualified as repeat "+str(v))
        observed.append("repetition parked on different profile: "+str(v))
    for field,value in (("display_hz",60),("framebuffer",[1920,1080]),("cap_fps",120),("paced_goal_fps",30)):
        t=deepcopy(baseline[0]); t["windows"][1]["render_context"][field]=value
        if field=="paced_goal_fps":t["windows"][1]["observed_goal_fps"]=value
        need(a.analyze_trace(t)["decision"]=="hold_live_render_context_changed","mid-bracket profile mismatch")
        observed.append("mid-bracket context mismatch: "+field)
    for k,v in (("policy_token",1),("epoch",9)):
        t=deepcopy(baseline[0]);t["windows"][1][k]+=v
        need(a.analyze_trace(t)["decision"].startswith("hold_"),"mid-bracket token/epoch changed")
        observed.append("mid-bracket "+k+" changed")
    goal_alias=deepcopy(baseline[0]); goal_alias["windows"][1]["observed_goal_fps"]=30
    try:a.analyze_trace(goal_alias)
    except a.Refused:observed.append("raw observer goal disagrees with the budget context")
    else:raise RuntimeError("scaled callback metadata borrowed wrong pacing goal")
    reordered=deepcopy(baseline[0]); reordered["windows"][2]["window"]=reordered["windows"][1]["window"]
    try: a.analyze_trace(reordered)
    except a.Refused: observed.append("ABA rejects non-increasing window serial")
    else: raise RuntimeError("ABA accepted duplicate window serial")
    s=deepcopy(baseline[0]);s["conditions"].update(quality=0,framebuffer=[1280,720])
    for w,scale in zip(s["windows"],[680,620,680]):
        w["render_context"].update(quality=0,framebuffer=[1280,720]);w["scale_milli"]=scale
    need(a.analyze_trace(s)["decision"]=="hold_balanced_adaptive_opt_in_only","non-Balanced trial allowed")
    observed.append("Eco adaptive resolution headroom does not authorize trial")
    long=[]
    for delay in (110_000,300_000):
        t=deepcopy(baseline[0])
        for w,spikes in zip(t["windows"],([70000,71000],[delay],[70000,71000]),strict=True):
            ts=w["frames_us"]
            frame=[b-a_ for a_,b in zip(ts,ts[1:])]
            frame[:len(spikes)]=spikes
            w["frames_us"]=list(accumulate([w["begin_us"],*frame]))
            w["thermal"]["sample_us"]=w["frames_us"][-1]-10_000
        h=a.analyze_trace(t); bb=h["phases"]["B"];a0=h["phases"]["A0"]
        need(bb["p99_us"]<a0["p99_us"] and bb["over_50ms"]<a0["over_50ms"] and
             bb["over_100ms"]==1 and bb["over_250ms"]==int(delay>250000) and
             h["decision"]=="revert_severe_tail_regression","single worst frame can hide under improved percentile")
        long.append({"injected_stall_us":delay,"B_p99_us":bb["p99_us"],"A0_p99_us":a0["p99_us"],"B_over_50ms":bb["over_50ms"],
                     "B_over_100ms":bb["over_100ms"],"B_over_250ms":bb["over_250ms"]})
    variants=[deepcopy(baseline[0]) for _ in range(3)]
    for i,t in enumerate(variants,1):
        t["visit"]=i;t["conditions"]["epoch"]+=i;t["conditions"]["policy_token"]+=i
        for w in t["windows"]:
            w["frames_us"]=[v+i*100_000_000 for v in w["frames_us"]]
            w["begin_us"]+=i*100_000_000;w["thermal"]["sample_us"]+=i*100_000_000
            w["epoch"]+=i;w["window"]+=i;w["policy_token"]+=i
    cl=a.analyze(envelope(variants[::-1]))
    need(not any(z["stable_fixture_signal_only"] for z in cl["repetition"]) and
         all(z["raw_triplet_reused"] for z in cl["results"]),"absolute-clock and label aliases create repeat")
    observed.append("retimestamped/case-renamed clones fail independent visitor count")
    for decision in ("native_patch_activated","physical_device_verified","android_present_verified",
                    "actual_gpu_time_verified","independent_physical_visits_verified","real_memory_or_thermal_verified"):
        need(rep[decision] is False,"physical evidence overclaim "+decision)
    return {"synthetic_traces":len(raw["traces"]),"intervals":intervals,"independent_numeric_fields":checked,
            "independent_p99_tail_fields":tail,"extra_refusal_controls":observed,"severe_spikes_under_p99":long}


def runtime_source(root,helper):
    code=read(helper)
    helper_sha="7fec65eceded3ea2d7210672d05553d4df99dba6d6c70ff86c9d1485436aa0e0"
    need(sha(code)==helper_sha,"changed legacy translation-only helper")
    # Existing bounded pure-fragment translator is infrastructure, never native evidence.
    import importlib.util
    sp=importlib.util.spec_from_file_location("prior_gd_fragment_reader",helper)
    mod=importlib.util.module_from_spec(sp); sp.loader.exec_module(mod)
    ob,tr,_=RUNTIME_FILES
    observer=read(root/ob).decode(); trial=read(root/tr).decode()
    for s in (observer,trial):
        need(not re.search(r"(?:Engine\.max_fps|scaling_3d_scale|Engine\.physics_ticks_per_second|fog_density)\s*=|FileAccess\.|DirAccess\.|HTTPClient|set_capture_enabled\(",s),
             "protected render/game state or private file writes present")
    sequence(source(trial,"observe"),"_sample_shape(row)","serial != _expected_window",
             'row["context"] != _plan["context"]','row["scale"] != expected_scale',"_expected_window = 0")
    sequence(source(trial,"_sample_shape"),'row["observed_goal_fps"] != row["context"]["paced_goal_fps"]',
             'row["presentation_timing"]','row["gpu_completion_timing"]')
    need('"observed_goal_fps": _goal' in source(observer,"_emit_window"),"measured goal not in relay output")
    sequence(source(trial,"observe"),"_no_worse_severe(row",'"intervention_severe_tail_no_automatic_raise"',
             '"restore_hint"','_no_worse_severe(_intervention')
    need("_max_window" not in source(trial,"_forget") and "_max_lease" not in source(trial,"_forget"),
         "cleared request anti-replay high-water")
    governor=mod.translate(trial,"governor",
      ["_shape","_bounded","balanced_budget","_profile_shape","_notice","_forget","arm","expect_window",
       "interrupt_window","cancel","_sample_shape","_blocked","observe","_no_worse_severe","_compare"])
    # Only bind is engine-dependent; remove its unused preload declaration for fragment execution.
    draft=re.sub(r"^const STOCK_METER := preload\(.*\)\n","",observer,flags=re.M)
    meter=mod.translate(draft,"observer",["request","invalidate","_stop","_foreground","_seen","_emit_window"])
    def profile(**extras):
        return mod.wrap({"cap_fps":120,"paced_goal_fps":60,"display_hz":120,"framebuffer":mod.Vec(2340,1080),
            "adaptive":True,"quality":1,"audio_enabled":True,"npc_simulation":True,"streaming":True,
            "fog_original":True,"physics_ticks_per_second":60,"policy_token":420}|extras)
    def req(lease=100,epoch=200):
        return mod.wrap({"lease":lease,"epoch":epoch,"route":"dense_fog","context":profile(),"stock_scale":666})
    def sample(serial,scale=666,lease=100,epoch=200,fast=False,sev=0,ext=0,goal=60):
        begin=50_000_000+serial*4_000_000; end=begin+2_500_000
        return mod.wrap({"lease":lease,"epoch":epoch,"route":"dense_fog","window":serial,"begin":begin,"end":end,
          "scale":scale,"context":profile(),"complete":True,"foreground":True,"panel":False,"pace_confirmed":True,
          "stats":{"count":132,"duration_us":2500000,"p95_us":20300 if fast else 24100,
                   "p99_us":25300 if fast else 31200,"over_50ms":2,"over_100ms":sev,"over_250ms":ext,
                   "over_150pct_goal_budget":3},"thermal":{"sample_us":end-1000,"status":0,"headroom_milli":420},
          "pss_peak":700_000_000,"rss_peak":890_000_000,"physics_us":6000,"draw_index_gaps":0,
          "timing_source":"monotonic_rendering_server_frame_post_draw","presentation_timing":False,
          "gpu_completion_timing":False,"observed_goal_fps":goal})
    checks=[]
    def check(value, why):
        need(value,why);checks.append(why)
    g=governor()
    check(g.arm(req())["action"]=="hold","default plan off")
    check(g.arm(req(),True)["action"]=="await","fresh Balanced-only lease")
    check(g.observe(sample(21),True)["action"]=="hold","unreserved sample never consumed")
    check(g.expect_window(100,200,21,True)["window"]==21,"precise observer serial accepted")
    check(g.observe(sample(21,goal=30),True)["action"]=="hold","stale calculated 30 goal cannot masquerade as 60")
    missing=sample(21);missing.pop("observed_goal_fps")
    check(g.observe(missing,True)["action"]=="hold","missing observer goal cannot qualify")
    forged=sample(21);forged["gpu_completion_timing"]=True
    check(g.observe(forged,True)["action"]=="hold","callback is not claimed GPU completion")
    check(g.observe(sample(21),True)["requested_scale_milli"]==606,"fresh sample still consumes exact reserved serial")
    check(g.expect_window(100,200,21,True)["action"]=="hold","used serial cannot reopen")
    check(g.expect_window(100,200,22,True)["window"]==22,"next phase reserve")
    check(g.interrupt_window("old interruption",100,200,21)["action"]=="hold","late interrupt cannot kill new sample")
    check(g.cancel(99,200)["action"]=="hold","stale lease cannot close plan")
    changed=sample(22,606,fast=True);changed["context"]["display_hz"]=60
    check(g.observe(changed,True)["action"]=="release","same serial observed changed refresh retires plan without scale")
    check(g.arm(req(100),True)["action"]=="hold","retired lease cannot be reopened")
    check(g.arm(req(101,201),True)["action"]=="await","fresh independent lease and epoch")
    check(g.expect_window(101,201,22,True)["action"]=="hold","serial high-water persists across plans")
    check(g.expect_window(101,201,23,True)["window"]==23,"fresh A0 serial")
    check(g.observe(sample(23,lease=101,epoch=201),True)["requested_scale_milli"]==606,"fresh A0 exact")
    check(g.expect_window(101,201,24,True)["window"]==24,"fresh intervention serial")
    danger=g.observe(sample(24,606,lease=101,epoch=201,fast=True,sev=1,ext=1),True)
    check(danger["requested_scale_milli"]==0 and danger["reason"]=="intervention_severe_tail_no_automatic_raise",
          "new severe under better p99 releases without restore hint")
    check(g.cancel(101,201)["action"]=="hold","released plan cannot restore old setting")
    check(g.arm(req(102,202),True)["action"]=="await","third independent lease")
    g.expect_window(102,202,25,True)
    check(g.observe(sample(25,lease=102,epoch=202,sev=1),True)["action"]=="trial_hint","A0 severe counts known")
    g.expect_window(102,202,26,True)
    check(g.observe(sample(26,606,lease=102,epoch=202,fast=True,sev=1),True)["action"]=="restore_hint",
          "no new severe count against first bracket")
    g.expect_window(102,202,27,True)
    final=g.observe(sample(27,lease=102,epoch=202),True)
    check(final["requested_scale_milli"]==0 and final["reason"]=="returned_bracket_severe_tail_gain_refused",
          "A1 confirms severe relative regression, forbids retain")
    o=meter()
    o._meter=mod.wrap({"foreground":True,"enabled":False,"capture_enabled":True})
    check(o.request(100,200,55,2_000_000,60,True),"passive observer starts frame window")
    check(not o.invalidate(100,200,54,mod.S("late")),"wrong prior observer cancel did not retire window")
    tick=9_000_000; draw=0
    o._seen(20.0,tick,draw)
    for delay in [20_000]*42+[300_000]+[20_000]*50:
        tick+=delay;draw+=1
        o._seen(delay/1000,tick,draw)
    check(len(o.window_ready.calls)==1,"bounded observer emitted one packet")
    z=o.window_ready.calls[0][0]
    check(z["stats"]["over_250ms"]==1 and z["stats"]["over_100ms"]==1 and z["observed_goal_fps"]==60,
          "raw active 300 ms preserved with exact budget goal")
    check(not z["presentation_timing"] and not z["gpu_completion_timing"],"observer measures callbacks only")
    check(o.request(100,200,57,2_000_000,30,True),"fresh observer serial uses distinct pace")
    o._foreground(False)
    check(o.window_interrupted.calls[-1][-3:]==(100,200,57),"foreground stop reports exact owner tuple")
    check(not o.request(100,200,57,2_000_000,30,True),"stopped observer serial cannot be reused")
    return {"controls":len(checks),"checks":checks,"restricted_gdscript_fragment_source_policy_only":True,
            "translation_helper_sha256":helper_sha,"native_engine_executed":False}

if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("package",type=Path)
    cli.add_argument("reference",type=Path)
    cli.add_argument("--manifest",required=True)
    cli.add_argument("--parser",type=Path,required=True)
    cli.add_argument("--prior-helper",type=Path,required=True)
    a=cli.parse_args()
    root=a.package.resolve()
    x={"schema":"orom.lr103.a35-v12-independent/1","status":"ACCEPT_SOURCE_ONLY","Godot_started":False,
       "real_A35_metrics":False,"writes_shipping_game":False,"independent_manifest":a.manifest,
       "exact_source":integrity(root,a.reference.resolve(),a.manifest,a.parser.resolve()),
       "portable_comparisons":experimental(root),"source_lifecycle":runtime_source(root,a.prior_helper.resolve())}
    for name,h in x["exact_source"]["hashes"].items():
        need(sha(read(root/name))==h,"author source mutated during peer")
    print(json.dumps(x,sort_keys=True,indent=2,ensure_ascii=False))

