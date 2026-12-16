#!/usr/bin/env python3
"""Exact offline source, stock trace, and deterministic NPC detour custody replay."""
from collections import Counter
from hashlib import sha1,sha256
from itertools import product
import json
from math import dist
from pathlib import Path
import os
import re
import subprocess
import sys

HERE=Path(__file__).resolve().parent
S=HERE.parent
sys.path.insert(0,str(HERE))
from derive_candidate import candidate,patch
import dry_commit_model as M

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
GIT=S/"orom-lr102-inventory-peer/work/orom.bare"
FROZEN=S/"orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project"
PARSE=Path("/tmp/orom-menu99-parser")
STOCK={
 "game/npc_obstacle_steering.gd":("14dbf786fa51cbea3ec6d1847234d369835bd98e","c9001e5a556664b44f81bf35e33c29850afcd350aa771f0bd479fa82b4575d63"),
 "game/npc.gd":("53698e8d3f7d32e7327e7a5d6c4c493073e70c31","2c8c98cd7a658ebb1f5d93ef0feca0614b622bafd3d072c8ab24940906dad726"),
 "game/village_residents.gd":("ea66f577fcf5b2c1a9b21f68c43986a7bd81bbe6","101834a48c531c18b87f187f695059cbb1d9a1e758e7a0acb7298fed1f84a9f8"),
 "game/rural_life.gd":("cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5","db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea"),
 "game/rural_residents.gd":("f0db6ae43a335579b6c07f6d4d44a64e78c687b1","4760bed04cb7bfe7011d234ec24eb2ba0040ee641784252d6f36463713532ccb"),
 "game/rural_resident.gd":("64261fbea89a434f4c512c09dd50fc46f8140aae","cc4d46a3d7479506f5a2b0bd3d607b522429af4ba89b8b05d92a99b123e3db13"),
 "game/village_resident.gd":("df9c3d2bebd9e60fc8cb4273642ce2071212b388","7f590b8543f5aba6aa58806689126044f4314bc4193b9790aab827937e65d55b"),
 "game/product_world.gd":("49a3e0b3a8fb4f23fc14817459cea8d159ff931c","bffc10df8d7a75fbb9783ae477474ee06bea4a3a835357f30ccdb841edfe5511"),
 "game/vehicle.gd":("96a752486d3a60a50f44a5af59143af98a7de474","339fad507e693c240a6dfc076146dfd279883ed848db6626f15f255a9cf552a5"),
 "game/rural_layout.gd":("9365c7a890a4db64a0b497e1300f4cdf64c15c48","f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9"),
 "game/rural_anchors.gd":("a5edddadcb965966cfd486ade0e2e18bea0a62e7","d023c20e887d8d03b3bd4af8313215f4a0ef7c2c0b299d6152921b8ba0541e08"),
 "docs/NPC_OBSTACLES_LR006.md":("e6360b95b87b4375a50cf814ad71d96fec1b1dab","9c59bc9b4434356fb0ff04c53a7867280142faafc0e928dc758b4e79e9db4538"),
 "docs/evidence/lr006/receipt.json":("9f5e5e09273ac5160abf3a50505545d086585ccf","505b9dfa2c4fcb7f07635c99dd3edc6d81c4454b9456c1bdc2219e4477210557"),
 "docs/evidence/lr006/parked-car-before.json":("7a2bcd255a3003446f94686d3e8bfd49f2236ec3","126c8ea86427817404f973d2594a32938a0c067b77acd15fadde6bcf3f4e7087"),
 "docs/evidence/lr006/household-yield-before.json":("926e13d1bc16610ffc54065cd23066ccc91a5f1f","973a1688f16912183b046c8a43bc060ea37fac4a36defb14fa35c460e54e4892"),
 "docs/evidence/lr006/before-sources.json":("247360791647dd7f8bed12643078ffa236a07148","5e88092d139bbaf49bb89fb62c86793335c0ed99abc0d04fd151944e8550b5ae"),
 "qa/npc_obstacles_test.gd":("d2f930064ec8a9e98f98f672c8f6ce302706ed82","c37d0d259c6a6ff0d9609917170c1add5ec58a400e39008d0dd2911cc0c0ea75"),
}
CAND_SHA="69f2f051394b375deef6b963b8a8ed84865eddedb7de28edca2b850571cf845f"
DIFF_SHA="097717bac2db87e50aaaa8c18fcfaa04812096a398450f2c81aebeea07f57598"
FAR_SCHED_SHA="623c2cad96eddae9c0df6bd229a7b41ad884ab4158395474eba81d007ac62323"
SOURCE=[]
DIRECT=[]
TALLY=Counter()

