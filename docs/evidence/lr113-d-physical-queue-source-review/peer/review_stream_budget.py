#!/usr/bin/env python3
"""Independent exact stock source / portable stream-region peer; no engine."""
import argparse
from collections import Counter
from hashlib import sha1,sha256
import importlib.util
from itertools import product
import json
import math
from pathlib import Path
import re
import subprocess
import sys

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="28580bf13c9eeb0cde495abd7f51ccd08a826682"
INBOX="1ab48711d973cef776fe35777722405a4612895a"
MANIFEST="5ccb5082b1d633c640defc792e900bab440ec1c5202b1e34fbe955f0ef8bc222"
REPLAY="04c57d6579602962bf17dca61bb39633d5cbcab42d8e8f1f5708c8a96e77e33d"
SOURCE="0495274b46ffdfc8f6183d2f91879adb5eb5f18a1ddefeca585c479caa3800a7"
CHECKER="ee005c4a100d244b3d07ce64101a6e0db21c70bb9e714cb621384d4745c28c4e"
K_SOURCE="game/lr113_stream_queue_budget/physical_queue_region.gd"
K_CHECKER="qa/replay_physical_queue_regions.py"
ROUTE="8aa426eb585b4726a5f6ed914715aa3a49782785ff2da3b58652bdcb3f45e976"
WEATHER="138eb6f2746645ccc350132ca82cc2f6771cdc31ab87acbebed192c3e67f5c7d"
ROUTE11="623c2cad96eddae9c0df6bd229a7b41ad884ab4158395474eba81d007ac62323"
RENDER="c6af4594a13e2a4bc362a722705f4277df0e92985f82a79f5a6ff2de823fd5c8"
ENGINE_COMMIT="35e80b3a8822a9df9be390814b62f44c0a9c69e8"

def need(ok,label):
    if not ok:
        raise ValueError(label)

def sha(v):
    return sha256(v).hexdigest()

def oid(kind,data):
    return sha1((kind+" "+str(len(data))+"\0").encode()+data).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.resolve()==p.absolute() and 0<p.stat().st_size<2_000_000,"inexact local input "+str(p))
    b=p.read_bytes()
    need(h is None or sha(b)==h,"SHA drift "+str(p))
    return b

def expect(s,*clauses):
    for x in clauses:
        need(x in s,"source clause missing "+x[:100])

def scoped_git(db,*argv):
    settings={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
        "GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0","GIT_ALLOW_PROTOCOL":""}
    return subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(db),*argv],
                          check=True,capture_output=True,timeout=12,env=settings).stdout

def archived(a):
    d=a.candidate
    index=json.loads(read(d/"freeze-manifest.json",MANIFEST))
    expected=set(index["files"])|{"freeze-manifest.json"}
    found={k.relative_to(d).as_posix() for k in d.rglob("*") if k.is_file()}
    need(found==expected,"unexpected author archive member")
    inputs={}
    for name,x in index["files"].items():
        z=read(d/name,x["sha256"]); need(len(z)==x["bytes"],"exact archive bytes");inputs[name]=z
    need(sum(map(len,inputs.values()))==135050 and sha(inputs[K_SOURCE])==SOURCE and sha(inputs[K_CHECKER])==CHECKER and
         sha(inputs["source-replay.json"])==REPLAY,"author first-class pins")
    need(index["owner_lr122"]==OWNER and index["owner_ledger_git_blob"]==INBOX and index["stock"]==BASE and index["stock_tree"]==TREE and
         index["named_controls"]==59 and index["geometry_cases_across_numeric_modes"]==19968 and
         index["reconcile_samples_across_numeric_modes"]==30 and index["timing_or_fps_measured"] is False,"author receipt manifest provenance")
    handoff=json.loads(inputs["handoff.NON_RUNNABLE.json"])
    need(handoff["candidate_activation"] is False and handoff["native_or_mobile_run"] is False and
         handoff["actual_loader_or_epoch_authority"] is False and handoff["physical_draft_only"] is True,"bounded handoff")
    read(a.prior_route/"freeze-manifest.json",ROUTE)
    read(a.prior_weather/"freeze-manifest.json",WEATHER)
    read(a.shared/"orom-lr113-mobile-npc-scheduling-budget-v1.1/freeze-manifest.json",ROUTE11)
    read(a.shared/"orom-lr113-mobile-render-budget-source/freeze-manifest.json",RENDER)
    subprocess_reply=subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(d/K_CHECKER),
        "--stock-git",str(a.stock_git),"--parser-dir",str(a.parser_dir),"--prior-route",str(a.prior_route),
        "--prior-weather",str(a.prior_weather)],cwd=d,timeout=80,check=True,capture_output=True)
    need(subprocess_reply.stdout==inputs["source-replay.json"],"exact archived replay byte parity")
    spec=importlib.util.spec_from_file_location("exact_source_stream_projection",d/K_CHECKER)
    m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m)
    r=json.loads(inputs["source-replay.json"])
    need(r["candidate_sha256"]==SOURCE and r["stock_unchanged"] and r["disconnected_not_wired"] and r["named_check_count"]==59
         and len(r["portable"])==2 and all(len(x["fixed_logical_samples"])==15 for x in r["portable"]),"exact receipt bounds")
    return m,inputs[K_SOURCE].decode(),r

