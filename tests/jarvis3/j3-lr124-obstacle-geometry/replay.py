"""Verify the released source context and replay the detached obstacle geometry."""
from __future__ import annotations

import argparse
from collections import defaultdict
from hashlib import sha256
from html import escape
import json
import os
from pathlib import Path
import subprocess
import tempfile

SLUG="j3-lr124-obstacle-geometry"
ROOT=Path(__file__).resolve().parents[3]
SRC=ROOT/"prototypes"/"jarvis3"/SLUG
DOCS=ROOT/"docs"/"evidence"/"jarvis3"/SLUG
ENGINE="4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
PIN_SHA256="31c68850548c562442f32bcdb06a4c3e91faa4039128688755bd87d10cd96a13"
FILES=("project.godot","fixture.gd","probe.gd")
PREFIX="J3_OBSTACLE_RECEIPT "
OBSERVATION="PREFIX_GEOMETRY_MEASURED_ONLY"
CASES={
    "outside_physics_phase":("HOLD","OUTSIDE_LOCAL_PHYSICS_PHASE",0),
    "direct_centerline_vs_parked_proxy":("HOLD","RAISED_CAPSULE_BLOCKED",7),
    "direct_body_hits_parked_identity":("BODY_COUNTEREXAMPLE_ONLY","FULL_BODY_BLOCKED",1),
    "short_supported_bypass":(OBSERVATION,"PARTIAL_LOCAL_OBSERVATION",26),
    "same_context_terminal_low_block":("HOLD","FULL_BODY_BLOCKED",26),
    "budget_short_by_one":("HOLD","BUDGET_OR_PHASE",25),
    "after_short_budget_new_terminal_block":("HOLD","FULL_BODY_BLOCKED",26),
    "same_tick_shared_first":(OBSERVATION,"PARTIAL_LOCAL_OBSERVATION",26),
    "same_tick_shared_second":("HOLD","BUDGET_OR_PHASE",22),
    "next_tick_query_counter_reset":(OBSERVATION,"PARTIAL_LOCAL_OBSERVATION",26),
    "prefix_before_an_actually_blocked_suffix":(OBSERVATION,"PARTIAL_LOCAL_OBSERVATION",26),
    "suffix_admission_refused":("HOLD","UNSWEPT_SUFFIX_NOT_A_PREFIX",0),
    "isolated_unswept_tail_witness":("SEGMENT_COUNTEREXAMPLE_ONLY","RAISED_CAPSULE_BLOCKED",2),
    "isolated_unswept_tail_body_identity":("BODY_COUNTEREXAMPLE_ONLY","FULL_BODY_BLOCKED",1),
    "invalid_budget_refused":("HOLD","INVALID_LOCAL_BUDGET",0),
    "segment_count_horizon":("HOLD","SEGMENT_HORIZON_EXCEEDED",0),
    "support_point_horizon":("HOLD","SUPPORT_HORIZON_EXCEEDED",0),
    "origin_drift_horizon":("HOLD","ORIGIN_HORIZON_EXCEEDED",0),
    "toy_distance_horizon":("HOLD","TOY_DISTANCE_HORIZON_EXCEEDED",0),
    "off_height_support_refusal":("HOLD","TOY_SUPPORT_OUTSIDE_GRADE_OR_HEIGHT",4),
    "same_space_wrong_support_rid":("HOLD","WRONG_SUPPORT_RID",13),
    "missing_support":("HOLD","NO_TOY_SUPPORT",1),
    "existing_capsule_overlap":("HOLD","ORIGIN_CAPSULE_OVERLAP",18),
    "untouched_probe_after_restore":(OBSERVATION,"PARTIAL_LOCAL_OBSERVATION",26),
}


class Rejected(ValueError):
    """Receipt is out of bounded toy scope, incomplete or no longer exact."""


def need(condition, message):
    if not condition:
        raise Rejected(message)


def read(path, limit=180_000):
    need(path.is_file() and not path.is_symlink(),f"expected regular file {path.name}")
    with path.open("rb") as stream:
        raw=stream.read(limit+1)
    need(0<len(raw)<=limit,f"read bound {path.name}")
    return raw


