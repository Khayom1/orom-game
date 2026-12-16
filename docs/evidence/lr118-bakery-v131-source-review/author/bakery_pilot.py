"""LR-118: executable offline source pilot for one existing fictional OROM service.

No engine binding, stock read/write, transport, persistence or time source. Inputs
are hypothetical, explicit snapshots; returned advice is never authority.
The v1.2 shop-arrival check is a detached, source-consistency test only.
"""
from dataclasses import dataclass
from hashlib import sha256
import json
import math
import re
from types import MappingProxyType

OWNER_CUT = "581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
OWNER_BLOB = "07055a69bb9c6cb1a373de87093db454b3e4b159"
J2_ACK = "98699d0f50f181c8180e4357a6b0b254af33b0be"
STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER_SHA256 = "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
ROUTINE_SHA256 = "01a4997ee639b08f62d296ec940905158df2ea5e842acfae886dc50ea46b67c9"
SCHEMA = "orom.lr118.bogiston-bakery-dry-sample/1"
RESULT = "orom.lr118.bogiston-bakery-source-advice/1"
SITE = "bogiston"
VENUE = "bogiston_service"
COUNTER = "bogiston_counter"
TITLE_TG = "Нонвойхона ва дӯкони Боғистон"
VENUE_CENTER = (-221.0,34.0,824.0)
HOURS = (390,990)
DELIVERY_START = (570,960)
CAPACITY = 24
STAFF_RADIUS_M = .65
COUNTER_RADIUS_M = 2.6  # original generic interaction range, not goal arrival
# Two distinct #90 checks. RuralLife._valid_pose accepts a fixed goal pose
# through 0.65 m inclusive; VillageResident._physics_process requires a
# non-seat arrival strictly below 0.48 m and an actually empty route. This
# sample has no live route or floor witness, so it uses the stricter numeric
# bound for candidate staff-as-customer resumption without claiming arrival.
FIXED_GOAL_ARRIVAL_MAX_M = .65
NEAR_NONSEAT_ARRIVAL_LT_M = .48
MAX_QUEUE = 6  # Pilot bound, not chairs or game capacity.
TIMEOUT_S = 90  # Caller-supplied game/logical seconds, not stock or wall time.
PROFILE = "fixture_only"

@dataclass(frozen=True, slots=True)
class Adult:
    name: str
    job: str
    home: str
    family: str
    bed: str
    shelter: str
    goal: str
    position: tuple
    routine_minutes: tuple
    bed_position: tuple

ADULTS = MappingProxyType({
    "bog_rustam":Adult("Рустам","baker","bog_home_01","bog_family_01","bog_home_01_bed_1",
                       "bog_home_01_sofa_a","bogiston_staff",(-216.45,34.02,828.0),(450,975),(-281.05,34.02,773.0)),
    "bog_mavluda":Adult("Мавлуда","shopkeeper","bog_home_01","bog_family_01","bog_home_01_bed_2",
                        "bog_home_01_sofa_b","bogiston_assistant",(-218.2,34.02,826.4),(540,990),(-281.05,34.02,779.0)),
})
CUSTOMER_IDS = frozenset(("bog_rustam","bog_mavluda","bog_said","bog_zebo","bog_aziz","bog_madina"))
ROSTER_ONLY = ("bog_family_01_n01","bog_family_01_n02")
ACTIVITIES = frozenset(("walk","home_rest","night_rest","family_time","tea","phone","conversation","shelter",
                        "flee","yield","meal","work","garden","shop"))
AWAY_ACTIVITY = MappingProxyType({"meal":"meal_break","shelter":"shelter","home_rest":"rest",
                 "night_rest":"night_rest","family_time":"household","flee":"safety","yield":"space_yield",
                 "conversation":"conversation"})