def inventory(a,m,c,receipt):
    def git(*argv):return scoped_git(a.stock_git,*argv)
    pre=git("cat-file","commit",BASE)
    need(oid("commit",pre)==BASE and pre.startswith(("tree "+TREE+"\n").encode()) and oid("tree",git("cat-file","tree",TREE))==TREE,
         "verify public source Git graph")
    scopes=("world_stream","rural_layout","main","rural_world","rural_delivery","rural_fauna","rural_goat","world_save","lan_session")
    pins={};out={}
    donor=a.shared/"orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project"
    for k in scopes:
        p="game/"+k+".gd"; raw=git("cat-file","blob",BASE+":"+p); i=oid("blob",raw)
        need(git("ls-tree",TREE,"--",p)==("100644 blob "+i+"\t"+p+"\n").encode(),"exact stock file object "+p)
        need(read(donor/p)==raw,"raw locally preserved donor agrees "+p)
        out[k]=raw.decode();pins[k]={"git_blob":i,"sha256":sha(raw),"bytes":len(raw)}
        if k in receipt["stock_texts"]:
            need([i,sha(raw)]==receipt["stock_texts"][k],"same author stock object")
    w=out["world_stream"];f=m.fn;lay=out["rural_layout"]
    expect(w,"const GRID_STEPS:=[2.0,4.0,8.0,32.0]","const RECONCILE_MS:=220","const MAX_OBSERVERS:=8",
             "const MAX_PINS:=4","const MAX_CELLS:=384","const MAX_PHYSICS_CELLS:=240","const MAIN_BUDGET_US:=2000",
             "const RETAIN_MARGIN:=16.0","const UNLOAD_DELAY_MS:=1800")
    expect(lay,"const BOUNDS := Rect2(-768.0,-24.0,1536.0,2176.0)","const LEGACY_BOUNDS := Rect2(-120.0,-24.0,240.0,240.0)")
    base=f(w,"_request_region");candidate=f(c,"contribute_physical")
    cb=candidate[candidate.index("\tvar a:="):candidate.rfind("\treturn true")]
    need(cb.replace("not _exposes_streamed_area(rect)","MeshBuilder.parts(rect).is_empty()")==base,"one exact source predicate substitution")
    need(all(f(w,k)==f(c,k) for k in ("cell_for","_cell_rect","_distance")),"distance and indexing byte identity")
    expect(base,"var lod:=0 if physical else (1 if distance<MIDDLE_RADIUS else 2)",
           "var priority:=distance+(0.0 if physical else (10000.0 if lod==1 else 20000.0))",
           "old.lod=mini(int(old.lod),lod)","old.physics=bool(old.physics) or physical",
           "old.visible=bool(old.visible) or visible","old.priority=minf(float(old.priority),priority)")
    before=f(w,"parts","\t");af=f(c,"_exposes_streamed_area")
    comparisons=("overlap.position.x>rect.position.x","overlap.end.x<rect.end.x",
                 "overlap.position.y>rect.position.y","overlap.end.y<rect.end.y")
    expect(before,"if not rect.has_area():return result","rect.intersection(Rural.LEGACY_BOUNDS)",
        "if not overlap.has_area():result.append(rect);return result",*(f"if {k}:result.append(" for k in comparisons))
    expect(af,"if not rect.has_area():return false","rect.intersection(Rural.LEGACY_BOUNDS)","if not overlap.has_area():return true",*comparisons)
    need(len(re.findall(r"result.append\(",before))==5 and not re.search(r"\b(?:Array|append)\b",af.split("# Exact",1)[0]),
         "one full rectangle or up to four ordered original strips")
    # Count installed callers, not speculative usage.
    req=[l.strip() for l in w.splitlines() if "_request_region(" in l]
    need(len(req)==4 and req[1:]==["if not _observers.is_empty():_request_region(wanted,_observers[0],VIEW_RADIUS,false,true)",
         "for at in _observers:_request_region(wanted,at,PHYSICS_RADIUS,true,false)",
         "for pin in _pins:_request_region(wanted,pin.at,float(pin.radius),true,false)"],"exact source caller dispatch")
    actual_text="\n".join(l.split("#",1)[0] for l in c.splitlines())
    need(len(re.findall(r"(?m)^static func ",actual_text))==5 and
         not re.search(r"(?m)^var |\b(Thread|SceneTree|Engine|FileAccess|RenderingServer|PhysicsServer3D|set_process|is_ground_ready|is_area_ready|_job|_serial|_queue|_final|chunk_ready|chunk_unloaded|_desired|_cells|emit|await)\b",
                       actual_text),"no loader, queue, storage, attachment, readiness, signals or cadence in candidate")
    rec=f(w,"_reconcile");proc=f(w,"_process");stages=f(w,"_finalize_one_stage");mesh=f(w,"build","\t")
    expect(rec,"var wanted:Dictionary={}","int(pin.expires)>now","_distance(rect,_observers[0])<VIEW_RADIUS+RETAIN_MARGIN",
           "_distance(rect,at)<PHYSICS_RADIUS+RETAIN_MARGIN","a.cell.x<b.cell.x","a.cell.y<b.cell.y",
           "if not _job.is_empty() and _job.cell==cell:continue","if not _final.is_empty() and _final.cell==cell:continue",
           "last_physical)<UNLOAD_DELAY_MS","_queue.append(request.duplicate())")
    expect(f(w,"set_observers"),"not value.is_finite()","Rural.BOUNDS.has_point","length_squared()<64.0",
           "accepted.size()==MAX_OBSERVERS","distance_squared_to(_observers[i])>16.0","if moved:_last_reconcile=-10000")
    expect(f(w,"pin_ground"),"not at.is_finite()","not is_finite(radius)","not is_finite(seconds)","Rural.BOUNDS.has_point",
           "clampf(radius,0.0,64.0)","clampf(seconds,0.25,5.0)","_pins.size()>=MAX_PINS")
    cpl=proc[proc.index("var accepted:=false"):proc.index("if accepted:")]
    val=proc[proc.index("if not bool(request.get"):proc.index("_serial+=1")]
    obs=stages.split("var obsolete:=",1)[1].split("\n",1)[0]
    expect(cpl,"_desired.has(output.cell)","int(_desired[output.cell].lod)==int(output.lod)","bool(_desired[output.cell].physics)==bool(output.physics)")
    expect(val,"_desired.has(request.cell)","int(request.lod)!=int(_desired[request.cell].lod)","bool(request.physics)!=bool(_desired[request.cell].physics)")
    expect(obs,"not _desired.has(cell)","int(_desired[cell].lod)!=int(_final.lod)","bool(_desired[cell].physics)!=bool(_final.physics)")
    need(not any(x in cpl+val+obs for x in ("serial","visible","rect","generation","epoch")),"no fresh-serial freshness proof")
    expect(proc,"_serial+=1","request.serial=_serial","Thread.PRIORITY_LOW",
           "_thread.wait_to_finish()","while not _final.is_empty() and stages<3:","Time.get_ticks_usec()-batch_started>=MAIN_BUDGET_US",
           "Time.get_ticks_msec()-int(_cells[cell].last_wanted)<=UNLOAD_DELAY_MS:continue")
    expect(mesh,'"serial":job.serial',"var step:float=GRID_STEPS[int(job.lod)]","var regions:=parts(job.rect)",
           "zs=merge_axis(zs,legacy_axis","xs=merge_axis(xs,legacy_axis","if job.physics and regular:",
           "if job.physics and heightmap.is_empty():","values[index]=heights[index]/step")
    expect(stages,"if _final.physics:","body.collision_layer=1;body.collision_mask=0", "HeightMapShape3D.new()",
           "ConcavePolygonShape3D.new()","collision.scale=Vector3.ONE*float(_final.heightmap.step)",
           "_final.visual.visible=bool(_desired[cell].visible)","_cover(cell,bool(_desired[cell].visible))",
           "Engine.get_physics_frames()","chunk_ready.emit(cell,bool(_final.physics))")
    expect(f(w,"_remove_cell"),"_cover(cell,false)","chunk_unloaded.emit(cell)")
    expect(f(w,"is_ground_ready"),"_configured","at.is_finite()","_legacy(","_cells.has(cell)","record.physics",
           "is_instance_valid(record.body)","Engine.get_physics_frames()>int(record.ready_frame)")
    expect(f(w,"is_area_ready"),"for part in MeshBuilder.parts(rect)","var center:=part.get_center()")
    expect(f(w,"shutdown"),"_thread.wait_to_finish()","_queue.clear()","_desired.clear()")
    expect(out["rural_world"],"if stream!=null: stream.set_observers(observers)","return stream==null or stream.is_ground_ready(at)")
    expect(out["main"],"rural_world.set_observers(locations)","world_stream.is_area_ready(ahead,5.0)","world_stream.pin_ground(ahead,8.0,2.0)")
    expect(out["world_save"],"game.world_stream.pin_ground(value.player.position,12,5)","game.world_stream.is_area_ready(_pending.player.position,6)")
    expect(out["rural_delivery"],'stream.has_method("is_area_ready")',"stream.is_area_ready(at,radius)")
    expect(out["rural_fauna"],"stream.is_area_ready(row.position,2.0)")
    expect(out["rural_goat"],"manager.stream.is_area_ready(global_position+desired*.5,1.2)")
    return out,{"pinned_paths":pins,"exact_stock_request_call_sites":req[1:],"cut_stock_body_sha256":sha(base.encode()),
        "mesh_parts_unchanged_sha256":sha(before.encode()),"visual_untouched":True,"grid_steps_m":[2,4,8,32],
        "readiness_area_still_uses_real_parts_centers":True,"stock_collision_layer_mask":[1,0],
        "stock_worker_heightmap_for_regular_whole_physical_cells_concave_seams_otherwise":True,
        "finalization_not_same_as_ground_readiness_later_physics_frame":True,
        "preexisting_tuple_only_slot_and_serial_transport":True,
        "caps_retention_queue_event_gameplay_cuts_are_outside_candidate":True}