SCOPE=M.Scope("bog_said","RuralLife_near_fixture",15,27,29,M.GOAL,"walk",M.ORIGINAL,M.ORIGIN,1007)
JOB=M.Job(SCOPE,M.RAW,M.LOCAL,5)
CAR=M.Blocker("parked_model_vehicle",-252.4,799.,-248.2,801.,1.65)
HUMAN=M.Blocker("crossing_model_pedestrian",-251.,802.07,-250.63,802.43,1.66)
LOW=M.Blocker("low_contact_model_box",-251.,802.05,-250.70,802.45,.11)
LATE_CAR=M.Blocker("car_reparked_on_early_bypass",-256.,801.0,-254.7,803.10,1.65)
SITE=M.Site("read_only_synthetic_support_and_sweeps",(CAR,),(),(),(),(-265.,788.,-240.,813.))
REASON="detour_candidate_with_current_fixture_checks"
STALE="stale_job_original_goal_and_route_held"


def need(ok,label):
    if not ok:raise ValueError(label)


def mark(ctx,label,ok):
    need(ok and label not in ctx,label)
    ctx.append(label)


def exact(p,h=None,blob=None):
    need(p.is_file() and p.resolve()==p,"required exact file "+str(p))
    b=p.read_bytes()
    need(h is None or sha256(b).hexdigest()==h,"changed byte lock "+str(p))
    if blob:
        need(sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()==blob,"Git blob lock "+str(p))
    return b


def git(*args,expected=0):
    env={"PATH":"/usr/bin:/bin","LANG":"C","GIT_CONFIG_GLOBAL":"/dev/null","GIT_CONFIG_NOSYSTEM":"1",
         "GIT_CONFIG_COUNT":"1","GIT_CONFIG_KEY_0":"protocol.allow","GIT_CONFIG_VALUE_0":"never",
         "GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    p=subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir",str(GIT),*args],env=env,
                     capture_output=True,timeout=12)
    need(p.returncode==expected,"exact local Git object read "+str(args))
    return p.stdout


def section(s,start,end):
    return s.split(start,1)[1].split(end,1)[0]


