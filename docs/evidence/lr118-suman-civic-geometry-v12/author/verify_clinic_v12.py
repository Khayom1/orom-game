#!/usr/bin/env python3
"""Exact-source replay for the narrow LR-118 clinic standing geometry correction."""
import argparse
import ast
from collections import Counter
from dataclasses import asdict
from difflib import unified_diff
from hashlib import sha1, sha256
from importlib.util import module_from_spec,spec_from_file_location
from itertools import product
import json
import math
import os
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
V11="bf902165aac5604c7239ec018d19457c87a3f04a06e47065e0d14cd4ca634a77"
V11_SOURCE="0b8d62fac954bbc69ca9eaafe92924f173775d3dd4a8b84adbeb2429af88aaa8"
V11_REPLAY="2788cc1eb7b8c9335de0a33de48651ef5a9297ce23a9e51cbb0dddd7580725ac"
V11_PEER="410c5391eb6619f8fb43f8df45f421e1e0853aab6f7d67722b38194acef0fa02"
V11_PEER_RESULT="8411669ce8f07c369d5a597d32c7d2e4077f020b30630c4ea5c8e1a4500e985a"
V11_PEER_TOOL="698e90fb95ba32f12736f4b0aa5038ee49511d696ca380016ffef0e71dd04b2b"
V11_AUTHOR_TOOL="ce614c3bdd5e719145197af3abaf52c86b4b4e24cce43fe17a7c94eb6dd8e635"
V12_SOURCE="9d4ee9b5825e9d0024998d62cf6f6b5166338379d22b5f5068639baf9b232161"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
DIFF_EXCEPT={"STOCK_STARTUP_PROBE_RADIUS_M","STOCK_STARTUP_PROBE_HEIGHT_M","SYNTHETIC_BODY_RADIUS_M","SYNTHETIC_BODY_HEIGHT_M"}
STOCK={
 "game/npc.gd":("53698e8d3f7d32e7327e7a5d6c4c493073e70c31","2c8c98cd7a658ebb1f5d93ef0feca0614b622bafd3d072c8ab24940906dad726"),
 "game/rural_residents.gd":("f0db6ae43a335579b6c07f6d4d44a64e78c687b1","4760bed04cb7bfe7011d234ec24eb2ba0040ee641784252d6f36463713532ccb"),
}


def need(ok,name):
    if not ok:raise RuntimeError(name)


def sha(b):return sha256(b).hexdigest()


def oid(kind,b):return sha1(f"{kind} {len(b)}\0".encode()+b).hexdigest()


def raw(p,h=None):
    need(p.is_file() and not p.is_symlink(),"not_regular_"+p.name)
    data=p.read_bytes();need(h is None or sha(data)==h,"pin_"+p.name)
    return data


def load(path,pin,name):
    raw(path,pin)
    spec=spec_from_file_location(name,path)
    m=module_from_spec(spec);sys.modules[name]=m;spec.loader.exec_module(m)
    return m