def bounds4(r):
    x,y,w,h=r
    return (x,y,x+w,y+h)

def oracle(r,legacy):
    x,z,e,b=bounds4(r); lx,lz,le,lb=bounds4(legacy)
    if not (r[2]>0 and r[3]>0):
        return [],"original_no_area",()
    i,j,k,q=max(x,lx),max(z,lz),min(e,le),min(b,lb)
    if i>=k or j>=q:
        return [r],"no_positive_overlap",("whole",)
    raw=[("left",(x,z,i-x,b-z)),("right",(k,z,e-k,b-z)),
         ("top",(i,z,k-i,j-z)),("bottom",(i,q,k-i,b-q))]
    output=[(label,rect) for label,rect in raw if rect[2]>0 and rect[3]>0]
    return [x[1] for x in output],"four_strip_complement" if output else "fully_legacy",tuple(x[0] for x in output)

def area(r):
    return r[2]*r[3]

def overlap(a,b):
    x,y,e,f=bounds4(a);u,v,h,i=bounds4(b)
    return max(0,min(e,h)-max(x,u))*max(0,min(f,i)-max(y,v))

def meaningful_geometry(m,tools,geo):
    world=tuple(geo.BOUNDS.repr());legacy=tuple(geo.LEGACY_BOUNDS.repr())
    grid=[]
    for x,z in product(range(24),range(34)):
        r=(world[0]+64*x,world[1]+64*z,64,64)
        actual=tools.cell_rect(m.I2(x,z))
        need(tuple(actual.repr())==r,"independent exhaustive clipped bounds")
        grid.append((x,z,r))
    selected=Counter()
    grid_hash=sha256()
    for x,z,r in grid:
        math_rects,status,labels=oracle(r,legacy)
        stock=[tuple(q.repr()) for q in tools.parts(m.R(*r))]
        edge=tools.has_area(m.R(*r))
        need(stock==math_rects and edge==bool(stock),f"independent full-grid partition {x},{z}")
        need(all(overlap(p,legacy)==0 for p in stock) and all(overlap(a,b)==0 for i,a in enumerate(stock) for b in stock[i+1:]),
             "strip overlap hot cut")
        need(sum(map(area,stock))==area(r)-overlap(r,legacy),"exact integer coverage conservation")
        selected[status]+=1;selected["ordered_parts"]+=len(stock);selected["exterior_area_m2"]+=sum(map(area,stock))
        for direction in labels:selected[direction]+=1
        grid_hash.update((json.dumps([x,z,r,stock],separators=(",",":"))+"\n").encode())
    want={"no_positive_overlap":800,"four_strip_complement":10,"fully_legacy":6,"whole":800,
          "ordered_parts":812,"left":4,"right":4,"bottom":4,"exterior_area_m2":int(area(world)-area(legacy))}
    need(selected==want,"exact static census")
    adversarial={
      "all_four":[-121,-25,242,242],"only_left":[-121,-24,2,10],"only_right":[119,0,2,10],
      "only_top":[-10,-26,20,3],"only_bottom":[-10,215,20,2],"edge_only":[-123,100,3,5],
      "contains_legacy_exactly":[-120,-24,240,240],"zero_width":[-120,-25,0,240],
      "negative_width":[-120,-25,-2,240],"negative_height":[-120,-25,1,-240],
      "only_corner":[120,216,1,1],"diagonal_partial":[119,215,3,3]}
    outcomes={}
    for tag,r in adversarial.items():
        expected,typ,labels=oracle(tuple(r),legacy)
        measured=[tuple(p.repr()) for p in tools.parts(m.R(*r))]
        need(measured==expected and tools.has_area(m.R(*r))==bool(expected),"adverse independent oracle "+tag)
        outcomes[tag]={"strips":labels,"branch":typ,"parts":measured}
    need(outcomes["all_four"]["strips"]==("left","right","top","bottom"),"all four ordered comparison proof witness")
    # Near-edge rounding probes compare the exact two source branches *after*
    # Rect2's selected projection. No new mathematical containment assumption
    # is made for collapsed endpoints under sub-ULP widths.
    near=0; exposed=Counter()
    for x,z,dx,dz in product((-120.,120.),(-24.,216.),(-2**-8,-2**-16,-2**-22,0.,2**-22,2**-16,2**-8),
                            (2**-22,2**-16,.25,1.)):
        for mode,r in (("x",m.R(x+dx,z,abs(dz),1.)),("z",m.R(x,z+dx,1.,abs(dz)))):
            expected=bool(tools.parts(r));actual=tools.has_area(r)
            need(expected==actual,"sub-ULP predicate disagreement")
            exposed[mode]+=int(actual);near+=1
    return {"world_rect":world,"legacy_rect":legacy,"integer_full_grid_checked":len(grid),
      "positive_stream_cells":selected["no_positive_overlap"]+selected["four_strip_complement"],"stock_full_grid":dict(selected),
      "grid_area_and_order_sha256":grid_hash.hexdigest(),"analytic_adverse_branches":outcomes,
      "near_ulp_cases":near,"near_ulp_exposed":dict(exposed),
      "original_parts_function_still_used_to_make_actual_ordered_geometry":True}