def audit():
    def check(n,ok): mark(SOURCE,n,ok)
    text={}
    check("Exact immutable public #90 tree",git("rev-parse",BASE+"^{tree}").decode().strip()==TREE)
    for name,(oid,digest) in STOCK.items():
        b=exact(FROZEN/name,digest,oid)
        check("Byte-identical Git+local source "+name,b==git("cat-file","blob",BASE+":"+name) and
              git("ls-tree",BASE,"--",name).decode().strip()==f"100644 blob {oid}\t{name}")
        text[name]=b.decode()
    doc=text["docs/NPC_OBSTACLES_LR006.md"];before=json.loads(text["docs/evidence/lr006/parked-car-before.json"])
    archived_summary=json.loads(text["docs/evidence/lr006/receipt.json"])
    check("Original parked trace, rejected equivalences, and separate historical native record distinguished",
          len(before["samples"])==50 and len(before["initial_route"])==11 and before["samples"][-1]["state"]=="swim" and
          before["initial_goal"]=="(12.0, 1.514508, 17.0)" and before["final_goal"]=="(13.0, -0.75, -9.1)" and
          archived_summary["files"]["parked-car-before.json"]["sha256"]==STOCK["docs/evidence/lr006/parked-car-before.json"][1] and
          "not an Android or clean-commit acceptance claim" in archived_summary["scope"] and
          "passed **31 assertions**" in doc and "A newly moving obstacle can invalidate" in doc and
          "No physical Galaxy A35" in doc)
    h=json.loads(text["docs/evidence/lr006/household-yield-before.json"])
    check("Archived real rise in context, not this spec claiming another current household failure",
          h["selected"]=="yield" and h["night"] and h["before"]!=h["after"] and
          "Both the route and furniture reservation now survive" in doc)
    src=text["game/npc_obstacle_steering.gd"];actual=exact(HERE/"candidate/npc_obstacle_steering.gd",CAND_SHA)
    check("One exact detached candidate derived from stock in memory and patch is exact",
          candidate(src.encode())==actual and patch(src.encode(),actual)==exact(HERE/"detour-publication.diff",DIFF_SHA))
    out=actual.decode()
    check("Ordinary walking details, water/trip/seat bypass and clear-front resume unchanged in exact source",
          section(src,"func steer(","func _refresh_budget()")==section(out,"func steer(","func _refresh_budget()") and
          section(src,"func waypoint_tolerance(","func steer(")==section(out,"func waypoint_tolerance(","func steer(") and
          "Engine.get_physics_frames()-_last_tick>2" in src and
          "if not _phase.is_empty():cancellations+=1;_cancel()" in src)
    check("Stock collision shape, full body test, query-only doors, grid and hard bounds kept intact",
          section(src,"func _prepare_query(","func _begin(")==section(out,"func _prepare_query(","func _begin(") and
          "PhysicsServer3D.body_test_motion(actor.get_rid()" in src and
          "exclude_bodies=_excluded" in src and "collision_mask=actor.collision_mask" in src and
          "const MAX_ACTIVE:=3" in out and "const MAX_QUERIES_PER_FRAME:=48" in out and
          "const CELLS_PER_TICK:=8" in out and "const SOFT_WORK_USEC:=1800" in out and
          "const MAX_FLOOR_SLIDES:=8" in out and "const MAX_SAVED_ROUTE:=256" in out)
    check("Old publication does not recast validated prefix after edge scan and lacks route identity check",
          "actor.route=result;_local_waypoints=local_count" in src and "actor.route==_original" not in src and
          "if actor.global_position.distance_to(_origin)>.55:" in src and
          'var clearance:=_cast_clear(actor,_path[_edge],_path[_edge+1])' in src)
    check("Detached publication reacquires all bounded local support and swept segments in same callback",
          "for index in _path.size():" in out and "support:=_commit_support(actor,at)" in out and
          "for index in _candidate_local:" in out and "_cast_clear(actor,start,finish)" in out and
          "Engine.get_physics_frames()!=frame or actor.global_position!=origin" in out and
          "if support<0:return" in out and "if swept<0:return" in out and
          "_candidate.duplicate()" in out and "actor.route==_original" in out and
          "actor.get_world_3d()==_job_world" in out and "actor.get_rid()==_job_rid" in out and
          "actor.ecosystem==_job_owner" in out)
    check("Earlier waypoint order and exact original future tail preserved without replacing the goal or body",
          section(src,"\t\tvar result:Array[Vector3]=[]","\t\t# Match the existing durable")==
          section(out,"\t\tvar result:Array[Vector3]=[]","\t\t# Match the existing durable") and
          "func _failed()->void:\n\tfailed_searches+=1\n\t_cancel();_retry=minf(3.8,1.15+float(failed_searches)*.45)" in out and
          not re.search(r'actor\.(?:global_position|position|destination|collision_layer|collision_mask|reservation_id|state)\s*=[^=]',out) and
          'for door in actor.ecosystem.lodges.doors:' in out)
    check("Unchanged old winner paths for near startup vs logical far, and no vehicle dynamics write",
          "move_and_slide()" in text["game/npc.gd"] and "route.pop_front()" in text["game/npc.gd"] and
          "if obstacle_steering.retains_goal(self) and not urgent:return" in text["game/npc.gd"] and
          "_refresh_vehicle_obstacles()" in text["game/village_residents.gd"] and
          'get_nodes_in_group("orom_vehicle")' in text["game/village_residents.gd"] and
          'if not manager.rural_world.is_ground_ready(person.position) or not _spawn_clear(person):continue' in text["game/rural_residents.gd"] and
          "if not near:_advance_far(value,delta)" in text["game/rural_life.gd"] and
          "value.route=Anchors.route(anchors[value.site],value.position,str(goal.id))" in text["game/rural_life.gd"] and
          "collision_layer = 16" in text["game/vehicle.gd"])
    check("Continued route keeps idle-only yield suppression and ordinary urgent weather/rest gates",
          'value.route.is_empty() and bool(value.get("sees_player",false))' in text["game/rural_life.gd"] and
          'if _night(value):return "night_rest"' in text["game/rural_life.gd"] and
          'if _shelter():return "shelter"' in text["game/rural_life.gd"] and
          "if not resident.route.is_empty() and clock_seconds-resident.plan_started < 110.0: return" in text["game/village_residents.gd"] and
          'activity in ["flee","yield","shelter","night_rest"]' in text["game/village_residents.gd"])
    check("Road crossing dry model is near the named valley strip; stock fixture is an actual player crossing, not our capture",
          "Vector3(-250,34,752)" in text["game/rural_layout.gd"] and "Vector3(-250,34,848)" in text["game/rural_layout.gd"] and
          M.ORIGIN[0]<-250<M.END[0] and M.ORIGIN[2]==M.END[2]==800. and
          '"player_crossing"' in text["qa/npc_obstacles_test.gd"] and
          "the NPC passes a newly arrived player and continues the same task" in text["qa/npc_obstacles_test.gd"] and
          "real NPC detours around the parked car and reaches its original destination" in text["qa/npc_obstacles_test.gd"])
    check("Separate far cadence freeze and no J3/J4 changed",
          bool(exact(S/"orom-lr113-mobile-npc-scheduling-budget-v1.1/freeze-manifest.json",FAR_SCHED_SHA)))
    parse_env={**os.environ,"PYTHONPATH":str(PARSE),"PYTHONDONTWRITEBYTECODE":"1"}
    opts="-IOB" if sys.flags.optimize else "-IB"
    # Use the pinned parser module import in an isolated Python runner so -I
    # does not strip the explicit source path from system environment.
    code="import sys;sys.path.insert(0,sys.argv[1]);from gdtoolkit.parser import parser;from pathlib import Path;[parser.parse(Path(p).read_text()) for p in sys.argv[2:]]"
    pr=subprocess.run([sys.executable,opts,"-c",code,str(PARSE),str(HERE/"candidate/npc_obstacle_steering.gd"),
                       str(FROZEN/"game/npc_obstacle_steering.gd")],env=parse_env,capture_output=True,timeout=25)
    check("Stock and candidate standalone gdtoolkit parse only; not Godot type checking",pr.returncode==0 and not pr.stderr)
    return {"public_stock":BASE,"public_stock_tree":TREE,"historic_pre_LR006_beach_actor":"Kamol",
            "pre_LR006_evidence_immutable_sha256":STOCK["docs/evidence/lr006/parked-car-before.json"][1],
            "pre_LR006_original_goal":before["initial_goal"],"pre_LR006_abandoned_then_swim":before["final_goal"],
            "documented_old_native_linux_assertions_not_currently_executed":31,
            "baseline_support_grid_samples":625,"stock_frame_queries_cap":48,"stock_active_jobs_cap":3,
            "stock_soft_budget_usec_not_a_hardware_bound":1800,"candidate_same_tick_support_points_cap":M.MAX_SUPPORT,
            "candidate_same_tick_segments_cap":M.MAX_SEGMENTS,
            "source_only":True,"candidate_shared_far_scheduler_unchanged":True,"vehicle_layer":16}