def source(a,mark):
    lm=raw(a.v11/"SHA256SUMS",V11)
    pm=json.loads(raw(a.peer/"freeze-manifest.json",V11_PEER))
    for line in lm.decode().splitlines():
        h,k=line.split("  ",1);raw(a.v11/k,h)
    for k,v in pm["files"].items():need(len(raw(a.peer/k,v["sha256"]))==v["bytes"],"length_"+k)
    pr=json.loads(raw(a.peer/"independent-clinic-v11-result.json",V11_PEER_RESULT))
    mark("exact_frozen_v11_author_1690_and_peer_170",pm["named_independent_checks"]==170 and pr["paper_author_checks"]==1690 and
         pm["author_checksum_list_sha256"]==V11 and pr["author_replay_sha256"]==V11_REPLAY)
    old=raw(a.v11/"clinic_pilot.py",V11_SOURCE).decode()
    new=raw(ROOT/"clinic_pilot.py",V12_SOURCE).decode()
    def projection(text):
        t=ast.parse(text)
        need(isinstance(t.body[0],ast.Expr) and isinstance(t.body[0].value,ast.Constant),"module_doc")
        t.body=[x for x in t.body[1:] if not (isinstance(x,ast.Assign) and
            any(isinstance(n,ast.Name) and n.id in DIFF_EXCEPT for n in x.targets))]
        return ast.dump(t,include_attributes=False)
    mark("every_rule_unchanged_except_four_geometry_declarations_and_documentation",projection(old)==projection(new))
    mark("exact_human_readable_delta","".join(unified_diff(old.splitlines(True),new.splitlines(True),
                  "v1.1/clinic_pilot.py","v1.2/clinic_pilot.py"))==raw(ROOT/"narrow-delta.patch").decode())
    def git(*v):
        return subprocess.check_output(["git","--no-replace-objects","--git-dir="+str(a.stock_git),*v],env={
          "PATH":os.environ["PATH"],"LC_ALL":"C","GIT_CONFIG_GLOBAL":os.devnull,"GIT_CONFIG_NOSYSTEM":"1",
          "GIT_NO_LAZY_FETCH":"1","GIT_ALLOW_PROTOCOL":"","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"})
    commit=git("cat-file","commit",BASE)
    mark("same_exact_stock_commit_tree",oid("commit",commit)==BASE and commit.startswith(f"tree {TREE}\n".encode())
         and oid("tree",git("cat-file","tree",TREE))==TREE)
    sketches={}
    for path,(x,h) in STOCK.items():
        b=git("cat-file","blob",x)
        mark("stock_lock_"+path,oid("blob",b)==x and sha(b)==h
             and git("ls-tree",TREE,"--",path).decode()==f"100644 blob {x}\t{path}\n")
        sketches[path]=b.decode()
    stock_npc=sketches["game/npc.gd"];stock_probe=sketches["game/rural_residents.gd"]
    mark("standing_has_exact_distinct_stock_capsule",all(t in stock_npc for t in
         ("const BODY_HEIGHT := 1.70","shape.radius = 0.30","shape.height = BODY_HEIGHT","collision_shape.position.y = BODY_HEIGHT * .5"))
         and "shape.radius=.29;shape.height=1.65" in stock_probe)
    mode="-IOB" if sys.flags.optimize else "-IB"
    env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"}
    replay=subprocess.check_output([sys.executable,mode,"verify_clinic_v11.py"],cwd=a.v11,env=env)
    mark("old_author_replay_exact",replay==raw(a.v11/"source-replay.json",V11_REPLAY))
    old_peer=[sys.executable,mode,"review_clinic_v11_independent.py","--author",str(a.v11),
              "--predecessor",str(a.v1),"--predecessor-peer",str(a.v1_peer),"--geometry",str(a.geometry),
              "--stock-git",str(a.stock_git)]
    replay=subprocess.check_output(old_peer,cwd=a.peer,env=env)
    mark("old_peer_replay_exact",replay==raw(a.peer/"independent-clinic-v11-result.json",V11_PEER_RESULT))
    stock1=load(a.v11/"clinic_pilot.py",V11_SOURCE,"geometry_v11")
    stock2=load(ROOT/"clinic_pilot.py",V12_SOURCE,"geometry_v12")
    starter=load(a.v11/"verify_clinic_v11.py",V11_AUTHOR_TOOL,"frozen_v11_author_ungenerated")
    fixture=load(a.peer/"review_clinic_v11_independent.py",V11_PEER_TOOL,"frozen_v11_peer_ungenerated")
    mark("only_standing_model_changes_startup_probe_remains_descriptive",
         (stock1.SYNTHETIC_BODY_RADIUS_M,stock1.SYNTHETIC_BODY_HEIGHT_M)==(.29,1.65)
         and (stock2.SYNTHETIC_BODY_RADIUS_M,stock2.SYNTHETIC_BODY_HEIGHT_M)==(.30,1.70)
         and (stock2.STOCK_STARTUP_PROBE_RADIUS_M,stock2.STOCK_STARTUP_PROBE_HEIGHT_M)==(.29,1.65)
         and all(getattr(stock1,k)==getattr(stock2,k) for k in ("SCHEMA","SAMPLE_KEYS","HOURS","SITE_ROLES",
                                                              "RECEIVING_SERVICES","TTL_TICKS","MAX_TICK")))
    mark("old_peer_exact_two_physical_extent_residuals",set(pr["findings"]["collision_residual_startup_probe_vs_standing_npc"])
         =={"horizontal_between_probe_and_npc","vertical_between_probe_and_npc"})
    return stock1,stock2,starter,fixture,pr