def requests(m,tools,geo):
    B=m.V3;D=m.D
    world=tuple(geo.BOUNDS.repr()); legacy=tuple(geo.LEGACY_BOUNDS.repr())
    cases=[(-768,-24,80),(-768,2151,80),(767,-24,80),(767,2151,80),
           (-120,216,0),(120,216,0),(130,220,5),(-704,40,64),(-719,809,72),
           (0,96,0),(-250,800,80),(280,1530,80),(-743,42,0),(119,215,2)]
    def model_keys(x,z,r):
        def cell(o):
            return (math.floor((o[0]-world[0])/64),math.floor((o[1]-world[1])/64))
        a=cell((x-r,z-r));b=cell((x+r,z+r))
        wanted=[]
        for i,j in product(range(max(0,a[0]),min(23,b[0])+1),range(max(0,a[1]),min(33,b[1])+1)):
            L,U=world[0]+64*i,world[1]+64*j
            dx=x-max(L,min(x,L+64)); dz=z-max(U,min(z,U+64))
            if dx*dx+dz*dz<=r*r and oracle((L,U,64,64),legacy)[0]:wanted.append((i,j))
        return wanted
    evidence={}
    for x,z,r in cases:
        q=B(x,9,z)
        old=D();new=D()
        tools.before(old,q,r,True,False)
        need(tools.after(new,q,r,True,False) is True,"physical draft direct accepts valid applicable input")
        shapes=m.request_shape(old); result=m.request_shape(new)
        need(shapes==result and [(row[0],row[1]) for row in result]==model_keys(x,z,r),
             "independent topology, radius clamp/equality and lexical region loop")
        need(all(v[3:6]==(0,True,False) for v in result),"physical-only request uses LOD0, physics true, visibility false")
        evidence[f"{x}/{z}/{r}"]={"cell_count":len(result),"first":result[:1],"last":result[-1:]}
    need(evidence["0/96/0"]["cell_count"]==0,"valid applicable empty is not a refusal or readiness")
    # Future hypothetical input seam only: existing visual draft becomes mixed
    # through stock merge. The optimizer must never serve visual/mixed calls.
    q=B(280,92,1530)
    orig=D();new=D()
    tools.before(orig,q,384.,False,True); tools.before(new,q,384.,False,True)
    before=m.request_shape(orig); retained=next(k for k,v in orig.items() if v.lod==2)
    lod_distribution=Counter(v.lod for v in orig.values())
    need(set(lod_distribution)=={1,2},"stock visual uses middle/far LOD")
    tools.before(orig,q,80.,True,False); need(tools.after(new,q,80.,True,False),"physical part after visual draft")
    need(m.request_shape(orig)==m.request_shape(new) and len(orig)==len(before) and
         [(x[0],x[1]) for x in before]==[(x[0],x[1]) for x in m.request_shape(new)],"preserved first insertion and merged slot order")
    need(all(v.visible and v.lod==0 and 0<=v.priority<=80 for v in new.values() if v.physics) and new[retained].lod==2 and
         new[retained].visible and not new[retained].physics,"min/OR merge and unaffected LOD2 far survivor")
    reversed_old=D();reversed_new=D()
    tools.before(reversed_old,q,80.,True,False); need(tools.after(reversed_new,q,80.,True,False),"physical first slot")
    tools.before(reversed_old,q,384.,False,True);tools.before(reversed_new,q,384.,False,True)
    need(m.request_shape(reversed_old)==m.request_shape(reversed_new),"reverse contribution order remains stock")
    # A matching cell exactly at radius remains accepted, strict '>' only.
    at=B(-725,12,813);cell=m.I2(1,13)
    pure=D();tools.after(pure,at,21.,True,False)
    need(tools.distance(tools.cell_rect(cell),at)==21 and cell in pure,"exact accepted equality at negative-coordinate grid boundary")
    return {"cross_checked_direct_stock_physical_requests":evidence,"visual_mode_one_two":dict(lod_distribution),
            "matched_visible_physical_rows_after_overlap":sum(v.physics for v in new.values()),
            "exact_radius_equal_cell_admitted":(cell.x,cell.y,21),"not_a_ground_readiness_api":True}