STOCK_SAFETY_ACTIVITY = frozenset(("flee","yield"))
STOCK_SAFETY_SAMPLE = frozenset(AWAY_ACTIVITY[k] for k in STOCK_SAFETY_ACTIVITY)
# Exact subgraph from #90 rural_anchors.gd, not a new route or world placement.
# Only these identified origins can receive an informational on-site reference.
NODES = MappingProxyType({
    "bogiston_entry":(-227.0,34.02,827.6),
    "bogiston_hall":(-224.7,34.02,827.6),
    "bogiston_aisle_front":(-224.7,34.02,825.0),
    "bogiston_aisle_back":(-216.45,34.02,825.0),
    "bogiston_assistant":(-218.2,34.02,826.4),
    COUNTER:(-218.2,34.02,827.8),
})
ENTRY_TO_COUNTER = tuple(NODES)
ADVICE_TG = MappingProxyType({
    "closed_hours":"Соати нонвойхона: 06:30–16:30.",
    "unknown_staff_presence":"Ҳузури корманд ҳанӯз маълум нест.",
    "staff_away":"Корманд ҳоло назди пештахта нест.",
    "weather_hold":"Ба роҳ набароед: шароити обу ҳаво барои роҳнамоӣ номуайян ё номусоид аст.",
    "out_of_stock":"Нони тайёр тамом шудааст. Захираи дар роҳ буда ҳоло дастрас нест.",
    "unknown_site_access":"Дастрасӣ ба пештахта тасдиқ нашудааст.",
    "site_not_ready":"Пештахта ҳоло дастрас нест.",
    "dry_supply_available":"Дар намуна корманд ва нони тайёр ҳастанд. Ин иҷозаи хизмат нест."
})
HELD_TOPICS = frozenset(("clinic","patient","school","child","medical_referral","external_referral","emergency",
                         "lodging","workshop","rural_store_other"))

class Invalid(ValueError):
    """Input outside the bounded inert contract."""
    
def require(ok, message):
    if not ok:
        raise Invalid(message)

def fields(v, keys, name):
    require(type(v) is dict and len(v)==len(keys) and all(type(x) is str for x in v) and set(v)==keys,name)
    return v

def text(v, allowed, what):
    require(type(v) is str and v in allowed,what)
    return v

def whole(v,lo,hi,name):
    require(type(v) is int and lo<=v<=hi,name)
    return v

def real(v,lo,hi,name):
    require(type(v) in (int,float) and lo<=v<=hi and math.isfinite(v),name)
    return float(v)

def boolean(v,name):
    require(type(v) is bool,name)
    return v

def position(v,name):
    require(type(v) is list and len(v)==3,name)
    return tuple(real(x,-3000,3000,name) for x in v)

def clock(v,start,end):
    return start<=v<end

def observation_tag(v):
    return type(v) is str and re.fullmatch(r"[a-z0-9_]{4,32}",v) is not None

@dataclass(frozen=True, slots=True)
class Context:
    """Ephemeral identity for a fixture only, never accepted from external JSON."""
    owner: str
    site: str
    venue: str
    profile: str
    epoch: int
    tick: int
    tag: str

def fixture_context(epoch,tick,tag="case_bogiston"):
    ctx=Context(OWNER_CUT,SITE,VENUE,PROFILE,epoch,tick,tag)
    require(valid_context(ctx),"fixture context")
    return ctx

def seal(ctx):
    if type(ctx) is not Context:
        return ()
    return (ctx.owner,ctx.site,ctx.venue,ctx.profile,ctx.epoch,ctx.tick,ctx.tag)

def valid_context(ctx):
    if type(ctx) is not Context:
        return False
    return (type(ctx.owner) is str and ctx.owner==OWNER_CUT and type(ctx.site) is str and ctx.site==SITE
            and type(ctx.venue) is str and ctx.venue==VENUE and type(ctx.profile) is str and ctx.profile==PROFILE
            and type(ctx.epoch) is int and 1<=ctx.epoch<=2**30 and type(ctx.tick) is int and 0<=ctx.tick<=10**9
            and observation_tag(ctx.tag))

CONTEXT_FIELDS = frozenset(("owner","site","venue","profile","epoch","tick","tag"))
SAMPLE_FIELDS = frozenset(("schema","stock","roster_sha256","routine_sha256","context","minute","weather","site_access",
                           "stock_ready","incoming","staff","queue","supply","route_origin"))
STAFF_FIELDS = frozenset(("id","site","venue","job","home","family","activity","goal","arrived","position"))
QUEUE_FIELDS = frozenset(("actor_id","entered_tick","seq","position","counter_sight","bag_bread","since_last_service_s"))
SUPPLY_FIELDS = frozenset(("actor_id","vehicle_id","phase","units","arrived","goal","position"))
ACCESS_VALUES = frozenset(("unknown","not_ready","fixture_ready"))

