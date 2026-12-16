#!/usr/bin/env python3
"""Portable projection of the detached #90 detour publication block.

The footprints are invented planar fixtures over a named stock road. Sweeps,
support, progress and budget here are deterministic model inputs, never live
collision results. No function sets a position, moves a car or owns a route.
"""
from typing import NamedTuple, TypeAlias

Point: TypeAlias=tuple[float,float,float]
Route: TypeAlias=tuple[Point,...]
MAX_SUPPORT=24
MAX_SEGMENTS=8
MAX_BUDGET=48
DRIFT_M=.055
CAPSULE_RADIUS_M=.30
SUPPORT_DELTA=.055

ORIGIN=(-255.25,34.,800.)
END=(-247.75,34.,800.)
GOAL=(-230.,34.02,781.5)
ORIGINAL=((-254.90,34.,800.),(-253.75,34.,800.),(-252.25,34.,800.),(-250.75,34.,800.),
          (-249.25,34.,800.),END,(-246.25,34.,800.),(-244.75,34.,800.),GOAL)
RAW=tuple([(ORIGIN[0],34.,800.+k*.75) for k in range(4)]
          +[(ORIGIN[0]+k*.75,34.,802.25) for k in range(1,11)]
          +[(END[0],34.,802.25-k*.75) for k in range(1,4)])
LOCAL=(RAW[3],RAW[13],END)


class Scope(NamedTuple):
    actor:str
    owner:str
    tree:int
    world:int
    body:int
    goal:Point
    state:str
    route:Route
    foot:Point
    physics_frame:int
    active:bool=True
    trip:bool=False
    swim:bool=False
    floor:bool=True
    final_seat_within_guard:bool=False


class Blocker(NamedTuple):
    fixture_id:str
    x_min:float
    z_min:float
    x_max:float
    z_max:float
    height:float


class Site(NamedTuple):
    authorization:str
    blockers:tuple[Blocker,...]
    missing_floor:tuple[Point,...]
    water_depths:tuple[tuple[Point,float],...]
    current_heights:tuple[tuple[Point,float],...]
    bounds_xz:tuple[float,float,float,float]


class Job(NamedTuple):
    start:Scope
    raw:Route
    local:Route
    pos_in_original:int


class Outcome(NamedTuple):
    reason:str
    proposal:Route
    queries:int
    walking_released_in_model:bool
    effects:tuple[()]


def same_job(job, s):
    old=job.start
    return (s.active and s.actor==old.actor and s.owner==old.owner and s.tree==old.tree and
            s.world==old.world and s.body==old.body and s.goal==old.goal and s.state==old.state and s.route==old.route)


def _dist2(a,b):
    return sum((x-y)**2 for x,y in zip(a,b))


def _blocked(a,b,box,g):
    # Closed expanded AABB slab test. Includes contacts at the boundary;
    # conservative approximation to the standing capsule, not a Godot cast.
    lower=(box.x_min-g,box.z_min-g)
    upper=(box.x_max+g,box.z_max+g)
    lo,hi=0.,1.
    for p,q,k,u in zip((a[0],a[2]),(b[0],b[2]),lower,upper):
        d=q-p
        if d==0:
            if p<k or p>u:return False
            continue
        t1,t2=sorted(((k-p)/d,(u-p)/d))
        lo=max(t1,lo);hi=min(t2,hi)
        if lo>hi:return False
    return True


def intersects(a,b,site,full=True):
    return any(_blocked(a,b,k,CAPSULE_RADIUS_M) for k in site.blockers
               if full or k.height>.11)


def supported(p,site):
    a,_,b=p
    x,z,X,Z=site.bounds_xz
    if not x<=a<=X or not z<=b<=Z or p in site.missing_floor:
        return False
    if any(mark==p and wet>.72 for mark,wet in site.water_depths):
        return False
    return not any(mark==p and abs(height-p[1])>SUPPORT_DELTA for mark,height in site.current_heights)


def commit(job,s,terminal,site,remaining=MAX_BUDGET,front="blocked"):
    """Current geometry projection; commits only a proposal, never movement."""
    used=0
    def out(reason,proposal=(),walk=False):
        return Outcome(reason,proposal,used,walk,())
    if front not in ("blocked","clear","unknown"):
        raise ValueError("fixture front observation")
    if not s.active or s.trip or s.swim or not s.floor or s.final_seat_within_guard or not s.route:
        return out("stock_steering_bypass")
    if front=="clear":
        # Existing stock resumes/cancels an incomplete search when current front
        # evidence clears; this new candidate does not replace that branch.
        return out("original_route_resumes",s.route,True)
    if front=="unknown":
        return out("wait_for_current_front_evidence")
    if not same_job(job,s) or _dist2(s.foot,job.start.foot)>DRIFT_M**2:
        return out("stale_job_original_goal_and_route_held")
    if site.authorization!="read_only_synthetic_support_and_sweeps":
        return out("hold_no_fixture_current_geometry")
    sized=1<=len(job.local)<=MAX_SEGMENTS and len(job.raw)<=MAX_SUPPORT
    consistent=(1<=job.pos_in_original+1<=len(s.route) and bool(job.raw) and
                bool(job.local) and job.local[-1]==job.raw[-1]==s.route[job.pos_in_original])
    final=job.local+s.route[job.pos_in_original+1:]
    if not sized or not consistent or len(final)>256:
        return out("failed_current_bounded_prefix")
    def reserve():
        nonlocal used
        if used>=remaining or used>=MAX_BUDGET:
            return False
        used+=1
        return True
    for at in (s.foot,)+job.raw[1:]:
        if not reserve():
            return out("wait_budget_recheck_next_tick")
        if not supported(at,site):
            return out("failed_current_support")
    for a,b in zip((s.foot,)+job.local,job.local):
        if not reserve():
            return out("wait_budget_recheck_next_tick")
        if intersects(a,b,site,False):
            return out("failed_current_overhead_sweep")
        # Stock counts the raised cast for a repeated rejoin point, but the
        # full body-slide loop stops immediately for negligible displacement.
        if _dist2(a,b)<.000009:
            continue
        if not reserve():
            return out("wait_budget_recheck_next_tick")
        if intersects(a,b,site,True):
            return out("failed_current_full_body")
    if (not same_job(job,terminal) or terminal.physics_frame!=s.physics_frame or terminal.foot!=s.foot):
        return out("stale_job_original_goal_and_route_held")
    return out("detour_candidate_with_current_fixture_checks",final)