def refused_and_fallback(m,tools):
    V=m.V3;D=m.D
    base=(280.,92.,1530.)
    cases=[]
    for idx in range(3):
        for bad,label in ((math.nan,"nan"),(math.inf,"pos_inf"),(-math.inf,"neg_inf")):
            c=list(base);c[idx]=bad
            cases.append((f"bad_axis_{idx}_{label}",V(*c),80.,True,False,False,False))
    for bad,label in ((math.nan,"nan"),(math.inf,"inf"),(-math.inf,"negative_infinity"),(-.0001,"negative")):
        cases.append(("bad_radius_"+label,V(*base),bad,True,False,False,False))
    cases.extend([("locked_outer",V(*base),80.,True,False,True,False),
       ("no_mode",V(*base),80.,False,False,False,False),
       ("stock_visual",V(*base),384.,False,True,False,True),
       ("stock_mixed",V(*base),64.,True,True,False,True),
       ("out_of_contract_but_finite_physical_radius",V(*base),80.00001,True,False,False,True),
       ("just_outside_right_exclusive",V(768.,92.,1530.),8.,True,False,False,True),
       ("just_outside_bottom_exclusive",V(280.,92.,2152.),8.,True,False,False,True),
       ("finite_just_outside_left",V(-768.25,15.,600.),8.,True,False,False,True)])
    observed={}
    def seed():
        w=D()
        tools.before(w,V(*base),384.,False,True)
        return w
    for why,q,r,ph,vis,locked,fallback in cases:
        w=seed()
        w.readonly=locked
        keys=list(w);before=m.request_shape(w);values=[id(w[k]) for k in keys]
        decision,raw=m.metered(lambda:tools.after(w,q,r,ph,vis))
        need(decision is False and list(w)==keys and before==m.request_shape(w) and values==[id(w[k]) for k in keys],
             "no-write refusal (deep values, keys and identity) "+why)
        need(not raw.get("radius_distance_calculations",0) and not raw.get("allocationless_predicates",0),"refusal happened before projection")
        outcome={"declined_before_work":True,"draft_entries_and_identity_unchanged":True}
        if fallback:
            stock=seed();tools.before(stock,q,r,ph,vis)
            tools.before(w,q,r,ph,vis)
            need(m.request_shape(w)==m.request_shape(stock),"valid separate fallback exact original "+why)
            outcome["fallback_rows"]=len(stock);outcome["fallback_new_keys"]=len(stock)-len(keys)
        else:
            outcome["malformed_not_replayed_into_original"]=True
        observed[why]=outcome
    need(len(cases)==21 and all(observed[k]["fallback_new_keys"]>0 for k in (
        "just_outside_right_exclusive","just_outside_bottom_exclusive","finite_just_outside_left")),
        "finite exterior fallback proven necessary")
    # Deliberately malformed nested rows are NOT admitted input for the
    # current reconcile-generated dictionary. The helper's outer guard
    # doesn't validate them and neither does the shared original loop.
    class NestedLocked(D):
        def __setitem__(self,k,v):
            if self.readonly:raise RuntimeError("portable read-only request row")
            return super().__setitem__(k,v)
    q=V(*base);orig=D();tools.before(orig,q,80.,True,False)
    discovered=list(orig)
    need(len(discovered)>=4,"not enough cells for late malformed unsafe schema")
    badkey=discovered[2]
    witness=[]
    for malformed in ("nested_untyped","nested_missing_lod","nested_read_only"):
        counts=[]
        for who,fn in (("stock",tools.before),("candidate",tools.after)):
            value={"nested_untyped":70,"nested_missing_lod":D({"physics":True}),"nested_read_only":
                   NestedLocked({"lod":1,"physics":False,"visible":True,"priority":777.},readonly=True)}[malformed]
            w=D({badkey:value})
            try:
                fn(w,q,80.,True,False)
            except (AttributeError,KeyError,RuntimeError,TypeError) as err:
                counts.append((who,type(err).__name__,[(x.x,x.y) for x in list(w)[1:]]))
            else:
                raise ValueError("malformed nested row silently accepted in synthetic model")
        need(counts[0][1:]==counts[1][1:] and len(counts[0][2])==2,"both projections share typed draft precondition and partial prefix")
        witness.append({"shape":malformed,"draft_seed":(badkey.x,badkey.y),"projected_exception":counts[0][1],
                        "two_prior_cells_already_touched":counts[0][2],"not_reachable_in_pinned_fresh_stock_reconcile":True})
    return {"typed_candidate_argument_and_outer_readonly_guards":observed,"intentional_invalid_nested_draft_probes":witness,
            "remain_private_to_fresh_reconcile_generated_draft":True,"not_a_general_defensive_nested_draft_validator":True,
            "no_native_exception_claim":True}