def dry_base(reason):
    return {"schema":RESULT,"classification":"EXPLICIT_INERT_SAMPLE_NOT_NATIVE_WITNESS","reason":reason,
            "scope":VENUE,"owner":OWNER_CUT,"native_staff_observed":False,"native_queue_observed":False,
            "native_travel_safety_observed":False,"stock_changes":0,"roles_beds_or_roster_changed":False,
            "may_activate":False,"may_move":False,"may_reserve":False,"may_serve":False,
            "may_dispatch_supply":False,"may_open_stock_service":False,"may_refer_outside_site":False}

def nonlocal_hold(topic):
    result=dry_base("outside_bakery_scope")
    result["held_kind"]=topic if type(topic) is str and topic in HELD_TOPICS else "unknown_service"
    return result

def _weather(data):
    if data is None:
        return "unknown"
    d=fields(data,frozenset(("rain","wind","fog")),"weather fields")
    rain,wind,fog=(real(d[k],0,1,"weather "+k) for k in ("rain","wind","fog"))
    return "shelter_threshold_exceeded" if rain>.08 or wind>.73 or fog>.55 else "within_stock_shelter_thresholds"

def _work_plan(actor,adult,state,activity,at,minute,weather,access):
    result={"state":"presence_or_start_unknown","source_route_id":None,"candidate_destination":None,
            "may_walk":False,"solver_support_observed":False}
    if at is None:
        return result
    # Stock flee/yield precede weather and work. An advisory may not retask
    # this occupied identity, even to a preferred shelter.
    if state in STOCK_SAFETY_SAMPLE:
        result["state"]="preserve_observed_ordinary_priority"
    elif weather!="within_stock_shelter_thresholds":
        result.update(state="hold_exposed_travel_own_shelter_is_reference_only",candidate_destination=adult.shelter)
    elif state in AWAY_ACTIVITY.values() or activity=="shop":
        # An expressly sampled stock shopping plan may result from the hunger
        # branch before scheduled work. This probe has no evidence to retask
        # it from an own bed merely because the work template is in its window.
        result["state"]="preserve_observed_ordinary_priority"
    elif access!="fixture_ready":
        result["state"]="hold_unverified_site_access"
    elif clock(minute,*adult.routine_minutes):
        if state=="at_original_post":
            result.update(state="retain_original_post_in_reference_window",candidate_destination=adult.goal)
        elif state in ("not_at_work","work_not_present") and math.dist(at,adult.bed_position)<.04:
            result.update(state="known_commute_source_reference_only",source_route_id=actor+"_bed_to_work",
                          candidate_destination=adult.goal)
    elif state=="at_original_post":
        result.update(state="outside_routine_window_stock_rules_unchanged",source_route_id=actor+"_work_to_bed",
                      candidate_destination=adult.bed)
    else:
        result["state"]="outside_reference_window_no_new_work"
    return result

def _staff(raw, minute, weather, access):
    d=fields(raw,frozenset(ADULTS),"exact staff ID set")
    rows={}
    observations={}
    for actor,adult in ADULTS.items():
        v=d[actor]
        observations[actor]=None
        state="unknown"
        activity=None
        at=None
        if v is not None:
            v=fields(v,STAFF_FIELDS,"staff shape")
            for k,expected in {"id":actor,"site":SITE,"venue":VENUE,"job":adult.job,"home":adult.home,"family":adult.family}.items():
                require(type(v[k]) is str and v[k]==expected,"staff identity "+k)
            activity=text(v["activity"],ACTIVITIES,"staff activity")
            arrived=boolean(v["arrived"],"staff arrived")
            goal=v["goal"]
            require(type(goal) is str and len(goal)<=64 and not any(ord(ch)<32 for ch in goal),"staff goal")
            at=position(v["position"],"staff position")
            observations[actor]=(activity,goal,arrived,at)
            if activity!="work":
                state=AWAY_ACTIVITY.get(activity,"not_at_work")
            elif arrived and goal==adult.goal and math.dist(at,adult.position)<STAFF_RADIUS_M:
                state="at_original_post"
            else:
                state="work_not_present"
        rows[actor]={"name_tg":adult.name,"job":adult.job,"home":adult.home,"stock_bed":adult.bed,
                     "stock_goal":adult.goal,"post_xyz_m":list(adult.position),"sample_state":state,
                     "routine_window_minutes":list(adult.routine_minutes),
                     "inside_separate_routine_window":clock(minute,*adult.routine_minutes),
                     "fixed_break_minutes":None,"new_staff_or_substitution":False,
                     "schedule_location_plan":_work_plan(actor,adult,state,activity,at,minute,weather,access)}
    current=[actor for actor in ADULTS if rows[actor]["sample_state"]=="at_original_post"]
    present=True if current else None if any(r["sample_state"]=="unknown" for r in rows.values()) else False
    return rows,current,present,observations

