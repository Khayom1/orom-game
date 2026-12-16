#!/usr/bin/env python3
"""Independent A35 v1.1 source peer: Python behavior and restricted GDScript fragments, no engine."""
import argparse
import ast
from collections import Counter
from copy import deepcopy
from fractions import Fraction
import hashlib
import io
from itertools import accumulate, product
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import tokenize

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
MANIFEST="2d133fd14861d00c9dd0dba94a85d64bfc68b8f100a0303076ecce50050d955a"
KINDS=("p50_us","p95_us","p99_us")


def need(ok,why):
    if not ok:raise ValueError(why)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def git(b):
    return hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()


class D(dict):
    def has(self,k):return k in self
    def size(self):return len(self)
    def is_empty(self):return not self
    def duplicate(self,deep=False):return wrap(deepcopy(self)) if deep else D(self)


class A(list):
    def size(self):return len(self)
    def is_empty(self):return not self
    def duplicate(self):return A(self)


class S(str):
    def length(self):return len(self)
    def is_empty(self):return not self
    def left(self,n):return S(self[:n])


class Vec:
    def __init__(self,x,y):self.x=x;self.y=y
    def __eq__(self,other):return type(other) is Vec and (self.x,self.y)==(other.x,other.y)
Vec.ZERO=Vec(0,0)


class Sig:
    def __init__(self):self.calls=[]
    def emit(self,*args):self.calls.append(args)


def wrap(x):
    if type(x) is dict:return D((k,wrap(v)) for k,v in x.items())
    if type(x) is list:return A(map(wrap,x))
    if type(x) is str:return S(x)
    return x


def is_gd(x,t):
    return type(x) is t