def tuple_controls(m,tools):
    D=m.D;A=m.A;I=m.I2;V=m.V3;NS=m.NS
    cell=I(15,17); next_cell=I(16,17)
    samples=Counter(); notable={}
    for desired,lod_equals,shape_equals,visibility,serial_value in product(
        (False,True),(False,True),(False,True),(False,True),(-9400,0,2007,None)):
        surface=D(cell=cell,lod=0 if lod_equals else 1,physics=shape_equals,visible=visibility,priority=0.)
        queued=D(cell=cell,lod=0,physics=True,visible=not visibility,priority=0.)
        q2=D(cell=next_cell,lod=0,physics=True,visible=False,priority=1.)
        right=D({cell:surface}) if desired else D()
        right[next_cell]=q2
        ctx=NS(_desired=right,_queue=A([queued,q2]),_observers=A([V.ZERO]),_backdrop=None)
        output=D(cell=cell,lod=0,physics=True,visible=not visibility)
        if serial_value is not None:output.serial=serial_value
        complete=tools.complete(ctx,output)
        selected=tools.pop(ctx)
        expect_old=desired and lod_equals and shape_equals
        need(complete is expect_old and selected.cell==(cell if expect_old else next_cell),
             "expanded original physical-slot tuple / dispatch matrix")
        if expect_old:
            samples["tuple_accepts"]+=1
            if serial_value in (-9400,None):samples["same_tuple_old_or_missing_serial_also_accepted"]+=1
        else:
            samples["wrong_or_absent_tuple_refused"]+=1
        if serial_value==-9400 and expect_old and visibility:
            notable={"cell":(cell.x,cell.y),"received_serial":serial_value,"result_accepted":complete,
                     "different_output_visible_from_current_desired":True,"native_attachment_not_tested":True}
    need(samples["tuple_accepts"]==8 and samples["wrong_or_absent_tuple_refused"]==56 and
         samples["same_tuple_old_or_missing_serial_also_accepted"]==4,"complete test count")
    # Backdrop is a separate stock branch using current observer presence and
    # *no* current backdrop. Never reinterpret it as a physical slot.
    backdrop=[]
    for observers,existing in product((False,True),(False,True)):
        line=NS(_desired=D(),_queue=A(),_observers=A([V.ZERO] if observers else []),
                _backdrop=object() if existing else None)
        result=tools.complete(line,D(backdrop=True,serial=-9400))
        need(result is (observers and not existing),"legacy backdrop branch not tuple/serial")
        backdrop.append((observers,existing,result))
    return {"physical_only_cases":64,"modeled_counts":dict(samples),"separate_stock_backdrop_cases":backdrop,
      "same_demand_old_completion_illustration":notable,"not_a_freshness_authority_fix":True}