def _queue(raw,ctx):
    require(type(raw) is list and len(raw)<=MAX_QUEUE,"bounded queue")
    actors=set()
    seqs=set()
    rows=[]
    for v in raw:
        v=fields(v,QUEUE_FIELDS,"queue fields")
        actor=text(v["actor_id"],CUSTOMER_IDS,"queue actor")
        require(actor not in actors,"one active entry per actor")
        actors.add(actor)
        seq=whole(v["seq"],0,10**9,"queue sequence")
        require(seq not in seqs,"queue sequence unique")
        seqs.add(seq)
        entered=whole(v["entered_tick"],0,ctx.tick,"queue logical start")
        at=None if v["position"] is None else position(v["position"],"queue actor position")
        sight=text(v["counter_sight"],frozenset(("unknown","clear","blocked")),"counter sight")
        bag=None if v["bag_bread"] is None else whole(v["bag_bread"],0,4,"bread bag")
        prior=None if v["since_last_service_s"] is None else real(v["since_last_service_s"],0,10**9,"last service age")
        age=ctx.tick-entered
        rows.append((entered,seq,actor,at,sight,bag,prior,age))
    return sorted(rows)

def _shop_arrival_hold(distance_m):
    """Classify source-only arrival arithmetic, not live footing or physics."""
    if not math.isfinite(distance_m) or distance_m<0:
        return "waiting_actor_shop_arrival_unmeasured"
    if distance_m>FIXED_GOAL_ARRIVAL_MAX_M:
        return "waiting_actor_shop_arrival_outside_fixed_goal"
    if distance_m>=NEAR_NONSEAT_ARRIVAL_LT_M:
        return "waiting_actor_shop_arrival_not_near_standing_goal"
    return None


def _occupied_actor_hold(actor,at,staff_snapshot,supply_snapshot):
    """Compare two claims about one sampled adult; never infer an off-duty role."""
    if actor in ADULTS:
        observed=staff_snapshot[actor]
        if observed is None:
            return "waiting_staff_customer_state_unknown"
        activity,goal,arrived,staff_pose=observed
        if activity in STOCK_SAFETY_ACTIVITY:
            return "waiting_actor_stock_safety_priority"
        if activity!="shop" or goal!=COUNTER or not arrived:
            return "waiting_actor_busy_or_not_arrived_for_shop"
        if at is None or staff_pose!=at:
            return "waiting_same_actor_position_not_bound"
        # Matching positions do not themselves ground a claimed arrival at
        # the exact, non-seat stock counter. Use all three distance axes.
        if hold := _shop_arrival_hold(math.dist(staff_pose,NODES[COUNTER])):
            return hold
    if actor=="bog_aziz":
        if supply_snapshot is None:
            return "waiting_delivery_state_unknown"
        phase,goal,delivery_pose=supply_snapshot
        if phase!="idle" or goal.startswith("trip_"):
            return "waiting_actor_delivery_busy"
        if at is None or delivery_pose is None or delivery_pose!=at:
            return "waiting_same_actor_position_not_bound"
    return None