def translate(gd,kind,names):
    # Bounded parser for approved pure decision/timing fragments, not general GDScript.
    gs=re.sub(r"\\\s*\n[ \t]*"," ",gd)
    lines=[]
    pending="";depth=0
    for line in gs.splitlines():
        if not pending:pending=line
        else:pending+=" "+line.strip()
        base=re.sub(r'"[^"]*"',"",line.split("#",1)[0])
        depth+=sum(base.count(ch) for ch in "([{")-sum(base.count(ch) for ch in ")]}")
        if depth==0:
            lines.append(pending)
            pending=""
    need(not pending and depth==0,"uncharted continuation")
    fields={};constants={};blocks={};active=None
    for ln in lines:
        if not ln.strip() or ln.lstrip().startswith("#") or ln.startswith(("extends ","signal ")):continue
        if ln.startswith("const "):
            m=re.fullmatch(r"const (\w+) := (.*?)\s*(?:#.*)?",ln);need(m is not None,ln);constants[m[1]]=m[2]
        elif ln.startswith("var "):
            m=re.fullmatch(r"var (\w+)(?:\s*:\s*[\w\[\]]+)?(?:\s*:?=\s*(.*))?",ln);need(m is not None,ln);fields[m[1]]=m[2] or "null"
        elif m:=re.fullmatch(r"(static )?func (\w+)\((.*)\) -> \w+:",ln):
            active=m[2]
            if active not in names:continue
            params=[]
            for q in m[3].split(",") if m[3] else []:
                z=re.fullmatch(r"\s*(\w+):\s*[\w.]+(?:\s*=\s*(.*))?\s*",q)
                need(z is not None,q);params.append([z[1],z[2]])
            blocks[active]=[m[1],params,[]]
        elif active in names:
            i=len(ln)-len(ln.lstrip("\t"));need(i>0,ln); body=ln[i:]
            m=re.fullmatch(r"var (\w+)(?:\s*:\s*[\w\[\]]+)?\s*:?=\s*(.*)",body)
            if m:body=m[1]+" = "+m[2]
            body=re.sub(r"^for (\w+): \w+ in ",r"for \1 in ",body)
            blocks[active][2].append((i,body))
    scope=set(constants)|set(fields)|set(names)|{"window_interrupted","window_ready"}
    def cv(line,ctx):
        line=re.sub(r'(\w+(?:\[[^\]]+\])*) is (int|bool|Dictionary|String|Vector2i)\b',r'is_gd(\1,\2)',line)
        tokens=[];pre=""
        for t in tokenize.generate_tokens(io.StringIO(line).readline):
            k=t.string
            if t.type==tokenize.NAME and pre!=".":
                if k in ctx:k="self."+k
                else:k={"true":"True","false":"False","null":"None","String":"S","Vector2i":"Vec",
                        "Dictionary":"D","PackedInt64Array":"A","mini":"min","maxi":"max",
                        "float":"float","floori":"floor","ceili":"ceil","absi":"abs","absf":"abs"}.get(k,k)
            tokens.append((t.type,k));pre=t.string
        return tokenize.untokenize(tokens).rstrip()
    code=["class Gov:"]+["    "+k+" = "+cv(v,set()) for k,v in constants.items()]+["    def __init__(self):"]
    for k,v in fields.items():code.append("        self."+k+" = "+cv(v,scope))
    if kind=="observer":code+=["        self.window_interrupted = Sig()","        self.window_ready = Sig()"]
    for k,(static,args,body) in blocks.items():
        if static:code.append("    @classmethod")
        code.append("    def "+k+"("+",".join(["self",*[a+("="+cv(b,set()) if b else "") for a,b in args]])+"):")
        locals_={a for a,b in args}
        locals_ |= {m[1] for _,l in body if (m:=re.match(r"(\w+)\s*=",l)) and m[1] not in scope}
        locals_ |= {m[1] for _,l in body if (m:=re.match(r"for (\w+) in ",l))}
        for i,v in body:code.append(" "*(4*(i+1))+cv(v,scope-locals_))
    tree=ast.parse("\n".join(code))
    bad=(ast.Import,ast.ImportFrom,ast.With,ast.Try,ast.Lambda,ast.Global,ast.Nonlocal,ast.ClassDef)
    need(not any(isinstance(n,bad) or isinstance(n,ast.Attribute) and n.attr.startswith("__")
                 for x in tree.body[0].body for n in ast.walk(x)),"unexpected independently translated operations")
    class W(ast.NodeTransformer):
        def w(self,n):
            return ast.copy_location(ast.Call(func=ast.Name(id="wrap",ctx=ast.Load()),args=[self.generic_visit(n)],keywords=[]),n)
        def visit_Dict(self,n):return self.w(n)
        def visit_List(self,n):return self.w(n)
        def visit_Constant(self,n):return self.w(n) if type(n.value) is str else n
    glob={"wrap":wrap,"D":D,"A":A,"S":S,"Vec":Vec,"Sig":Sig,"is_gd":is_gd,
          "is_instance_valid":lambda x:x is not None,"is_finite":math.isfinite,"floor":math.floor,"ceil":math.ceil,
          "__name__":"exact_source_fragment","__builtins__":{
              "__build_class__":__build_class__,"classmethod":classmethod,"min":min,"max":max,"abs":abs,
              "int":int,"bool":bool,"float":float}}
    exec(compile(ast.fix_missing_locations(W().visit(tree)),"<checked A35 source fragment>","exec"),glob)
    return glob["Gov"]


def rank(samples,percent):
    exact=Fraction(percent,100)*len(samples)
    return sorted(samples)[math.ceil(exact)-1]


