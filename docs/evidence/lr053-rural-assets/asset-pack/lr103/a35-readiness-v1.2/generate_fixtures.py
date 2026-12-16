#!/usr/bin/env python3
"""Build deterministic, conspicuously synthetic LR-103 raw frame fixtures."""
import sys
from copy import deepcopy
from analyze_perf import (
    BASE,TREE,ENGINE,SCHEMA,PROVENANCE,TIMING,PHASES,RENDER_KEYS,canonical,stock_limits,
)

MiB=1024**2

def phase(which,begin,base_step,scale,epoch,pattern,ordinal,context,token,serial):
    # Always equal wall duration up to the final whole interval; no clipping large stalls.
    steps=[]
    elapsed=0
    while elapsed<3_100_000:
        i=len(steps)
        v=base_step+((i*73+ordinal*41)%11-5)*106
        if i%19==8: v+=2200
        if i%67==15: v+=12000
        if pattern=="active_stall" and which=="B" and i in (15,65): v+=270000
        if pattern in {"severe_under_p99_100","severe_under_p99_250"}:
            if which!="B" and i in (34,75):
                v=74000 if pattern.endswith("_100") else 135000
            if which=="B" and i==46:
                v=115000 if pattern.endswith("_100") else 312000
        if pattern=="no_gain" and which=="B": v+=2500
        steps.append(v)
        elapsed+=v
    stamps=[begin]
    for v in steps: stamps.append(stamps[-1]+v)
    mem0=675*MiB+ordinal*MiB
    mem1=945*MiB+ordinal*MiB
    if pattern=="memory_pressure" and which=="B": mem0+=110*MiB; mem1+=140*MiB
    rss=[mem1+j*MiB for j in (0,3,1,4)]
    pss=[mem0+j*MiB for j in (0,2,3,1)]
    engine=[276*MiB+j*MiB for j in (0,1,-1,2)]
    vram=[104*MiB+j*MiB for j in (1,3,2,0)]
    thermal={"sample_us":stamps[-1]-2_000_000,"status":0,"headroom_milli":385+ordinal*16}
    if pattern=="thermal_hot" and which=="B": thermal["headroom_milli"]=905; thermal["status"]=2
    if pattern=="thermal_unknown" and which=="B": thermal={k:None for k in thermal}
    if pattern=="thermal_stale" and which=="A1": thermal["sample_us"]=stamps[-1]-21_000_000
    if pattern=="missing_pss" and which=="B": pss[1]=None
    if pattern=="counter_unavailable" and which=="B": engine=[None]*4; vram=[None]*4
    cpu=([6100,6150,5730,7600,6480] if pattern!="physics_bound" else [10800,11600,12300,10750,11500])
    current=deepcopy(context)
    if pattern=="context_rebase" and which=="B":
        current.update(display_hz=60,framebuffer=[2200,1080])
    return {"phase":which,"epoch":epoch+(1 if pattern=="surface_rebase" and which=="A1" else 0),
            "window":serial,"policy_token":token+int(pattern=="token_rebase" and which=="B"),
            "render_context":current,"observed_goal_fps":current["paced_goal_fps"],
            "begin_us":begin,"frames_us":stamps,"foreground":True,
            "panel":pattern=="menu_overlap" and which=="B","paced_goal_confirmed":pattern!="unpaced" or which=="A0",
            "scale_milli":scale,"physics_us":cpu,"thermal":thermal,
            "memory":{"samples":4,"rss_bytes":rss,"pss_bytes":pss,"engine_static_bytes":engine,
                      "renderer_video_bytes":vram}}

def trace(route,visit,pattern):
    q=0 if pattern in {"auto_floor","eco_headroom"} else 1
    cap=120 if pattern in {"cap_above_pace","plateau"} or route=="drive_crossing" else 60
    goal=60
    if pattern=="plateau":
        cap=30;goal=30
    c={"cap_fps":cap,"paced_goal_fps":goal,"adaptive":True,"quality":q,"display_hz":120,"framebuffer":[2340,1080],
       "epoch":27+visit,"audio_enabled":True,"npc_simulation":True,"streaming":True,
       "physics_ticks_per_second":60,"fog_original":True,"policy_token":304+visit}
    if pattern=="eco_headroom":
        c["framebuffer"]=[1280,720]
    elif pattern=="render_profile_split":
        c["framebuffer"]=[2200,1080]
        c["display_hz"]=60
    context={k:c[k] for k in RENDER_KEYS}
    budget=stock_limits(*c["framebuffer"],q,True)
    a=budget["ceiling"]
    b=max(budget["floor"],a-60)
    steps=(23000+visit*115,19500+visit*110,23100+visit*100)
    if pattern=="plateau": steps=(28233,27233,28333)
    if pattern=="auto_floor": steps=(28200,27200,28300)
    if pattern=="unstable_bracket": steps=(21000,18000,26100)
    if pattern=="no_gain": steps=(23200,21300,23300)
    route_offset={"dense_fog":0,"dense_clear":31,"drive_crossing":67,"npc_detour":101}[route]
    steps=tuple(x+route_offset for x in steps)
    windows=[phase(k,304_000_000+i*20_000_000,steps[i],b if k=="B" else a,c["epoch"],pattern,i,
                   context,c["policy_token"],visit*10+i)
             for i,k in enumerate(PHASES)]
    return {"route":route,"visit":visit,"pattern":pattern,"conditions":c,"windows":windows}

def fixtures():
    traces=[trace("dense_fog",i,"steady") for i in (1,2,3)]
    traces.append(trace("dense_fog",4,"render_profile_split"))
    cases={
        "dense_clear": ("auto_floor","thermal_hot","thermal_unknown","thermal_stale","missing_pss","plateau","menu_overlap","eco_headroom"),
        "drive_crossing": ("physics_bound","surface_rebase","unpaced","memory_pressure","counter_unavailable","context_rebase","token_rebase"),
        "npc_detour": ("no_gain","unstable_bracket","cap_above_pace","active_stall","severe_under_p99_100","severe_under_p99_250"),
    }
    traces.extend(trace(route,i,k) for route,labels in cases.items() for i,k in enumerate(labels,1))
    # Original timing sequence with all administrative identities and the monotonic origin changed.
    alias=deepcopy(next(x for x in traces if x["pattern"]=="cap_above_pace"))
    alias.update(visit=7,pattern="raw_triplet_alias")
    alias["conditions"]["epoch"]+=17
    alias["conditions"]["policy_token"]+=93
    for w in alias["windows"]:
        w["epoch"]+=17
        w["policy_token"]+=93
        w["window"]+=80
        w["begin_us"]+=5_000_000_000
        w["frames_us"]=[x+5_000_000_000 for x in w["frames_us"]]
        w["thermal"]["sample_us"]+=5_000_000_000
    traces.append(alias)
    return {"schema":SCHEMA,"provenance":PROVENANCE,"timing_source":TIMING,"baseline":BASE,"tree":TREE,
            "engine_reference":ENGINE,"actual_device":None,"traces":traces}

if __name__=="__main__":
    sys.stdout.buffer.write(canonical(fixtures()))