def _queue_advice(rows,reason,staff_current,staff_snapshot,supply_snapshot):
    items=[]
    head=next((q[2] for q in rows if q[-1]<TIMEOUT_S),None)
    for entered,seq,actor,at,sight,bag,prior,age in rows:
        if age>=TIMEOUT_S:
            state="expired_no_retry_or_write"
        elif actor!=head:
            state="waiting_fifo"
        elif reason!="dry_supply_available":
            state="waiting_"+reason
        elif actor in staff_current:
            state="waiting_actor_is_at_staff_post"
        elif hold := _occupied_actor_hold(actor,at,staff_snapshot,supply_snapshot):
            state=hold
        elif at is None or sight=="unknown" or bag is None or prior is None:
            state="waiting_unknown_counter_or_bag"
        elif math.dist(at,NODES[COUNTER])>COUNTER_RADIUS_M:
            state="waiting_outside_counter_range"
        elif sight=="blocked":
            state="waiting_obstructed_counter"
        elif bag==4:
            state="waiting_bag_full"
        elif prior<20:
            state="waiting_courtesy_period"
        else:
            state="ready_for_dry_handoff_review"
        items.append({"actor_id":actor,"seq":seq,"entered_tick":entered,"age_s":age,
                      "expires_tick":entered+TIMEOUT_S,"state":state,"served":False})
    return {"submitted_request_count":len(rows),"active_head":head,"items":items,"synthetic_new_requests":0,
            "timeout_policy_s":TIMEOUT_S,"capacity_policy":MAX_QUEUE,"clock":"caller logical tick only",
            "source_label":"caller-provided requests only; no spawned demand or physical queue"}

def _supply(raw, minute, stock, incoming, opened, weather, access):
    start_advice=clock(minute,*DELIVERY_START)
    result={"delivery_actor_id":"bog_aziz","vehicle_id":"bogiston_pickup","stock_available":stock,
            "incoming_projection_only":incoming,"capacity":CAPACITY,"delivery_start_hours_only":start_advice,
            "handoff":"unknown","request_created":False,"granted_or_stock_added":0}
    if raw is None:
        return result,None
    data=fields(raw,SUPPLY_FIELDS,"supply fields")
    require(type(data["actor_id"]) is str and data["actor_id"]=="bog_aziz" and
            type(data["vehicle_id"]) is str and data["vehicle_id"]=="bogiston_pickup","known original delivery pair")
    phase=text(data["phase"],frozenset(("idle","approach","driving","unload","handoff")),"supply phase")
    units=whole(data["units"],0,4,"supply units")
    require(units in (0,4) and (phase=="handoff")== (units==4),"original handoff units")
    arrived=boolean(data["arrived"],"supply arrived")
    goal=data["goal"]
    require(type(goal) is str and len(goal)<=64 and not any(ord(ch)<32 for ch in goal),"supply goal")
    at=None if data["position"] is None else position(data["position"],"supply position")
    if phase!="handoff":
        result["handoff"]="not_at_handoff"
    elif opened is not True or weather!="within_stock_shelter_thresholds" or access!="fixture_ready":
        result["handoff"]="waiting_open_access_weather"
    elif at is None or not arrived or goal!="trip_delivery" or math.dist(at,NODES[COUNTER])>=STAFF_RADIUS_M:
        result["handoff"]="waiting_exact_counter"
    elif incoming!=4 or stock+units>CAPACITY:
        result["handoff"]="waiting_stock_capacity_or_incoming"
    else:
        result["handoff"]="shape_of_original_handoff_only"
    return result,(phase,goal,at)

def _route(origin,weather,access,availability):
    require(origin is None or type(origin) is str and len(origin)<=64,"route origin")
    reply={"path_node_ids":[],"path_xyz_m":[],"show_only_no_walk":False,
           "certified_weather_safe":False,"physical_clearance_known":False,"referral_target":None}
    if weather!="within_stock_shelter_thresholds":
        reply["state"]="withheld_weather_unknown_or_shelter"
    elif access!="fixture_ready":
        reply["state"]="withheld_access_unknown_or_unready"
    elif availability!="dry_supply_available":
        reply["state"]="withheld_service_unavailable"
    elif origin not in NODES:
        reply["state"]="withheld_unknown_origin_no_cross_site_route"
    else:
        i=ENTRY_TO_COUNTER.index(origin)
        path=ENTRY_TO_COUNTER[i:]
        reply.update(state="bounded_original_graph_reference_only",path_node_ids=list(path),
                     path_xyz_m=[list(NODES[k]) for k in path],show_only_no_walk=True)
    return reply

