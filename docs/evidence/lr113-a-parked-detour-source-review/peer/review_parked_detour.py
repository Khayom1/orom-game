#!/usr/bin/env python3
"""Independent portable peer of the frozen parked-detour current-prefix source."""
import argparse,json,math,re,runpy,subprocess
from hashlib import sha1,sha256
from pathlib import Path

AUTHOR="8f89f43b256bc350eae69e3c5abb65a0ed5f4a0eca0339aed056627848535138"
REPLAY="46fcdf006d34f3ebdae52003cba131d847a3903cd404f971e32fa37ce366b48c"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
CHECKS=[]
HOLD="stale_job_original_goal_and_route_held"
ACCEPT="detour_candidate_with_current_fixture_checks"
SHORT="wait_budget_recheck_next_tick"

def must(label,ok):
    if not ok:raise ValueError(label)
    CHECKS.append(label)

def h(x):
    return sha256(x).hexdigest()

def oid(k,b):
    return sha1(("%s %d\0"%(k,len(b))).encode()+b).hexdigest()

def git(d,*argv):
    return subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(d),*argv],
           check=True,timeout=10,capture_output=True,env={"PATH":"/usr/bin:/bin","LC_ALL":"C",
             "GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null","GIT_ALLOW_PROTOCOL":"",
             "GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}).stdout

def freeze(d):
    p=d/"freeze-manifest.json";raw=p.read_bytes()
    if h(raw)!=AUTHOR:raise ValueError("author manifest")
    files=json.loads(raw)["source_files"]
    if {x.relative_to(d).as_posix() for x in d.rglob("*") if x.is_file() or x.is_symlink()}!=set(files)|{p.name}:
        raise ValueError("author inventory")
    for k,v in files.items():
        x=d/k;b=x.read_bytes()
        if x.is_symlink() or (len(b),h(b))!=(v["bytes"],v["sha256"]):raise ValueError(k)
    if files["source-replay.json"]["sha256"]!=REPLAY:raise ValueError("author exact receipt")
    return len(files)

def extract(s,name):
    m=re.search(r"(?ms)^func "+name+r"\([^\n]*\):?[^:\n]*:\n(.*?)(?=^(?:static )?func |\Z)",s)
    if not m:raise ValueError("no source function "+name)
    return m[1]

def audit(a,s):
    old=s["game/npc_obstacle_steering.gd"]; candidate=(a/"candidate/npc_obstacle_steering.gd").read_text()
    historic=json.loads(s["docs/evidence/lr006/parked-car-before.json"])
    record=json.loads(s["docs/evidence/lr006/receipt.json"])
    doc=s["docs/NPC_OBSTACLES_LR006.md"]
    must("archived before trace and later 31 Linux assertions are not current #90 or Android evidence",
         len(historic["samples"])==50 and len(historic["initial_route"])==11 and historic["samples"][-1]["state"]=="swim"
         and historic["initial_goal"]!=historic["final_goal"] and "passed **31 assertions**" in doc
         and "not an Android or clean-commit acceptance claim" in record["scope"])
    before=extract(old,"_advance");after=extract(candidate,"_advance");stage=extract(candidate,"_commit_current_prefix")
    bind=extract(candidate,"_job_current");opening=extract(candidate,"_begin")
    must("exact archived stock incremental validator publishes an earlier swept candidate directly",
         "var clearance:=_cast_clear(actor,_path[_edge],_path[_edge+1])" in before and
         "actor.route=result;_local_waypoints=local_count" in before and "actor.route==_original" not in old
         and "actor.global_position.distance_to(_origin)>.55" in before)
    must("candidate weak actor and exact owner, SceneTree, World3D, RID and route values captured/compared",
         all(k in opening for k in ("_actor_ref=weakref(actor)","_job_owner=actor.ecosystem","_job_tree=actor.get_tree()",
              "_job_world=actor.get_world_3d()","_job_rid=actor.get_rid()","_original.assign(actor.route)"))
         and all(k in bind for k in ("is_instance_valid(actor)","actor.is_inside_tree()","actor.is_physics_processing()",
             "_actor_ref.get_ref()==actor","actor.get_rid()==_job_rid","actor.get_tree()==_job_tree",
             "actor.get_world_3d()==_job_world","actor.ecosystem==_job_owner","retains_goal(actor)","actor.route==_original")))
    must("bound commit sequence reruns support and sweep, then guards frame and pose before one write",
         stage.index("if not _job_current")<stage.index("var frame:=Engine.get_physics_frames()")<
         stage.index("_commit_support(actor,at)")<stage.index("_cast_clear(actor,start,finish)")<
         stage.index("if not _job_current(actor) or Engine.get_physics_frames()!=frame or actor.global_position!=origin")<
         stage.index("actor.route=_candidate.duplicate()")<stage.index("waiting=false"))
    must("incomplete query holds and doesn't retain indices between calls",
         "for index in _path.size():" in stage and "for index in _candidate_local:" in stage and
         "if support<0:return" in stage and "if swept<0:return" in stage and "if not _reserve_queries(1):return" in stage)
    must("only current footprint gate changed; cadence and positive original resume still exact stock",
         extract(candidate,"steer")==extract(old,"steer") and
         "var result:=Vector3.ZERO if waiting else direction" in extract(candidate,"steer") and
         "waiting=false;_blocked_age=0.0" in extract(candidate,"steer") and
         "_phase.is_empty():cancellations+=1;_cancel()" in extract(candidate,"steer") and
         "waiting=false" not in extract(candidate,"_failed") and "waiting=false" not in extract(candidate,"_stale_job"))
    npc=s["game/npc.gd"]
    must("normal local NPC pops before steering and brakes gradually without teleporting",
         npc.index("route.pop_front()")<npc.index("obstacle_steering.steer(self")<
         npc.index("velocity.x = move_toward(velocity.x, direction.x * speed, delta * 5.5)")<npc.index("move_and_slide()")
         and 'if not near:_advance_far(value,delta)' in s["game/rural_life.gd"])
    must("pinned goal proximity is inherited strictly squared, not exact destination or semantic ID",
         extract(candidate,"retains_goal")==extract(old,"retains_goal") and
         "actor.destination.distance_squared_to(_saved_goal)<.0001" in extract(candidate,"retains_goal") and
         "actor.state==_saved_state" in extract(candidate,"retains_goal") and "actor.goal_id" not in bind and
         "actor.goal_id" not in extract(candidate,"retains_goal"))
    must("rejoin Y is deliberately recomputed before validation and exact old suffix begins after join",
         "var exact:Vector3=_original[_goal_index]" in after and "exact.y=float(actor.ecosystem.ground(exact.x,exact.z))" in after
         and "_path.append(exact)" in after and "for index in range(_goal_index+1,_original.size()):result.append(_original[index])" in after and
         "site.level+.02" in s["game/rural_anchors.gd"] and "result.append(data.nodes[cursor])" in s["game/rural_anchors.gd"])
    must("query cap is stock typed global 48; body sweep may consume per-segment slides beyond one",
         extract(old,"_reserve_queries")==extract(candidate,"_reserve_queries") and "const MAX_QUERIES_PER_FRAME:=48" in candidate and
         "const MAX_FLOOR_SLIDES:=8" in candidate and "for slide in MAX_FLOOR_SLIDES:" in extract(candidate,"_cast_clear") and
         "if not _reserve_queries(1):return -1" in extract(candidate,"_cast_clear") and
         "const MAX_COMMIT_SUPPORT_POINTS:=24" in candidate and "const MAX_COMMIT_SEGMENTS:=8" in candidate)
    return dict(archived_before_samples=len(historic["samples"]),archived_later_linux_assertions=31,
                current_native_reproduction=False)

def probes(a):
    ns=runpy.run_path(str(a/"dry_commit_model.py"),run_name="immutable_portable_detour_model")
    class Exports:
        pass
    m=Exports()
    for k,v in ns.items():setattr(m,k,v)
    r=m.ORIGINAL; stop=m.ORIGIN; end=m.END
    original=m.Scope("fixture_resident","local_owner_object",13,23,43,m.GOAL,"walk",r,stop,400)
    job=m.Job(original,m.RAW,m.LOCAL,5)
    car=m.Blocker("parked_inert_box",-252.4,799.,-248.2,801.,1.65)
    scene=m.Site("read_only_synthetic_support_and_sweeps",(car,),(),(),(),(-265.,788.,-240.,813.))
    intended=m.LOCAL+r[6:]
    positive=m.commit(job,original,original,scene)
    must("current clear positive bypass preserves exact suffix, emits no effects",
         positive.reason==ACCEPT and positive.proposal==intended and positive.queries==23 and
         positive.effects==() and not positive.walking_released_in_model)
    must("positive projected bypass actually bypasses same original route blocker",
         m.intersects(stop,end,scene) and all(not m.intersects(x,y,scene) for x,y in zip((stop,)+m.LOCAL,m.LOCAL)))
    stepped=(stop[0]+.035,stop[1],stop[2]); adjusted=((stop[0]+.3,stop[1],stop[2]),)+r[1:]
    start=original._replace(route=adjusted)
    popjob=job._replace(start=start)
    intact=start._replace(foot=stepped)
    popped=intact._replace(route=adjusted[1:])
    intact_out=m.commit(popjob,intact,intact,scene)
    popped_out=m.commit(popjob,popped,popped,scene)
    must("route-equality gate isolated: .30→.265 m crosses stock .28 pop, .035 stays inside commit .055",
         math.dist(stop,adjusted[0])>.28 and math.dist(stepped,adjusted[0])<.28 and
         math.dist(stop,stepped)<.055 and intact_out.reason==ACCEPT and popped_out.reason==HOLD
         and popped_out.queries==0 and popped_out.proposal==() and popped.goal==start.goal)
    terminal=m.commit(popjob,intact,popped,scene)
    must("same .035 unchanged-origin job declines a terminal same-goal pop too",
         terminal.reason==HOLD and terminal.queries==23 and terminal.proposal==())
    matched=[]
    for key,replacement in (("actor","different_actor_object"),("owner","same_role_different_owner"),("world",24),
                 ("tree",14),("body",44),("physics_frame",401),("foot",(stop[0],stop[1]+.000001,stop[2]))):
        a1=original._replace(**{key:replacement});a2=m.commit(job,original,a1,scene)
        must("isolated terminal bind "+key,a2.reason==HOLD and not a2.walking_released_in_model and not a2.proposal)
        matched.append([key,a2.reason,a2.queries])
    for key,replacement in (("actor","duplicate_role_new_actor"),("owner","other_manager_same_scene"),("world",25),("body",45),("tree",15)):
        a1=original._replace(**{key:replacement});a2=m.commit(job,a1,a1,scene)
        must("isolated initial bind "+key,a2.reason==HOLD and a2.queries==0 and not a2.effects)
    blocked=[
       ("middle_reopened_iteration_then_new_box",m.Blocker("inert_mid",-249.9,802.05,-249.6,802.45,1.55),"failed_current_overhead_sweep",1),
       ("last_leg_low_box",m.Blocker("inert_last_low",-247.94,800.7,-247.58,800.97,.08),"failed_current_full_body",2),
    ]
    changes=[]
    for label,external,want,index in blocked:
        cur=scene._replace(blockers=scene.blockers+(external,))
        edges=list(zip((stop,)+m.LOCAL,m.LOCAL))
        where=[i for i,(l,u) in enumerate(edges) if m.intersects(l,u,cur)]
        a2=m.commit(job,original,original,cur)
        must("previously clear local edge re-swept after changed blocker: "+label,
             where==[index] and a2.reason==want and a2.proposal==() and not a2.walking_released_in_model)
        changes.append((label,where,a2.reason,a2.queries))
    tailblock=m.Blocker("inert_suffix",-245.92,799.93,-245.70,800.12,1.6)
    cur=scene._replace(blockers=scene.blockers+(tailblock,))
    a2=m.commit(job,original,original,cur)
    must("untouched far suffix is not certified by short positive prefix",
         a2.reason==ACCEPT and a2.proposal==intended and
         m.intersects(r[6],r[7],cur) and not m.intersects(end,r[6],cur))
    almost=m.commit(job,original,original,scene,remaining=22)
    retry=m.commit(job,original,original,scene._replace(blockers=scene.blockers+(blocked[0][1],)),remaining=23)
    must("next attempt reruns first sweeps and doesn't count previous no-budget success",almost.reason==SHORT and
         not almost.walking_released_in_model and retry.reason==blocked[0][2] and retry.proposal==())
    unknown=m.commit(job,original,original,scene,remaining=48,front="unknown")
    reopen=m.commit(job,original,original,scene._replace(blockers=()),remaining=0,front="clear")
    must("strict wait with unknown and original resume only on supplied positive current clearance",
         unknown.reason=="wait_for_current_front_evidence" and not unknown.walking_released_in_model and
         reopen.reason=="original_route_resumes" and reopen.proposal==r and reopen.walking_released_in_model
         and not reopen.effects)
    budget={}
    for name,left,want in (("below_zero",-1,SHORT),("zero",0,SHORT),("exactly_22",22,SHORT),("exactly_23",23,ACCEPT),
                           ("fraction_above_22",22.25,ACCEPT),("not_a_number",math.nan,ACCEPT),("unbounded",math.inf,ACCEPT),
                           ("truth_value",True,SHORT)):
        fac=m.commit(job,original,original,scene,remaining=left)
        must("integer budget versus loose portable entry "+name,fac.reason==want)
        budget[name]=(fac.reason,fac.queries)
    for name,left in (("text","23"),("none",None)):
        try:
            m.commit(job,original,original,scene,remaining=left)
        except TypeError:
            result="TypeError"
        else:
            result="unexpected_return"
        must("unsupported malformed mock budget "+name,result=="TypeError")
        budget[name]=result
    counts={}
    for support,body in ((17,[1]*3),(24,[2]*8),(24,[3]*8),(24,[8]*8)):
        required=support+len(body)+sum(body)
        counts[str((support,body))]={"conditional_reservations":required,"fits_stock_cap":required<=48}
    must("same-frame hard cap can intentionally leave a synthetically complex prefix unpublishable",
         [x["conditional_reservations"] for x in counts.values()]==[23,48,56,96] and
         [x["fits_stock_cap"] for x in counts.values()]==[True,True,False,False])

    # Exact scalar comparisons isolated around zero to avoid large coordinate
    # subtraction in the model; this is not a native representation assertion.
    orig_goal=(0.,0.,0.);goal_job=job._replace(start=original._replace(goal=orig_goal))
    goal_compare=[]
    for dx in (0.,math.nextafter(.01,0.),.01,math.nextafter(.01,math.inf),.02):
        act=goal_job.start._replace(goal=(dx,0.,0.))
        proxy_source_keep=math.dist(act.goal,orig_goal)**2<.0001
        model_exact_keep=m.same_job(goal_job,act)
        must("detached GDScript stock goal proximity versus stricter exact model "+str(dx),
             proxy_source_keep==(dx<.01) and model_exact_keep==(dx==0))
        goal_compare.append((dx,proxy_source_keep,model_exact_keep))
    old_join=(end[0],end[1]+.02,end[2])
    raised=r[:5]+(old_join,)+r[6:]
    changed=original._replace(route=raised)
    strict=m.commit(job._replace(start=changed),changed,changed,scene)
    source_projection=m.LOCAL+raised[6:]  # join XZ from current unchanged old route; ground callback fixture Y is END.y.
    must("exact source rejoin replaces only sampled Y, while dry model rejects strict XYZ mismatch",
         strict.reason=="failed_current_bounded_prefix" and strict.queries==0 and
         old_join[0::2]==source_projection[2][0::2] and old_join[1]!=source_projection[2][1] and source_projection[3:]==raised[6:])
    return dict(archival_or_source_actor_native=False,nominal=positive.queries,route_pop_drift_m=math.dist(stepped,stop),
                route_pop_initial_queries=popped_out.queries,route_pop_terminal_queries=terminal.queries,terminal_checks=matched,
                prior_open_edge_changes=changes,tail_block_outside_local_prefix=True,front_resume_uses_original=True,
                cold_budget_cases=budget,conditional_reservation_examples=counts,goal_horizontal_strict_comparison=goal_compare,
                projected_ground_rejoin=[old_join,end],exact_unchanged_suffix=r[6:],
                outside_contract="Float/NaN/etc budgets are unsupported Python projections only; native count arguments are fixed positive typed integers. Neither route-tail support nor occupancy is certified.")

def main():
    cli=argparse.ArgumentParser()
    cli.add_argument("--author",type=Path,required=True);cli.add_argument("--stock-git",type=Path,required=True)
    o=cli.parse_args()
    must("exact eight frozen author files before peer",freeze(o.author)==8)
    c=git(o.stock_git,"cat-file","commit",BASE);t=git(o.stock_git,"cat-file","tree",TREE)
    must("exact public commit/tree readback",oid("commit",c)==BASE and oid("tree",t)==TREE and c.startswith(("tree "+TREE+"\n").encode()))
    # Read only the literal source pin table from the author's checker; don't run it in this independent worker.
    import ast
    code=ast.parse((o.author/"verify_detour_source.py").read_text())
    node=next(n for n in code.body if isinstance(n,ast.Assign) and any(isinstance(z,ast.Name) and z.id=="STOCK" for z in n.targets))
    pins=ast.literal_eval(node.value)
    s={}
    for key,(g,hash_) in pins.items():
        b=git(o.stock_git,"cat-file","blob",BASE+":"+key)
        must("exact independently rehashed stock blob "+key,(oid("blob",b),h(b))==(g,hash_))
        s[key]=b.decode()
    history=audit(o.author,s)
    use=probes(o.author)
    must("author exact manifest and receipt untouched after peer",freeze(o.author)==8)
    print(json.dumps(dict(schema="orom.lr113.a.parked-detour-current-prefix-independent/1",
        finding="BOUNDED_SOURCE_PREFIX_CUSTODY_CONFIRMED__MODEL_PARITY_LIMITS_AND_NATIVE_GRAFT_HOLD",
        author=AUTHOR,author_receipt=REPLAY,stock=BASE,stock_tree=TREE,named_checks=len(CHECKS),checks=CHECKS,
        historical=history,witness=use,actual_world_actor_vehicle_or_profiles=False,native_started=False,
        author_stock_modified=False,native_release_admitted=False),indent=2,sort_keys=True,allow_nan=False))
if __name__=="__main__":main()