def verify_inputs(repo):
    raw=read(DOCS/"input-pins.json")
    need(sha256(raw).hexdigest()==PIN_SHA256,"input manifest changed")
    data=json.loads(raw)
    need(data["stock_route_actor_or_movement_authority"] is False,"source manifest claims production authority")
    env={**os.environ,"GIT_OPTIONAL_LOCKS":"0","GIT_NO_LAZY_FETCH":"1","GIT_TERMINAL_PROMPT":"0",
         "GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull}
    def git(*args):
        result=subprocess.run(["git","--no-replace-objects","--git-dir",str(repo),*args],
                              env=env,capture_output=True,timeout=12)
        need(result.returncode==0,f"exact object read: {result.stderr!r}")
        return result.stdout
    exact={}
    for item in data["inputs"]:
        c=item["commit"]
        location=c+":"+item["path"]
        need(git("rev-parse",c+"^{tree}").decode().strip()==item["tree"],f'pinned tree {item["role"]}')
        body=git("cat-file","blob",location)
        need(len(body)<=180_000 and sha256(body).hexdigest()==item["sha256"] and
             git("rev-parse",location).decode().strip()==item["blob"],f'pinned blob {item["role"]}')
        exact[item["role"]]=body
    offer=json.loads(exact["offer"])
    authorized=[x for x in offer["offers"] if x["exclusive_new_branch"]=="jarvis3/"+SLUG]
    need(len(authorized)==1 and offer["runtime_authority"] is False and offer["source_transfer_only"] is True and
         authorized[0]["successor"]=="J3" and authorized[0]["j2_active_writers_in_released_derivative_prefixes"]==0 and
         len(authorized[0]["immutable_inputs"][0]["immutable_paths"])==14,"released source scope")
    peer=json.loads(exact["peer_replay"])
    hold=json.loads(exact["author_hold"])
    need(peer["named_checks"]==68 and peer["native_release_admitted"] is False and
         hold["author_new_candidate_source_sha256"]==sha256(exact["candidate"]).hexdigest() and
         hold["actual_scope_stock_authority_and_world_save"]=="HOLD","preserved author/peer source holds")
    return data


def verify_native(raw):
    need(set(raw)=={"engine","scope","stock_or_route_authority","cases","context","toy_plan_xz_mm"}
         and raw["engine"]=="4.6.3-stable (official)" and raw["scope"]=="detached toy query geometry only"
         and raw["stock_or_route_authority"] is False,"fixture scope/authority")
    context=raw["context"]
    need(set(context)=={"engine_flag_before_fixture_signal","no_budget_inheritance","no_chassis_or_route_motion",
        "same_probe_pose","same_world_probe_proxy_ground_and_blocker","terminal_changed_next_tick"}
        and all(x is True for x in context.values()),"native same-context controls")
    cases=raw["cases"]
    need(set(cases)==set(CASES),"missing or extra cases")
    accumulator=defaultdict(list)
    for name,r in cases.items():
        need(r["route_authorized"] is False and r["actor_moved"] is False and r["suffix_certified"] is False,
             f"authority/scope escape {name}")
        need((r["status"],r["reason"],r["slice_queries"])==CASES[name],f"wrong case: {name}")
        counts=r["queries"]
        need(set(counts)=={"support","origin_overlap","raised","body"} and all(type(n) is int and n>=0 for n in counts.values())
             and sum(counts.values())==r["slice_queries"],f"query counts {name}")
        a,b=r["frame_queries_before"],r["frame_queries_after"]
        need(0<=a<=b<=48 and b-a==r["slice_queries"],f"budget {name}")
        if a!=b:
            accumulator[r["frame"]].append((a,b))
        if r["status"]==OBSERVATION:
            w=r["witness"]
            need(counts==dict(support=17,origin_overlap=3,raised=3,body=3) and
                 w["support_hits"]==17 and w["path_length_mm"]==8702 and len(w["sweeps"])==3 and
                 all(s==dict(hold="",raised_safe_fraction=1.0,full_safe_fraction=1.0) for s in w["sweeps"]),
                 f"positive local coverage {name}")
    for intervals in accumulator.values():
        cursor=0
        for a,b in sorted(intervals):
            need(a==cursor,"uncounted or double-counted same-frame query")
            cursor=b
    first=cases["same_tick_shared_first"]
    second=cases["same_tick_shared_second"]
    reset=cases["next_tick_query_counter_reset"]
    need(first["frame"]==second["frame"] and first["frame_queries_after"]==26 and
         second["frame_queries_after"]==48 and reset["frame"]>second["frame"] and reset["frame_queries_before"]==0,
         "shared frame cap or no re-entry")
    initial=cases["direct_body_hits_parked_identity"]["witness"]
    need(initial["hit"]=="parked_OBox" and .10<initial["full_safe_fraction"]<.14,"parked proxy identity or clearance")
    for k in ("same_context_terminal_low_block","after_short_budget_new_terminal_block"):
        w=cases[k]["witness"]
        last=w["sweeps"][-1]
        need(w["segment"]==2 and w["support_hits"]==17 and last["hit"]=="ankle_block" and
             last["impact_y_mm"]==80 and last["raised_safe_fraction"]==1.0 and .19<last["full_safe_fraction"]<.23,
             f"terminal physical blocker control {k}")
    need(cases["budget_short_by_one"]["queries"]["body"]==2 and
         cases["after_short_budget_new_terminal_block"]["queries"]["body"]==3,
         "incomplete attempt incorrectly contributes")
    tail=cases["isolated_unswept_tail_body_identity"]["witness"]
    need(tail["hit"]=="unswept_tail_block" and .30<tail["full_safe_fraction"]<.40 and
         cases["suffix_admission_refused"]["slice_queries"]==0,"separate unswept suffix obstacle")
    need(cases["off_height_support_refusal"]["witness"]["sample"]["height_error_mm"]==60,
         "height difference not measured")
    return max(r["frame_queries_after"] for r in cases.values())


def run_engine(binary,inputs):
    with tempfile.TemporaryDirectory(prefix="orom-j3-obstacle-") as work:
        p=Path(work)
        for name, raw in inputs.items():
            (p/name).write_bytes(raw)
        env={"HOME":work,"LC_ALL":"C","XDG_CACHE_HOME":str(p/"cache"),"XDG_CONFIG_HOME":str(p/"config"),
             "XDG_DATA_HOME":str(p/"data"),"GODOT_SILENCE_ROOT_WARNING":"1"}
        out=subprocess.run([str(binary),"--headless","--fixed-fps","60","--path",work,"--script","res://fixture.gd"],
                           env=env,cwd=work,text=True,capture_output=True,timeout=20)
        rows=[line.removeprefix(PREFIX) for line in out.stdout.splitlines() if line.startswith(PREFIX)]
        need(out.returncode==0 and not out.stderr.strip() and ENGINE in out.stdout and len(rows)==1 and
            not any(x in out.stdout for x in ("ERROR","WARNING")),f"unexpected Godot diagnostics: {out.stderr or out.stdout}")
        result=json.loads(rows[0])
        verify_native(result)
        return result


def diagram(evidence):
    r=evidence["native"]
    plan=r["toy_plan_xz_mm"]
    cases=r["cases"]
    terminal=cases["same_context_terminal_low_block"]["witness"]["sweeps"][-1]
    tail=cases["isolated_unswept_tail_body_identity"]["witness"]
    contents=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1100 470" role="img" aria-labelledby="title caption">',
      '<title id="title">Detached capsule geometry — three recorded cuts</title>',
      '<desc id="caption">Diagram of measured toy positions only, not a rendering or a stock route.</desc>',
      '<rect width="1100" height="470" fill="#101a25"/>',
      '<style>text{font-family:system-ui,sans-serif;fill:#ebf4fb}.h{font-size:25px;font-weight:700}.sub{font-size:14px;fill:#a9beca}.title{font-size:17px;font-weight:650}.note{font-size:13px;fill:#d6e1e8}.fine{font-size:11px;fill:#aac0cc}</style>',
      '<text class="h" x="24" y="42">Capsule clearance: the measured prefix is not the whole path</text>',
      '<text class="sub" x="24" y="66">Godot 4.6.3 fixture receipt • recorded toy plan in metres • diagram, not a stock scene render</text>']
    sx=.035
    for i,title,note in ((0,"A · Clear local prefix","17 support + 9 obstruction queries"),
                         (1,"B · New terminal block","Same context · raised 1.000 · body "+format(terminal["full_safe_fraction"],".3f")),
                         (2,"C · Suffix stays unverified","Separate tail body witness "+format(tail["full_safe_fraction"],".3f"))):
        left=20+i*362
        x0=left+19
        y0=277
        pt=lambda coords:(x0+coords[0]*sx,y0-coords[1]*sx)
        loc=lambda coords:"%0.2f,%0.2f"%pt(coords)
        def box(center, size, fill):
            x,y=pt((center[0]-size[0]/2,center[1]+size[1]/2))
            return f'<rect x="{x:.2f}" y="{y:.2f}" width="{size[0]*sx:.2f}" height="{size[1]*sx:.2f}" rx="4" fill="{fill}"/>'
        shown=plan["prefix"]
        if i==1:
            start,end=shown[-2:]
            u=terminal["full_safe_fraction"]
            stop=[a+(b-a)*u for a,b in zip(start,end)]
            shown=shown[:-1]+[stop]
        contents.extend([
          f'<rect x="{left}" y="90" width="342" height="315" rx="14" fill="#1c2a38" stroke="#304a5a"/>',
          f'<text class="title" x="{left+15}" y="120">{escape(title)}</text>',
          f'<text class="note" x="{left+15}" y="143">{escape(note)}</text>',
          box(plan["parked_center"],plan["parked_size"],"#607083"),
          f'<text class="fine" x="{left+91}" y="294">parked proxy</text>',
          f'<polyline points="{loc(plan["prefix"][0])} {loc(plan["prefix"][-1])}" fill="none" stroke="#ef9d96" stroke-width="2" stroke-dasharray="4 5"/>',
          f'<polyline points="{" ".join(loc(v) for v in shown)}" fill="none" stroke="#75d7a9" stroke-width="4" stroke-linejoin="round"/>',
          f'<polyline points="{" ".join(loc(v) for v in plan["suffix"])}" fill="none" stroke="#becbd4" stroke-width="2" stroke-dasharray="5 4"/>',
        ])
        for point in plan["prefix"]:
            x,y=pt(point)
            contents.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="4" fill="#bffbe0"/>')
        if i==1:
            contents.append(f'<polyline points="{loc(stop)} {loc(end)}" fill="none" stroke="#ed7873" stroke-width="3" stroke-dasharray="4 4"/>')
            contents.append(box(plan["terminal_low_center"],plan["terminal_low_size"],"#ed7873"))
            contents.append(f'<text class="note" x="{left+15}" y="329">80 mm block crosses final capsule leg.</text>')
        if i==2:
            contents.append(box(plan["tail_block_center"],plan["tail_block_size"],"#ed7873"))
            contents.append(f'<text class="note" x="{left+15}" y="329">Local prefix clear; tail enters a blocker.</text>')
        if i==0:
            contents.append(f'<text class="note" x="{left+15}" y="329">Direct line blocked; 8.702 m prefix clear.</text>')
        contents.append(f'<path d="M {left+15} 373 h 35" stroke="#d4dbe2" stroke-width="2"/><text class="fine" x="{left+58}" y="377">1 m</text>')
    contents.append('<text class="sub" x="24" y="443">Green = measured local clear portion. Dotted gray = outside this prefix proof. No actor moved or route granted.</text>')
    contents.append('</svg>')
    return "\n".join(contents)+"\n"