def assess(ctx,raw,topic="bread"):
    """Return an inert projection from explicit data; never reads dependencies."""
    if type(topic) is not str or topic!="bread":
        return nonlocal_hold(topic)
    try:
        require(valid_context(ctx),"exact fixture context")
        d=fields(raw,SAMPLE_FIELDS,"sample fields")
        for key,value in (("schema",SCHEMA),("stock",STOCK),("roster_sha256",ROSTER_SHA256),("routine_sha256",ROUTINE_SHA256)):
            require(type(d[key]) is str and d[key]==value,"frozen "+key)
        ctxdata=fields(d["context"],CONTEXT_FIELDS,"sample context fields")
        for (k,v),want in zip(((k,ctxdata[k]) for k in ("owner","site","venue","profile","epoch","tick","tag")),seal(ctx)):
            require(type(v) is type(want) and v==want,"sample context "+k)
        minute=whole(d["minute"],0,1439,"game minute")
        weather=_weather(d["weather"])
        access=text(d["site_access"],ACCESS_VALUES,"site access")
        stock=whole(d["stock_ready"],0,CAPACITY,"stock ready")
        incoming=whole(d["incoming"],0,4,"incoming")
        require(incoming in (0,4),"original incoming projection")
        rows,current,present,staff_snapshot=_staff(d["staff"],minute,weather,access)
        scheduled=clock(minute,*HOURS)
        opened=present if scheduled else False
        if not scheduled:
            state="closed_hours"
        elif weather!="within_stock_shelter_thresholds":
            state="weather_hold"
        elif present is None:
            state="unknown_staff_presence"
        elif not present:
            state="staff_away"
        elif access!="fixture_ready":
            state="unknown_site_access" if access=="unknown" else "site_not_ready"
        elif stock==0:
            state="out_of_stock"
        else:
            state="dry_supply_available"
        all_queue=_queue(d["queue"],ctx)
        supply,supply_snapshot=_supply(d["supply"],minute,stock,incoming,opened,weather,access)
        queue=_queue_advice(all_queue,state,current,staff_snapshot,supply_snapshot)
        if supply["handoff"]=="shape_of_original_handoff_only" and any(
                q[2]=="bog_aziz" and q[-1]<TIMEOUT_S for q in all_queue):
            # An earlier pending dry queue choice is not a competing actual job,
            # but cannot by itself establish the actor is free to do both.
            supply["handoff"]="waiting_actor_queue_conflict"
        route=_route(d["route_origin"],weather,access,state)
    except Invalid as exc:
        bad=dry_base("invalid_sample")
        bad["field"]=str(exc)
        return bad
    r=dry_base(state)
    r.update(service={"site":SITE,"venue":VENUE,"name_tg":TITLE_TG,"stock_center_xyz_m":list(VENUE_CENTER),
                      "original_open_minutes":list(HOURS),"minute":minute,"scheduled":scheduled,
                      "sample_staff_present":present,"stock_open_predicate_on_sample_only":opened,
                      "bread_stock":stock,"weather":weather,"access":access,"quote_tg":ADVICE_TG[state]},
             staff=rows,staff_post_ids=current,baker_at_own_original_post="bog_rustam" in current,
             shopkeeper_at_own_original_post="bog_mavluda" in current,
             automatic_substitution=False,non_operational_children=list(ROSTER_ONLY),
             customer_queue=queue,supply=supply,route=route)
    return r

BEFORE_PHASE="before_policy"
AFTER_PHASE="before_return"
MAX_SNAPSHOT_DEPTH=8
MAX_SNAPSHOT_NODES=768
MAX_SNAPSHOT_LIST=16
MAX_SNAPSHOT_KEYS=32
MAX_SNAPSHOT_STRING=128
MAX_SNAPSHOT_BYTES=16384