def observed(label,x,expect,route=(),walk=False,record=True):
    ok=(x.reason==expect and x.proposal==route and x.walking_released_in_model==walk and
        x.effects==() and 0<=x.queries<=48 and (expect==REASON or expect=="original_route_resumes" or not x.proposal))
    if record:mark(DIRECT,label,ok)
    else:need(ok,label+" "+str(x))
    TALLY[x.reason]+=1
    return x


def old_projection(job,current):
    # Exact predicates relevant to these two narrow defects from public source:
    # a completed list of incremental earlier edge results was not reread, and
    # only origin distance (not route custody) was checked by _advance.
    if dist(job.start.foot,current.foot)>.55:
        return ()
    return job.local+job.start.route[job.pos_in_original+1:]


def controls():
    ready=M.LOCAL+M.ORIGINAL[6:]
    mark(DIRECT,"Fixture parked vehicle blocks the original line, but the configured dry lane detour clears both tiers",
         M.intersects(M.ORIGIN,M.END,SITE) and
         all(not M.intersects(a,b,SITE) for a,b in zip((M.ORIGIN,)+M.LOCAL,M.LOCAL)) and
         all(M.supported(a,SITE) for a in M.RAW) and
         M.LOCAL[-1]==M.ORIGINAL[5] and "authority" not in SITE.authorization)
    first=observed("Valid parked-car detour joined to identical original tail; source model only",
                   M.commit(JOB,SCOPE,SCOPE,SITE),REASON,ready)
    mark(DIRECT,"Real source geometry not inferred from fixed synthetic shape/query counts",
         first.queries==len(M.RAW)+2*len(M.LOCAL) and ready[-1]==M.GOAL and len(ready)<=256)
    for tag,blocker,want in (("late parked car",LATE_CAR,"failed_current_overhead_sweep"),
                            ("current pedestrian crossing early edge",HUMAN,"failed_current_overhead_sweep"),
                            ("ankle-height late blocker only caught by body",LOW,"failed_current_full_body")):
        x=SITE._replace(blockers=SITE.blockers+(blocker,))
        mark(DIRECT,"Old split validation could publish inaccessible unchanged snapshot "+tag,
             old_projection(JOB,SCOPE)==ready and
             any(M.intersects(a,b,x) for a,b in zip((M.ORIGIN,)+M.LOCAL,M.LOCAL)))
        observed("New whole short prefix veto for "+tag,M.commit(JOB,SCOPE,SCOPE,x),want)
    stale_route=SCOPE._replace(route=M.ORIGINAL[1:],foot=(-255.15,34.,800.))
    mark(DIRECT,"Old source same goal and under .55m origin drift still re-spliced consumed old route",
         stale_route.route!=JOB.start.route and dist(stale_route.foot,JOB.start.foot)<.55 and
         dist(M.ORIGIN,M.ORIGINAL[0])>.28 and dist(stale_route.foot,M.ORIGINAL[0])<.28 and
         old_projection(JOB,stale_route)==ready)
    observed("Current source candidate rejects popped same-goal waypoint",M.commit(JOB,stale_route,stale_route,SITE),STALE)
    for f,v in (("owner","another_manager"),("tree",16),("world",28),("actor","bog_aziz"),("body",30),
                ("goal",(-230.,34.,781.)),("state","shelter"),("route",M.ORIGINAL[1:])):
        s=SCOPE._replace(**{f:v})
        observed("Scope change before any current sweep "+f,M.commit(JOB,s,s,SITE),STALE)
        observed("Scope change at terminal before assigning body route "+f,M.commit(JOB,SCOPE,s,SITE),STALE)
    for f,v in (("physics_frame",1008),("foot",(-255.25,34.,800.01))):
        observed("Changed terminal sample "+f,M.commit(JOB,SCOPE,SCOPE._replace(**{f:v}),SITE),STALE)
    for s in (SCOPE._replace(trip=True),SCOPE._replace(swim=True),SCOPE._replace(floor=False),
              SCOPE._replace(final_seat_within_guard=True),SCOPE._replace(active=False),SCOPE._replace(route=())):
        observed("Stock steering suppression retained without alternate plan #"+str(len(DIRECT)),
                 M.commit(JOB,s,s,SITE),"stock_steering_bypass")
    observed("Ordinary initial no-obstacle path left unchanged",
             M.commit(JOB,SCOPE,SCOPE,SITE._replace(blockers=()),front="clear"),
             "original_route_resumes",M.ORIGINAL,True)
    observed("Incomplete search removed car and cleared original path before candidate",
             M.commit(JOB,SCOPE,SCOPE,SITE._replace(blockers=()),front="clear"),
             "original_route_resumes",M.ORIGINAL,True)
    observed("No current forward probe due to shared budget preserves braking",
             M.commit(JOB,SCOPE,SCOPE,SITE,front="unknown"),"wait_for_current_front_evidence")
    observed("No authority on arbitrary hypothetical world",M.commit(JOB,SCOPE,SCOPE,SITE._replace(authorization="native")),
             "hold_no_fixture_current_geometry")
    for index,p in enumerate(M.RAW):
        for mode,n in (("missing",SITE._replace(missing_floor=(p,))),
                       ("deep_pool",SITE._replace(water_depths=((p,.721),))),
                       ("changed_floor_height",SITE._replace(current_heights=((p,p[1]+.056),)))):
            observed("Current original geometric support point "+str(index)+" "+mode,
                     M.commit(JOB,SCOPE,SCOPE,n),"failed_current_support")
    for mode, changed in (("at_exact_wet_limit",SITE._replace(water_depths=((M.RAW[3],.72),))),
                          ("floor_recent_within_same_support_guard",SITE._replace(current_heights=((M.RAW[3],34.05),)))):
        observed("Support tolerance in synthetic "+mode,M.commit(JOB,SCOPE,SCOPE,changed),REASON,ready)
    for slot in range(0,first.queries):
        observed("Budget shortage cannot publish or reuse partial proof "+str(slot),
                 M.commit(JOB,SCOPE,SCOPE,SITE,remaining=slot),"wait_budget_recheck_next_tick")
    observed("Retry with enough budget revalidates from scratch",M.commit(JOB,SCOPE,SCOPE,SITE,remaining=first.queries),REASON,ready)
    observed("Reopened lane uses original instead if periodic probe clears",
             M.commit(JOB,SCOPE,SCOPE,SITE._replace(blockers=()),remaining=0,front="clear"),
             "original_route_resumes",M.ORIGINAL,True)
    duplicate=JOB._replace(raw=JOB.raw+(M.END,),local=JOB.local+(M.END,))
    dup_out=observed("Existing exact rejoin plus equal rounded cell stays legal without cursor shortening",
                     M.commit(duplicate,SCOPE,SCOPE,SITE),REASON,duplicate.local+M.ORIGINAL[6:])
    mark(DIRECT,"Exact duplicate rejoin tests the zero-motion swept branch without faking a body-slide",
         dup_out.queries==first.queries+2 and dup_out.proposal[2]==dup_out.proposal[3]==M.END)
    for j in (JOB._replace(raw=M.RAW*2),JOB._replace(local=M.LOCAL*3)):
        observed("Oversized current candidate holds existing route #"+str(len(DIRECT)),
                 M.commit(j,SCOPE,SCOPE,SITE),"failed_current_bounded_prefix")
    return {"positive_fixture_route":ready,"raw_support_receipts":len(M.RAW),"current_local_sweep_segments":len(M.LOCAL),
            "rear_tail_untouched_count":len(ready)-len(M.LOCAL),"nominal_query_count_flat_one_slide_model":first.queries,
            "largest_synthetic_raw_step_m":max(dist(a,b) for a,b in zip(M.RAW,M.RAW[1:])),
            "physics_authority":False,"actual_position_write":False}