def capture(binary,repo):
    with binary.open("rb") as f:
        import hashlib
        need(hashlib.file_digest(f,"sha256").hexdigest()==ENGINE_SHA256,"expected exact official Godot 4.6.3 Linux")
    source=verify_inputs(repo)
    inputs={n:read(SRC/n) for n in FILES}
    reports=[run_engine(binary,inputs) for _ in range(4)]
    need(all(result==reports[0] for result in reports),"native records differ")
    need(all(read(SRC/n)==v for n,v in inputs.items()),"source updated during replay")
    evidence={"schema":"orom.j3.lr124.obstacle-replay/1","engine":ENGINE,"engine_sha256":ENGINE_SHA256,
        "upstream":source,"input_manifest_sha256":PIN_SHA256,"fresh_runs":4,"identical_quantized_records":True,
        "engine_cases":len(CASES),"max_fixture_query_calls_per_tick":verify_native(reports[0]),
        "source_sha256":{n:sha256(v).hexdigest() for n,v in inputs.items()},
        "runner_sha256":sha256(read(Path(__file__))).hexdigest(),"native":reports[0],
        "integration":"HOLD_NO_STOCK_OR_ACTOR_ROUTE_AUTHORITY"}
    evidence["diagram_sha256"]=sha256(diagram(evidence).encode()).hexdigest()
    return evidence


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot",type=Path,required=True)
    parser.add_argument("--git-dir",type=Path,required=True)
    parser.add_argument("--receipt",type=Path)
    parser.add_argument("--diagram",type=Path)
    args=parser.parse_args()
    r=capture(args.godot.resolve(),args.git_dir.resolve())
    if args.receipt:
        args.receipt.write_text(json.dumps(r,sort_keys=True,indent=2,allow_nan=False)+"\n",encoding="utf-8")
    if args.diagram:
        args.diagram.write_text(diagram(r),encoding="utf-8")
    print(f'{r["engine_cases"]} geometry cases × {r["fresh_runs"]} exact Godot runs; {r["max_fixture_query_calls_per_tick"]} query-call peak; no authority.')