def whole_counts(m,tools,geo,receipt):
    model={}
    scheduled={
       "no_current_observers_or_pins":m.config([]),
       "one_only_physical_zero_radius_in_legacy":m.config([],pins=[m.D(at=m.V3(0,7,96),radius=0.,expires=4001)]),
       "same_zero_radius_with_exterior_area":m.config([],pins=[m.D(at=m.V3(280,92,1530),radius=0.,expires=4001)]),
       "single_exact_bogiston_observer":m.config([m.V3(*geo.centers["bogiston"])]),
       "single_exact_chashmasor_observer":m.config([m.V3(*geo.centers["chashmasor"])]),
    }
    def summarized(row):
        keys=("array_instances","rect2_values_constructed","vector2_values","world_bounds_checks",
              "legacy_parts_calls","radius_distance_calculations","sort_predicate_entries","dictionary_duplicates","parts_array_references")
        return {x:row.get(x,0) for x in keys}
    for label,cfg in scheduled.items():
        s=m.context(4000,cfg,tools);t=m.context(4000,cfg,tools,candidate=True)
        _,a=m.metered(lambda:tools.rebuild(s));_,b=m.metered(lambda:tools.rebuild(t))
        shape=m.states(s,tools)
        need(shape==m.states(t,tools),"fresh small/full workload unchanged")
        model[label]={"stock":summarized(a),"candidate":summarized(b),"array_instances_avoided":a.get("array_instances",0)-b.get("array_instances",0),
                      "physics_and_visible_draft_size":len(s._desired),"archive_count_not_frequency":True}
    need(model["no_current_observers_or_pins"]["array_instances_avoided"]==0 and
         model["one_only_physical_zero_radius_in_legacy"]["array_instances_avoided"]==1 and
         model["same_zero_radius_with_exterior_area"]["array_instances_avoided"]==1,"zero or one operation examples")
    by={v["sample"]:v for v in receipt["fixed_logical_samples"]}
    late=by["simulated_every_observer_and_pin_budget"]
    a=by["ordinary_bogiston"];b=by["ordinary_chashmasor"];c=by["no_observers_old_backdrop"]
    need(12==a["parts_arrays_avoided"]==model["single_exact_bogiston_observer"]["array_instances_avoided"] and
         9==b["parts_arrays_avoided"]==model["single_exact_chashmasor_observer"]["array_instances_avoided"] and
         late["parts_arrays_avoided"]==94 and c["parts_arrays_avoided"]==0,
         "normal vs dense archive split")
    summaries={}
    for label in ("full_stock_work","full_candidate_work"):
        x=Counter()
        for v in by.values():x.update(v[label])
        need(dict(sorted(x.items()))==receipt["pooled_workload_not_runtime_frequency"][label],"sum entire modeled archive work no omissions")
        summaries[label]=summarized(x)
    return {"new_simple_full_reconcile_models":model,"archived_fifteen_rows_all_count_categories_retotaled":summaries,
       "split_stock_array_work_no_observers_Bogiston_Chashmasor_stress":{x["sample"]:x["parts_arrays_avoided"] for x in (c,a,b,late)},
       "stress_avoided_share_of_archive":94/259,
       "does_not_include_engine_allocation_time_or_mesh_construction":True,"net_savings_unestablished":True}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("shared","candidate","stock-git","parser-dir","prior-route","prior-weather"):
        p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args();need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    m,c,r=archived(a)
    stock,scope=inventory(a,m,c,r)
    report={}
    for x in r["portable"]:
        k=x["numeric_projection_bits"]; m.REAL_BITS=k
        geo=m.atlas(stock);tools=m.build_tools(stock,c,geo)
        report[k]={"full_geometry_oracle":meaningful_geometry(m,tools,geo),
                   "physical_lod_and_distance_oracle":requests(m,tools,geo),
                   "typed_refusals_valid_stock_fallback_and_nested_draft_boundary":refused_and_fallback(m,tools),
                   "stock_stale_slot_and_serial_controls":tuple_controls(m,tools),
                   "operation_counts_no_timing":whole_counts(m,tools,geo,x)}
    need(report[32]["full_geometry_oracle"]["grid_area_and_order_sha256"]==
         report[64]["full_geometry_oracle"]["grid_area_and_order_sha256"],"exact regular grid same in both numeric widths")
    read(a.candidate/"freeze-manifest.json",MANIFEST);read(a.candidate/"source-replay.json",REPLAY)
    for target,digest in ((a.prior_route,ROUTE),(a.prior_weather,WEATHER),
        (a.shared/"orom-lr113-mobile-npc-scheduling-budget-v1.1",ROUTE11),(a.shared/"orom-lr113-mobile-render-budget-source",RENDER)):
        read(target/"freeze-manifest.json",digest)
    result={"schema":"orom.lr113-D.independent-stream-physical-source-peer/1",
      "status":"ACCEPT_EXACT_BOUNDED_BOOLEAN_AND_PHYSICAL_DRAFT_PARITY__HOLD_ANY_LAYER_GRAFT_NATIVE_COLLISION_PROFILE_OR_UNTRUSTED_DRAFT",
      "pins":{"author_manifest":MANIFEST,"author_replay":REPLAY,"author_policy":SOURCE,"author_script":CHECKER,
              "stock":BASE,"tree":TREE,"owner_LR122":OWNER,"inbox_blob":INBOX,"earlier_weather":WEATHER,
              "earlier_d_route":ROUTE,"recent_d_route_v11_still_untouched":ROUTE11,"earlier_d_render":RENDER},
      "verified_stock_boundaries":scope,"candidate_transport_only":True,
      "prior_exact_archive_per_mode":{"named":59,"geometry":19968,"reconciliations":30,
          "interpreters":"standard and optimized, each with both real-number models"},
      "read_engine_geometry_source_only":{"source_commit":ENGINE_COMMIT,"engine_tag":"4.6.3-stable","native_execution":False,
          "rect2_h":{"git_blob":"2ba59fde3529a98fc98bcd3969e934a6048db897",
                "sha256":"77cda59d44fa475c53fb494bdcf043e7d31ec0428b418a4a7a380fb41d985650","bytes":11628},
          "api_contract":"positive extents, intersection with strict overlap, exclusive right/bottom for finite points; the caller finite checks matter"},
      "new_independent_projections":report,
      "not_changed_or_claimed":{"stock_or_author_packets_written":False,"game_or_engine_or_player_data_opened":False,
          "actual_readiness_state_collision_resource_or_worker_tested":False,"J3_J4_or_live_route_stream_written":False,
          "APK_PR_CI_release_integration_approval":False,"FPS_MS_CPU_Device_claim":False}}
    print(json.dumps(result,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (OSError,ValueError,TypeError,KeyError,AttributeError,RuntimeError,SyntaxError,subprocess.SubprocessError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)