def matrix():
    dynamic=(None,LATE_CAR,HUMAN,LOW)
    count=0
    for f,bi,sh,actor,stamp,budget in product(("clear","blocked","unknown"),range(len(dynamic)),
            ("supported","missing","submerged"),("ordinary","trip","swim","seat"),("same","late"),
            (0,12,22,23,24,48)):
        world=SITE
        if dynamic[bi] is not None:world=world._replace(blockers=SITE.blockers+(dynamic[bi],))
        if sh=="missing":world=world._replace(missing_floor=(M.RAW[2],))
        if sh=="submerged":world=world._replace(water_depths=((M.RAW[2],.9),))
        s=SCOPE
        if actor=="trip":s=s._replace(trip=True)
        if actor=="swim":s=s._replace(swim=True)
        if actor=="seat":s=s._replace(final_seat_within_guard=True)
        t=s if stamp=="same" else s._replace(physics_frame=s.physics_frame+1)
        goal=();walk=False
        if actor!="ordinary":why="stock_steering_bypass"
        elif f=="clear":why="original_route_resumes";goal=M.ORIGINAL;walk=True
        elif f=="unknown":why="wait_for_current_front_evidence"
        elif sh!="supported":why="wait_budget_recheck_next_tick" if budget==0 else "failed_current_support"
        elif bi:
            minimum=18 if bi==1 else 20 if bi==2 else 21
            why="wait_budget_recheck_next_tick" if budget<minimum else (
                "failed_current_full_body" if bi==3 else "failed_current_overhead_sweep")
        elif budget<23:why="wait_budget_recheck_next_tick"
        elif stamp!="same":why=STALE
        else:why=REASON;goal=M.LOCAL+M.ORIGINAL[6:]
        observed("independent bookkeeping plus broad obstruction matrix "+str((f,bi,sh,actor,stamp,budget)),
             M.commit(JOB,s,t,world,budget,front=f),why,goal,walk,record=False)
        count+=1
    mark(DIRECT,"Bounded matrix covers no obstacle, parked car, crossing, deep water, budget and suppression",
         count==3*4*3*4*2*6 and all(TALLY[k] for k in (REASON,STALE,"stock_steering_bypass","failed_current_full_body",
                 "failed_current_overhead_sweep","failed_current_support","wait_budget_recheck_next_tick","original_route_resumes")))
    return count


def main():
    stock=audit()
    sample=controls()
    n=matrix()
    result={"schema":"orom.lr113.npc-parked-detour-publication-offline-replay/1",
        "scope":"LR-006 historical baseline + LR-113 A near walking owned local prefix only",
        "verdict":"DETACHED_CURRENT_PREFIX_GUARD_SOURCE_PROPOSED__INDEPENDENT_AND_NATIVE_HOLD",
        "independent_not_native_source":stock,"exact_source_checks":len(SOURCE),"source_labels":SOURCE,
        "directed_exercises":len(DIRECT),"directed_labels":DIRECT,"portable_case_matrix":n,
        "one_synthetic_parked_car_prefix":sample,"result_counts":dict(TALLY),
        "native_engine_or_vehicle_collision_observed":False,"stock_world_physics_save_or_role_changes":False,
        "old_player_report_regression_currently_reproduced_in_engine":False,
        "stock_variant_far_route_J3_J4_unchanged":True}
    print(json.dumps(result,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