def frame_truth(w,goal):
    arr=[right-left for left,right in zip(w["frames_us"],w["frames_us"][1:])]
    n=len(arr);elapsed=sum(arr)
    o=dict(count=n,duration_us=elapsed,mean_interval_us=(elapsed+n//2)//n,
           p50_us=rank(arr,50),p95_us=rank(arr,95),p99_us=rank(arr,99),max_us=max(arr),
           synthetic_callback_fps_milli=(n*10**9)//elapsed,
           over_50ms=len([a for a in arr if a>50_000]),over_100ms=len([a for a in arr if a>100_000]),
           over_250ms=len([a for a in arr if a>250_000]),
           over_150pct_goal_budget=len([a for a in arr if a*goal>1_500_000]))
    return o


def run_review(root,reference,parser):
    manifest_data=(root/"freeze-manifest.json").read_bytes()
    need(sha(manifest_data)==MANIFEST,"wrong frozen v1.1 manifest")
    manifest=json.loads(manifest_data)
    paths={str(q.relative_to(root)) for q in root.rglob("*") if q.is_file()}
    need(paths==set(manifest["candidate_files"])|{"freeze-manifest.json"},"extra or omitted authored file")
    before={n:sha((root/n).read_bytes()) for n in paths}
    for p,v in manifest["candidate_files"].items():
        need(not (root/p).is_symlink() and before[p]==v["sha256"] and (root/p).stat().st_size==v["bytes"],p)
    lock=json.loads((root/"stock.lock.json").read_bytes())
    stock={}
    for p,v in lock["sources"].items():
        a=reference/p; b=a.read_bytes()
        need(a.resolve()==a and (len(b),sha(b),git(b))==(v["bytes"],v["sha256"],v["git_blob"]),p)
        stock[p]=b
    e=os.environ|{"LR103_REFERENCE":str(reference),"PYTHONPATH":str(parser),"PYTHONDONTWRITEBYTECODE":"1"}
    normal=subprocess.run([sys.executable,"-B","test_perf.py"],cwd=root,env=e,check=True,capture_output=True)
    normal_tests=int(re.search(rb"Ran (\d+) tests",normal.stdout+normal.stderr)[1])
    for mode in ("-IB","-IOB"):
        actual=subprocess.run([sys.executable,mode,"analyze_perf.py","fixtures/synthetic-aba.json",
                               "--reference",str(reference)],cwd=root,env=e,check=True,capture_output=True)
        need(actual.stdout==(root/"source-replay.json").read_bytes(),"exact authored baseline replay drift")
    generated=subprocess.run([sys.executable,"-B","generate_fixtures.py"],cwd=root,env=e,check=True,capture_output=True)
    need(generated.stdout==(root/"fixtures/synthetic-aba.json").read_bytes(),"fixture generator differs")
    subprocess.run([sys.executable,"-B",str(parser/"bin/gdparse"),"qa/lr103_trial_contract.gd",
        "game/lr103_perf/a35_frame_windows.gd","game/lr103_perf/a35_render_trial.gd"],cwd=root,env=e,
        check=True,capture_output=True)
    sys.path.insert(0,str(root))
    import analyze_perf as a
    from stock_benchmark_ingest import ingest
    raw=json.loads(generated.stdout)
    replay=json.loads((root/"source-replay.json").read_bytes())
    intervals=0;quantiles=0
    for trial,value in zip(raw["traces"],replay["results"],strict=True):
        for window,phase in zip(trial["windows"],("A0","B","A1"),strict=True):
            independently=frame_truth(window,trial["conditions"]["paced_goal_fps"])
            intervals+=independently["count"];quantiles+=len(KINDS)
            need(all(value["phases"][phase][k]==v for k,v in independently.items()),"numeric receipt mismatch")
    need(intervals==7708,"wrong raw duration extent")
    stable=[t for t in raw["traces"] if t["route"]=="dense_fog" and t["pattern"]=="steady"]
    stable_result=lambda doc:any(g["stable_fixture_signal_only"] for g in a.analyze(doc)["repetition"] if g["route"]=="dense_fog")
    altered=deepcopy(raw)
    next(t for t in altered["traces"] if t["route"]=="dense_fog" and t["visit"]==2)["conditions"].update(
        framebuffer=[1920,1080],display_hz=60)
    mixed=stable_result(altered)
    replayed={**raw,"traces":[{**deepcopy(stable[0]),"visit":x} for x in (1,2,3)]}
    copies=stable_result(replayed)
    severity=deepcopy(stable[0])
    for w,replace in zip(severity["windows"],([70000,71000],[300000],[70000,71000]),strict=True):
        times=w["frames_us"]; d=[b-a_ for a_,b in zip(times,times[1:])]
        d[:len(replace)]=replace
        w["frames_us"]=list(accumulate([w["begin_us"],*d]))
        w["thermal"]["sample_us"]=w["frames_us"][-1]-10000
    severe=a.analyze_trace(severity)
    late={k:{j:v[j] for j in ("p99_us","over_50ms","over_100ms","over_250ms")} for k,v in severe["phases"].items()}
    eco=deepcopy(stable[0]);eco["conditions"].update(quality=0,framebuffer=[1280,720])
    for w,k in zip(eco["windows"],(680,620,680)):w["scale_milli"]=k
    eco_accepted=a.analyze_trace(eco)["decision"]=="synthetic_pair_eligible_only"
    bad_count=0
    mutators=[
        lambda d:d["traces"][0]["conditions"].update(fog_original=False),
        lambda d:d["traces"][0]["conditions"].update(physics_ticks_per_second=30),
        lambda d:d["traces"][0]["conditions"].update(audio_enabled=False),
        lambda d:d["traces"][0]["conditions"].update(streaming=False),
        lambda d:d["traces"][0]["conditions"].update(npc_simulation=False),
        lambda d:d["traces"][0]["windows"].reverse(),
        lambda d:d["traces"][0]["windows"][1]["frames_us"].__setitem__(1,d["traces"][0]["windows"][1]["frames_us"][0]),
        lambda d:d.update(actual_device={"model":"A35"}),
        lambda d:d.update(timing_source="android_present"),
        lambda d:d.update(provenance="native"),
        lambda d:d["traces"][0]["windows"][1].update(scale_milli=800),
    ]
    for m in mutators:
        x=deepcopy(raw);m(x)
        try:a.analyze(x)
        except a.Refused:bad_count+=1
        else:raise ValueError("protected or tampered AB[A] passed")
    x=deepcopy(stable[0]);x["windows"][2]["epoch"]+=1
    need(a.analyze_trace(x)["decision"]=="hold_surface_or_context_epoch_changed","window epoch ignored")
    with tempfile.TemporaryDirectory(prefix="orom-a35-peer-") as temp:
        d=Path(temp)
        x=d/"wrong.lock";x.write_bytes((root/"stock.lock.json").read_bytes()+b"\n")
        try:a.pin_stock(x,reference)
        except a.Refused:bad_count+=1
        else:raise ValueError("mutated source lock accepted")
        alias=d/"alias";alias.symlink_to(reference,target_is_directory=True)
        try:a.pin_stock(root/"stock.lock.json",alias)
        except a.Refused:bad_count+=1
        else:raise ValueError("alias stock root accepted")
        for p,b in stock.items():
            target=d/"stock"/p;target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(b)
        y=d/"stock/game/render_budget.gd"; changed=bytearray(y.read_bytes());changed[-1]^=1;y.write_bytes(changed)
        try:a.pin_stock(root/"stock.lock.json",d/"stock")
        except a.Refused:bad_count+=1
        else:raise ValueError("same-length stock substitution accepted")

    gov_src=(root/"game/lr103_perf/a35_render_trial.gd").read_text()
    obs_src=(root/"game/lr103_perf/a35_frame_windows.gd").read_text()
    for s in (gov_src,obs_src):
        need(not re.search(r'(?:Engine\.max_fps|scaling_3d_scale|physics_ticks_per_second|fog_density)\s*=|FileAccess\.|DirAccess\.|HTTPClient',s),
             "author source changes protected behavior")
    G=translate(gov_src,"governor",["_shape","_bounded","balanced_budget","_notice","_forget","arm",
                          "cancel","_sample_shape","_blocked","_accept_window","observe","_compare"])
    M=translate(obs_src,"observer",["request","invalidate","_stop","_foreground","_seen","_emit_window"])
    def config(lease,**changes):
        return wrap(dict(lease=lease,epoch=8,route="dense_fog",cap=120,goal=60,hz=120,
                         surface=Vec(2340,1080),quality=1,adaptive=True,stock_scale=666,**changes))
    def sample(lease,i,scale,p95,p99,trap=None):
        begin=i*4_000_000;end=begin+2_500_000
        out=wrap(dict(lease=lease,epoch=8,route="dense_fog",window=i,begin=begin,end=end,scale=scale,
          complete=True,foreground=True,panel=False,pace_confirmed=True,
          stats=dict(count=130,duration_us=2500000,p95_us=p95,p99_us=p99,over_50ms=2,over_150pct_budget=4),
          thermal=dict(sample_us=end-1_000,headroom_milli=470,status=0),
          pss_peak=700000000,rss_peak=800000000,physics_us=5500))
        if trap:trap(out)
        return out
    g=G()
    gov_controls=0
    for changes in ({"quality":0},{"quality":2},{"adaptive":False},{"stock_scale":599},{"stock_scale":667},
                    {"stock_scale":600},{"hazard":"irrelevant"},{"cap":30}, {"hz":30}, {"surface":Vec(0,0)}):
        req=config(11);req.update(changes)
        need(g.arm(req,True)["action"]=="hold","unsafe context armed: "+str(changes));gov_controls+=1
    need(g.arm(config(11),False)["action"]=="hold","default not off")
    need(g.arm(config(11),True)["action"]=="await","exact Balanced arm")
    need(g.observe(sample(11,1,666,24000,31000),True)["requested_scale_milli"]==606,"bounded trial suggestion")
    gov_controls+=3
    for mut in (lambda x:x.update(lease=10),lambda x:x.update(epoch=7),lambda x:x.update(route="dense_clear"),
                lambda x:x.update(window=1),lambda x:x.update(scale=660)):
        need(g.observe(sample(11,2,606,20000,24000,mut),True)["action"]=="hold","foreign evidence advanced phase")
        gov_controls+=1
    need(g.cancel(11,7)["action"]=="hold","wrong epoch cancel")
    hold=g.observe(sample(11,2,606,20000,24000,lambda x:x["thermal"].update(headroom_milli=900)),True)
    need(hold["action"]=="release" and hold["requested_scale_milli"]==0 and hold["applies_automatically"] is False
         and g.cancel(11,8)["action"]=="hold" and g.arm(config(11),True)["action"]=="hold","unsafe restart on thermal release")
    gov_controls+=4
    need(g.arm(config(12),True)["action"]=="await","fresh lease after release")
    need(g.observe(sample(12,1,666,24000,31000),True)["action"]=="trial_hint","fresh plan didn't arm")
    cancel=g.cancel(12,8)
    need(cancel["action"]=="release" and cancel["requested_scale_milli"]==0 and g.cancel(12,8)["action"]=="hold",
         "cancellation resurrected load")
    gov_controls+=4
    device=wrap({"version":1,"kind":"owner_operated_shipping_playtest","scenario":"residents",
           "scenario_source":"owner_selected_label_not_automatic_activity_verification","timing_source":
           "monotonic_rendering_server_frame_post_draw","presentation_frame_timing":{"available":False},
           "initial_state":{"settings":{"effective_frame_cap":60}},
           "build":{"embedded_build_info":True,"source_commit":a.BASE},
           "device":{"renderer":"mobile","rendering_driver":"vulkan","platform":"Android","architecture":"arm64",
                     "engine":"4.6.3-stable (official)","physical_device_independently_verified":False},
           "raw_frame_intervals_ms":[17,750,21,265,19],"raw_settings_menu_flags":[0,1,0,0,0],
           "peak_sampled_engine_static_bytes":0,"peak_sampled_reported_video_bytes":None,"configuration_changed":False})
    def plain(u):return json.loads(json.dumps(u))
    stock_report=ingest(plain(device))
    need(not stock_report["physical_device_verified"] and not stock_report["display_present_verified"]
         and not stock_report["paired_candidate_eligible"] and stock_report["menu"]["max_us"]==750000
         and stock_report["gameplay"]["over_250ms"]==1 and stock_report["engine_static_bytes_peak"] is None,
         "stock metadata/callback boundary")
    for mutate in (lambda d:d["device"].update(architecture="x86_64"),
                   lambda d:d["device"].update(engine="4.6.3.stable.official"),
                   lambda d:d["build"].update(embedded_build_info=False),
                   lambda d:d["presentation_frame_timing"].update(available=True)):
        y=plain(device);mutate(y)
        try:ingest(y)
        except a.Refused:bad_count+=1
        else:raise ValueError("invalid protected stock reporting envelope")
    obs=M()
    need(not obs.request(11,8,1,2000000,60,True),"observer on without bound stock meter")
    obs._meter=object()
    need(obs.request(11,8,1,2000000,60,True),"first observer window")
    obs._seen(33.333,1000000,1)
    obs._foreground(False)
    signature_arity=len(obs.window_interrupted.calls[-1])
    same_lease_older_epoch=obs.request(11,7,2,2000000,60,True)
    if same_lease_older_epoch:need(obs.invalidate(11,7,S("test")),"failed to close stale fixture")
    same_lease_newer_epoch=obs.request(11,9,3,2000000,60,True)
    if same_lease_newer_epoch:need(obs.invalidate(11,9,S("test")),"failed to close legitimate new context")
    need(obs.request(12,9,4,2000000,60,True),"observer does not rotate lease")
    obs._seen(17.,2000000,20)
    tick=2000000; draw=20; gap=1
    for i in range(45):
        dt=260000 if i==44 else 40000
        tick+=dt; draw+=1+int(i==10)
        obs._seen(dt/1000.,tick,draw)
    note=obs.window_ready.calls[-1][0]
    need(note["draw_index_gaps"]==gap and not note["complete"] and
         max(note["raw_interval_us"])==260000 and not note["presentation_timing"] and not note["gpu_completion_timing"],
         "observer clipped active hitch or interpreted monitoring gaps as real")
    need(all(before[n]==sha((root/n).read_bytes()) for n in paths),"authored source changed")
    return {
      "frozen_manifest":MANIFEST,"authored_files":len(paths),"stock_files":len(stock),
      "stock_bytes":sum(map(len,stock.values())),"official_portable_tests":normal_tests,
      "standalone_source_parses":3,"source_replay_byte_exact_dual_modes":True,
      "independent_intervals":intervals,"independent_rank_checks":quantiles,
      "protected_shape_or_provenance_tamper_refusals":bad_count,"advisory_lifecycle_controls":gov_controls,
      "mixed_framebuffer_and_display_stable":mixed,"same_trace_relabelled_stable":copies,
      "late_tail_accepted":severe["decision"]=="synthetic_pair_eligible_only","late_tail_samples":late,
      "eco_eligible_in_offline_despite_balanced_only_advisory":eco_accepted,
      "observer_same_lease_earlier_epoch_accepted":same_lease_older_epoch,
      "observer_authorized_same_lease_newer_epoch_accepted":same_lease_newer_epoch,
      "observer_interrupt_arity_without_window_identity":signature_arity,
      "observer_retains_active_260ms_with_incomplete_draw_gap":True,
      "gameplay_or_device_claim":False,"Godot_started":False,"rating":"HOLD"
    }


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate",type=Path,required=True)
    p.add_argument("--reference",type=Path,required=True)
    p.add_argument("--parser-dir",type=Path,required=True)
    a=p.parse_args()
    r=run_review(a.candidate.resolve(),a.reference.resolve(),a.parser_dir)
    print(json.dumps(r,ensure_ascii=False,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