def controls(c1,c2,oldtest,peer,prior,mark):
    def case(c,origin,other,state="claimed_present"):
        s=c.stamp_fixture(84,79,221)
        p=peer.packet(c,s)
        for identity,pos,activity in zip(peer.STAFF,(origin,other),("claimed_present",state)):
            data=json.loads(p["presence"][identity].wire)
            data["position"]=list(pos);data["state"]=activity
            p["presence"][identity]=c.fixture_row(s,"presence",data)
        r=c.assess(s,p)
        need(all(r[k] is False for k in peer.DENIED) and r["stock_writes"]==0 and
             not r["two_fixture_reads_agreed"],"noninert_case")
        if "availability" in r:
            need(not r["availability"]["live_open"] and not r["availability"]["examination"]["source_room_mapped"]
                 and not r["approach"]["safe_to_travel"] and not r["referral"]["assigned"]
                 and all(row["assigned_clinic_role"] is None for row in r["candidates"].values()),"claim_promoted")
            return "symbolic",r
        need(r["reason"]=="invalid_fixture" and r["field"]=="colliding hypothetical bodies","unexpected_geometry_reject")
        return "held",r
    replaced={}
    for key,c in prior["findings"]["collision_residual_startup_probe_vs_standing_npc"].items():
        delta=tuple(c["offset_xyz_m"]);a=c1.RECEPTION;b=tuple(x+y for x,y in zip(a,delta))
        x,_=case(c1,a,b);y,r=case(c2,a,b)
        mark("v11_residual_reproduced_and_v12_refused_"+key,x=="symbolic" and y=="held")
        replaced[key]={"offset_xyz_m":list(delta),"v1_1":x,"v1_2":y,"reason":r["field"]}
    points=(
       ("same",(0.,0.,0.),"held"),
       ("horizontal_inside",(math.nextafter(.6,0.),0.,0.),"held"),
       ("horizontal_exact",(.6,0.,0.),"symbolic"),
       ("horizontal_outside",(math.nextafter(.6,1.),0.,0.),"symbolic"),
       ("vertical_inside",(0.,math.nextafter(1.70,0.),0.),"held"),
       ("vertical_exact",(0.,1.70,0.),"symbolic"),
       ("vertical_outside",(0.,math.nextafter(1.70,2.),0.),"symbolic"),
       ("interior_diagonal",(.35,.70,.47),"held"),
       ("not_axis_aligned_outside",(.43,.9,.44),"symbolic"),
       ("distinct_town_points",(1.45,0.,-1.5),"symbolic"),
       ("adjacent_floor_but_outside_envelope",(.23,1.72,.22),"symbolic"),
    )
    for key,pt,want in points:
        for sign in (1,-1):
            result,_=case(c2,(0.,0.,0.),tuple(sign*x for x in pt))
            mark(f"strict_{key}_{sign}",result==want)
    for state in ("away","on_break","unknown"):
        branch,r=case(c2,c2.RECEPTION,c2.RECEPTION,state)
        mark("non_active_claim_no_presence_promotion_"+state,branch=="symbolic" and
             r["candidates"][peer.STAFF[1]]["fixture_presence"]==state+"_unverified")
    mat=0;shrink=0
    for d,h,z in product((0.,.20,.579,.58,.59,.599,.6,.601,.72),(0.,1.60,1.649,1.65,1.66,1.699,1.7,1.701,1.95),(0.,.25)):
        point=(d,h,z)
        v1,_=case(c1,(0.,0.,0.),point);v2,_=case(c2,(0.,0.,0.),point)
        horizontal=math.sqrt(d*d+z*z)
        want="held" if horizontal<.60 and abs(h)<1.70 else "symbolic"
        need(v2==want and not (v1=="held" and v2!="held"),"nonconservative_geometry")
        mat+=1;shrink+=int(v1!=v2)
    mark("162_independent_extent_combination_controls",mat==162 and shrink>0)
    oldtest.C=c2
    oldtest.COUNTS.clear();oldtest.EXAMPLES.clear()
    stamp=c2.stamp_fixture(3,17,150)
    oldtest.reader_tests(stamp);oldtest.typed_tests(stamp)
    transferred=sum(oldtest.COUNTS.values())
    mark("original_bookend_and_row_tests_run_on_new_cut",transferred>100)
    for minute in range(1440):
        results=[]
        for c in (c1,c2):
            q=c.stamp_fixture(7,17,150)
            test=peer.packet(c,q,queue=False)
            test["minute"]=minute
            # No two claimed physical bodies here, so geometry cannot alter this comparison.
            test["presence"]={identity:None for identity in peer.STAFF}
            results.append(c.assess(q,test))
        need(results[0]==results[1] and all(results[1][k] is False for k in peer.DENIED),"unchanged_schedule_projection")
    mark("all_1440_logical_minutes_equal_to_v11_without_body_overlap",True)
    for tick in (999999999,1000000000):
        out=[]
        for c in (c1,c2):
            q=c.stamp_fixture(1,13,tick)
            p=peer.packet(c,q,queue=False)
            p["queue"]=[c.fixture_row(q,"queue",peer.ticket(q,999999925))]
            out.append(c.SnapshotReader().read(q,lambda:(q,p)))
        need(out[0]==out[1] and out[1]["queue"]["rows"][0]["expires_tick"]==1000000000,"unchanged_expiry_projection")
    mark("expiry_at_last_tick_and_holds_not_changed",True)
    return {"v11_residues_closed":replaced,"extent_matrix_cases":mat,"additional_overlap_shapes_held":shrink,
            "same_old_bookend_and_row_controls_on_v12":transferred,"minutes_compared_exactly":1440,
            "fictional_input_never_authorizes_body_placement_or_care":True,
            "strict_touch_boundary":"equality on either dimension is not volumetric overlap; never clearance proof"}