def _canonical_snapshot(raw):
    """Detach exact inert primitives; no user-supplied conversion hooks."""
    count=0
    def detach(value,depth):
        nonlocal count
        count+=1
        require(depth<=MAX_SNAPSHOT_DEPTH and count<=MAX_SNAPSHOT_NODES,"fixture structure budget")
        kind=type(value)
        if kind is bool or value is None:
            return value
        if kind is int:
            require(-2**53<=value<=2**53,"fixture integer budget")
            return value
        if kind is float:
            require(math.isfinite(value),"fixture finite value")
            return value
        if kind is str:
            require(len(value)<=MAX_SNAPSHOT_STRING,"fixture string budget")
            return value
        if kind is list:
            require(len(value)<=MAX_SNAPSHOT_LIST,"fixture list budget")
            frozen=list.copy(value)
            require(len(frozen)<=MAX_SNAPSHOT_LIST,"fixture stable list budget")
            return [detach(item,depth+1) for item in frozen]
        if kind is dict:
            require(len(value)<=MAX_SNAPSHOT_KEYS,"fixture dictionary budget")
            members=tuple(dict.copy(value).items())
            require(len(members)<=MAX_SNAPSHOT_KEYS and all(type(k) is str and len(k)<=MAX_SNAPSHOT_STRING for k,_ in members),
                    "fixture dictionary keys")
            return {key:detach(item,depth+1) for key,item in members}
        raise Invalid("fixture contains non-primitive value")
    detached=detach(raw,0)
    wire=json.dumps(detached,ensure_ascii=True,allow_nan=False,sort_keys=True,separators=(",",":")).encode("ascii")
    require(len(wire)<=MAX_SNAPSHOT_BYTES,"fixture canonical byte budget")
    return wire,sha256(wire).digest()


def _bookend_reply(result,agreed=False):
    return result|{"two_fixture_reads_agreed":agreed,"actual_freshness_verified":False,
                   "producer_authority":"HOLD_NO_NATIVE_PRODUCER"}


class SnapshotAdapter:
    """Combined synthetic observations only; never an authenticated producer.

    Accepted shape is (same Context, exact phase, entire primitive packet),
    first before_policy, then before_return. The consumer calls no provider
    after the terminal tuple. Neither agreement nor phase labels establish
    native ownership, atomicity, actual freshness, or authority.
    """
    __slots__=("_busy","_spoiled")

    def __init__(self):
        self._busy=False
        self._spoiled=False

    def read(self,ctx,observe=None,*legacy_split,topic="bread",**legacy_named):
        if type(topic) is not str or topic!="bread":
            return _bookend_reply(nonlocal_hold(topic))
        if self._busy:
            self._spoiled=True
            return _bookend_reply(dry_base("nested_sample_refused"))
        if legacy_split or legacy_named:
            return _bookend_reply(dry_base("split_provider_not_supported"))
        try:
            if not valid_context(ctx):
                return _bookend_reply(dry_base("owner_site_or_epoch_not_bound"))
            before=seal(ctx)
        except AttributeError as error:
            if (type(ctx) is not Context or type(error) is not AttributeError or error.obj is not ctx
                    or type(error.name) is not str or error.name not in CONTEXT_FIELDS or hasattr(ctx,error.name)):
                raise
            return _bookend_reply(dry_base("owner_site_or_epoch_not_bound"))
        self._busy=True
        self._spoiled=False
        def bound(observation,phase):
            return (type(observation) is tuple and len(observation)==3 and observation[0] is ctx
                    and type(observation[1]) is str and observation[1]==phase and not self._spoiled
                    and valid_context(ctx) and seal(ctx)==before)
        try:
            first=observe()
            if not bound(first,BEFORE_PHASE):
                return _bookend_reply(dry_base("initial_phase_or_context_not_bound"))
            first_wire,first_digest=_canonical_snapshot(first[2])
            if not bound(first,BEFORE_PHASE):
                return _bookend_reply(dry_base("context_changed_during_snapshot_copy"))
            advice=assess(Context(*before),json.loads(first_wire))
            if "service" not in advice:
                return _bookend_reply(advice)
            last=observe()
            if not bound(last,AFTER_PHASE):
                return _bookend_reply(dry_base("terminal_phase_or_context_changed"))
            try:
                last_wire,last_digest=_canonical_snapshot(last[2])
            except Invalid:
                return _bookend_reply(dry_base("payload_changed_before_advice"))
            if not bound(last,AFTER_PHASE):
                return _bookend_reply(dry_base("terminal_phase_or_context_changed"))
            if first_digest!=last_digest or first_wire!=last_wire:
                return _bookend_reply(dry_base("payload_changed_before_advice"))
            return _bookend_reply(advice,True)
        except Invalid as exc:
            return _bookend_reply(dry_base("invalid_sample")|{"field":str(exc)})
        except Exception:
            return _bookend_reply(dry_base("fixture_provider_failed"))
        finally:
            self._busy=False
            self._spoiled=False