def main():
    p=argparse.ArgumentParser()
    for k in ("v11","peer","v1","v1-peer","geometry","stock-git"):p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args()
    checks={}
    def group(g):
        checks[g]=[]
        def mark(label,value):
            need(value,label);need(label not in checks[g],"duplicate_"+label);checks[g].append(label)
        return mark
    out=source(a,group("source"))
    r=controls(*out,group("inert_cases"))
    group("immutability")("predecessor_frozen_bytes_unchanged",sha(raw(a.v11/"SHA256SUMS"))==V11
         and sha(raw(a.peer/"freeze-manifest.json"))==V11_PEER)
    print(json.dumps({"schema":"orom.lr118.clinic-v1.2-author-source-replay/1",
       "status":"PASS_STANDING_NPC_ENVELOPE_SOURCE_CORRECTION__INDEPENDENT_REVIEW_AND_LIVE_HOLD",
       "stock":BASE,"tree":TREE,"v11_author_sha256":V11,"v11_replay_sha256":V11_REPLAY,
       "v11_peer_sha256":V11_PEER,"v11_peer_result_sha256":V11_PEER_RESULT,"v12_source_sha256":V12_SOURCE,
       "stock_capsule_source_pins":STOCK,"standing_npc_radius_height_m":[.30,1.70],
       "startup_clearance_probe_radius_height_m":[.29,1.65],"checks":checks,"named_checks":sum(map(len,checks.values())),
       "results":r,"actual_clearance_proven":False,"producer_or_standing_actor_authority":False,
       "native_executed":False,"stock_placement_or_roles_changed":False,"real_access_care_or_quote_authorized":False},
       indent=2,sort_keys=True,allow_nan=False))


if __name__=="__main__":main()
