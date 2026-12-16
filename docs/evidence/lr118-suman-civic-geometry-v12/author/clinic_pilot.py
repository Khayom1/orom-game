"""Detached LR-118 Суман clinic source admission audit for fictional OROM.
No Godot, game, user records, clock, payment, treatment, triage or dispatch.
v1.2 retains v1.1's combined reader; distinguishes probe and standing geometry.
"""
from dataclasses import dataclass
from hashlib import sha256
import json
import math
import re
from types import MappingProxyType

OWNER="581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
OWNER_BLOB="07055a69bb9c6cb1a373de87093db454b3e4b159"
J2_ACK="98699d0f50f181c8180e4357a6b0b254af33b0be"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER_COMMIT="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
ROSTER_BLOB="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
ROSTER_SHA="5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
ALT_HANDOFF="cdedeea396126aa3d28d2a4f70d85690c4a5d517"
PLAN="116f9055c12b69a799319b5db90ff5c5a9e1d346cfba293ab76bc4407893da2d"
PEER="8db5af5f513eb8e91241b60ea9086c3ad8d3501b83b03509210edd8486066ed7"
VILLAGE="bogiston"
SITE="lr106_chikal_suman_east_candidate"
LABEL_TG="Маркази саломатии Суман"
CENTER=(-208.0,34.025,800.0)
RECEPTION=(-208.0,34.245,799.15)
DOORWAY=(-208.0,34.245,803.11)
LOOP=(-238.0,34.0,810.4)
APPROACH_M=31.09911486
CELLS=((8,12),(8,13))
HOURS=(480,1020)
GENERIC_PAID_DAY=(540,1050)
POCKET="separate_dry_fixture_only"
SCHEMA="orom.lr118.suman-clinic-fixture/2"
RESULT="orom.lr118.suman-clinic-source-advice/2"
MAX_TICK=10**9
MAX_CANON_NODES=1024
MAX_CANON_DEPTH=9
# Original rural startup-clearance query, descriptive only for this fixture.
STOCK_STARTUP_PROBE_RADIUS_M=.29
STOCK_STARTUP_PROBE_HEIGHT_M=1.65
# Conservative envelope of the larger source-authored standing NPC capsule.
SYNTHETIC_BODY_RADIUS_M=.30
SYNTHETIC_BODY_HEIGHT_M=1.70

@dataclass(frozen=True,slots=True)
class Candidate:
    occupation: str
    home_plot: str
    premise: str
    proposed_home_source_only: str|None=None
    proposed_bed_source_only: str|None=None

# Unplaced source records are not admitted; staff/site roles are empty by design.
LOCAL=MappingProxyType({
    "p026_n02":Candidate("clinic_admin","p026","screen_as_unplaced_administration_candidate_only"),
    "p029_n03":Candidate("health_service","p029","screen_as_unplaced_health_occupation_only","bog_home_p029","bog_home_p029_bed_03")
})
SITE_ROLES=MappingProxyType({"reception":(),"examination":()})
RECEIVING_SERVICES=MappingProxyType({})
QUEUE_LANES=("reception_access","examination_access")
MAX_TICKETS=4
TTL_TICKS=75
SCREENING_ROLE=MappingProxyType({"p026_n02":"reception","p029_n03":"examination"})
_ROW_KEY=object()

class Invalid(ValueError):
    pass

def need(ok,name):
    if not ok:
        raise Invalid(name)

def fields(o,tags,name):
    need(type(o) is dict and len(o)==len(tags) and all(type(k) is str for k in o) and set(o)==set(tags),name)
    return o

def whole(x,lo,hi,name):
    need(type(x) is int and lo<=x<=hi,name)
    return x

def numeric(x,lo,hi,name):
    need(type(x) in (int,float) and lo<=x<=hi and math.isfinite(x),name)
    return float(x)

def choice(x,choices,name):
    need(type(x) is str and x in choices,name)
    return x

def boolv(x,name):
    need(type(x) is bool,name)
    return x

def same_text(x,y,name):
    need(type(x) is str and x==y,name)

def regular(x,pattern,name):
    need(type(x) is str and len(x)<=64 and re.fullmatch(pattern,x) is not None,name)
    return x

def bounded_position(x,name):
    need(type(x) is list and len(x)==3,name)
    return tuple(numeric(v,-3000,3000,name) for v in x)

@dataclass(frozen=True,slots=True)
class Stamp:
    owner:str
    village:str
    site:str
    cut:str
    pocket:str
    epoch:int
    frame:int
    tick:int

STAMP_KEYS=("owner","village","site","cut","pocket","epoch","frame","tick")
SAMPLE_KEYS=("schema","stock","roster_sha","alternate_peer_sha","stamp","minute","presence","approach","queue","requested_referral")

def stamp_fixture(epoch,frame,tick):
    s=Stamp(OWNER,VILLAGE,SITE,PLAN,POCKET,epoch,frame,tick)
    need(valid(s),"inert stamp")
    return s

def valid(s):
    return (type(s) is Stamp and all(type(getattr(s,k)) is str for k in STAMP_KEYS[:5]) and
            (s.owner,s.village,s.site,s.cut,s.pocket)==(OWNER,VILLAGE,SITE,PLAN,POCKET) and
            all(type(getattr(s,k)) is int and 0<=getattr(s,k)<=MAX_TICK for k in STAMP_KEYS[5:]) and s.epoch>0)

def imprint(s):
    return tuple(getattr(s,k) for k in STAMP_KEYS) if type(s) is Stamp else ()

def no_authority(reason):
    return {"schema":RESULT,"class":"inert fictional fixture; never a current world observation",
            "site":SITE,"owner":OWNER,"reason":reason,"mounted":False,"currently_open":False,
            "real_medical_service_or_patient_data":False,"native_staff_or_arrival_observed":False,
            "may_walk":False,"may_open":False,"may_enroll":False,"may_book_or_assign":False,
            "may_refer_or_dispatch":False,"may_treat_or_advise_medically":False,"may_pay":False,"stock_writes":0,
            "actual_freshness_verified":False,"two_fixture_reads_agreed":False}

def clinic_location_reference():
    return {"site":SITE,"label_tg":LABEL_TG,"village_tg":"Чикал","existing_stock_village_id":VILLAGE,
            "center_xyz":list(CENTER),"reception_standing_source_anchor_xyz":list(RECEPTION),
            "doorway_source_anchor_xyz":list(DOORWAY),"source_approach_m":APPROACH_M,
            "map_registered":False,"historic_p022_protected":True,"plot_or_home_granted":False}

def _presence(raw,minute):
    rows=fields(raw,LOCAL.keys(),"exact two roster-only local IDs")
    output={}
    observed_bodies=[]
    for identity,base in LOCAL.items():
        row=rows[identity]
        display="not_reported"
        geometry=None
        if row is not None:
            r=fields(row,("site","id","occupation","role_claim","state","position"),"presence record fields")
            for key,value in (("site",SITE),("id",identity),("occupation",base.occupation)):
                same_text(r[key],value,"presence "+key)
            signal=choice(r["state"],("unknown","away","on_break","claimed_present"),"presence state")
            role=choice(r["role_claim"],("reception","examination"),"role claim")
            need(role==SCREENING_ROLE[identity],"mismatched roster-only screening lane")
            point=None if r["position"] is None else bounded_position(r["position"],"presence position")
            if signal=="claimed_present" and point is not None:
                for prior in observed_bodies:
                    # Standing NPC envelope, not the startup probe or measured clearance.
                    need(not (math.hypot(prior[0]-point[0],prior[2]-point[2]) < 2*SYNTHETIC_BODY_RADIUS_M
                              and abs(prior[1]-point[1]) < SYNTHETIC_BODY_HEIGHT_M),
                         "colliding hypothetical bodies")
                observed_bodies.append(point)
            if signal!="claimed_present":
                display=signal+"_unverified"
            elif role=="reception":
                geometry=None if point is None else math.dist(point,RECEPTION)<=.40
                display="unbound_claim_at_reception_reference" if geometry else "unbound_or_unmapped_reception_claim"
            else:
                display="unbound_claim_no_mapped_examination_anchor"
        output[identity]={"occupation_in_roster":base.occupation,"source_home_plot_reference":base.home_plot,
                          "roster_home_state":"awaiting_placement","stock_actor_linked":False,"stock_bed":None,
                          "assigned_clinic_role":None,"approved_post":None,"fixed_break":None,"substitute_for":None,
                          "proposed_home_source_only":base.proposed_home_source_only,"proposed_bed_source_only":base.proposed_bed_source_only,
                          "proposed_home_or_bed_active":False,
                          "screening_only":base.premise,"generic_paid_day_work_window":list(GENERIC_PAID_DAY),
                          "within_roster_template_window_not_assigned":GENERIC_PAID_DAY[0]<=minute<GENERIC_PAID_DAY[1],
                          "fixture_presence":display,"matches_reception_geometry_only":geometry}
    return output

def _weather(raw):
    if raw is None:
        return "unknown"
    p=fields(raw,("rain","wind","fog"),"weather")
    vals=[numeric(p[k],0,1,"weather "+k) for k in ("rain","wind","fog")]
    return "stock_shelter_threshold_exceeded" if any(a>b for a,b in zip(vals,(.08,.73,.55))) else "within_stock_shelter_thresholds"

def _terrain(value,s):
    if value is None:
        return "required_two_cells_not_reported"
    need(type(value) is list and len(value)<=2,"bounded exact terrain-cell set")
    ids=set()
    native_ids=set()
    reasons=[]
    for raw in value:
        d=fields(raw,("cell","frame","ready_frame","lod","lattice_m","physics","visual","body_rid","shape_rid"),"terrain record")
        c=d["cell"]
        need(type(c) is list and len(c)==2,"cell key")
        k=tuple(whole(x,-100,100,"cell axis") for x in c)
        need(k in CELLS and k not in ids,"same exact two terrain cells")
        ids.add(k)
        process_frame=whole(d["frame"],0,10**9,"cell frame")
        ready=whole(d["ready_frame"],0,10**9,"cell ready frame")
        lod=whole(d["lod"],0,8,"cell lod")
        lattice=numeric(d["lattice_m"],.01,16,"cell lattice")
        physics=boolv(d["physics"],"cell physics")
        visual=boolv(d["visual"],"cell visual")
        body=whole(d["body_rid"],1,2**53,"terrain body RID")
        shape=whole(d["shape_rid"],1,2**53,"terrain shape RID")
        need(body!=shape and body not in native_ids and shape not in native_ids,"distinct terrain registration IDs")
        native_ids.update((body,shape))
        if process_frame!=s.frame or ready>=s.frame:
            reasons.append("stale_or_unready_cell")
        if not physics:
            reasons.append("visual_only_cell")
        if not visual:
            reasons.append("not_observed_visible_fixture_cell")
        if lod!=0 or lattice!=2:
            reasons.append("coarse_cell")
    if ids!=set(CELLS):
        return "required_two_cells_not_reported"
    return next((x for x in ("stale_or_unready_cell","visual_only_cell","not_observed_visible_fixture_cell","coarse_cell") if x in reasons),
                "both_correct_shape_fields_in_fixture_only")

def _approach(raw,s,within):
    r=fields(raw,("origin","weather","terrain","crossing"),"approach fields")
    origin=choice(r["origin"],("unknown","suman_east_loop_anchor","suman_doorway_anchor"),"known approach origin")
    weather=_weather(r["weather"])
    terrain=_terrain(r["terrain"],s)
    cross=choice(r["crossing"],("unknown","blocked","fixture_reported_clear"),"stock-delivery crossing")
    if not within:
        reason="outside_candidate_reference_hours"
    elif weather!="within_stock_shelter_thresholds":
        reason="hold_weather"
    elif origin=="unknown":
        reason="unknown_source_origin"
    elif terrain!="both_correct_shape_fields_in_fixture_only":
        reason="hold_2m_stock_cell_observation"
    elif cross!="fixture_reported_clear":
        reason="hold_shared_delivery_crossing"
    else:
        reason="all_dry_requirements_shaped_in_fixture_but_unmounted"
    return {"state":reason,"weather":weather,"ground":terrain,"crossing":cross,"source_origin":origin,
            "all_named_static_geometry_known":True,"required_cells":[list(x) for x in CELLS],"requires_grid_m":2,
            "nominal_source_length_m":APPROACH_M,"shared_stock_route_reference_xyz":list(LOOP),
            "safe_to_travel":False,"known_traffic_priority":False,"path_to_issue":None}

def _queue(raw,s,within):
    need(type(raw) is list and len(raw)<=MAX_TICKETS,"limited fictional queue")
    rows=[]
    tokens=set()
    orders=set()
    for q in raw:
        q=fields(q,("ticket","lane","entered_tick","entered_epoch","order"),"ticket keys only; no patient data")
        key=regular(q["ticket"],r"fixture_[0-9]{4}","anonymous fictional ticket")
        lane=choice(q["lane"],QUEUE_LANES,"access-check lane only")
        born=whole(q["entered_tick"],0,min(s.tick,MAX_TICK-TTL_TICKS),"ticket logical time and reachable expiry")
        need(whole(q["entered_epoch"],1,MAX_TICK,"ticket birth epoch")==s.epoch,"historical ticket birth epoch")
        order=whole(q["order"],0,MAX_TICK,"ticket explicit order")
        need(key not in tokens and order not in orders,"no duplicate ticket/order")
        tokens.add(key)
        orders.add(order)
        rows.append((born,order,lane,key))
    head={}
    projected=[]
    for born,order,lane,key in sorted(rows):
        age=s.tick-born
        if age>=TTL_TICKS:
            state="expired_without_action"
        else:
            first=head.setdefault(lane,key)
            if first!=key:
                state="waiting_fifo_in_lane"
            elif not within:
                state="outside_reference_hours"
            elif lane=="reception_access":
                state="held_no_verified_reception_assignment"
            else:
                state="held_no_verified_examination_role_or_room"
        projected.append({"ticket":key,"lane":lane,"age_ticks":age,"expires_tick":born+TTL_TICKS,"state":state,
                          "served":False,"appointment_created":False})
    return {"explicit_fixture_count":len(rows),"head_by_lane":head,"rows":projected,"native_queue_observed":False,
            "requests_generated":0,"fictional_limit":MAX_TICKETS,"fictional_timeout_ticks":TTL_TICKS}

def _referral(destination):
    if destination is not None:
        regular(destination,r"[a-z][a-z0-9_-]{1,63}","opaque named destination only")
    # The exact package contains no recipient approved as a mapped, active
    # receiving service. This table is not accepted from a sample or mutable UI.
    record=RECEIVING_SERVICES.get(destination)
    if record is None or (destination==SITE or record.get("stock_map_id") is None):
        return {"state":"UNKNOWN_NO_MAPPED_RECEIVING_SERVICE","destination":None,"address_or_route":None,"assigned":False}
    return {"state":"KNOWN_MAPPED_REFERENCE_ONLY","destination":record["stock_map_id"],"address_or_route":None,"assigned":False}

def _availability(within):
    return {"site_state":"alternate_source_not_mounted","reference_window_open":within,
            "reference_hours_game_minutes":list(HOURS),"live_open":False,
            "reception":{"source_anchor_exists":True,"staff_ids":list(SITE_ROLES["reception"]),
                         "state":"not_staffed_no_role_binding","native_presence":False},
            "examination":{"source_room_mapped":False,"staff_ids":list(SITE_ROLES["examination"]),
                           "state":"held_no_examination_role_or_room","native_presence":False},
            "explicit_staff_break_schedule":None,"role_substitution_granted":False}

def _assess_detached(s,raw):
    try:
        need(valid(s),"bound synthetic owner/site/frame")
        d=fields(raw,SAMPLE_KEYS,"strict fictional sample envelope")
        for k,value in (("schema",SCHEMA),("stock",BASE),("roster_sha",ROSTER_SHA),("alternate_peer_sha",PEER)):
            same_text(d[k],value,"frozen "+k)
        q=fields(d["stamp"],STAMP_KEYS,"fixture scope stamp")
        for k,b in zip(STAMP_KEYS,imprint(s)):
            need(type(q[k]) is type(b) and q[k]==b,"same stamp "+k)
        minute=whole(d["minute"],0,1439,"logical game minute")
        within=HOURS[0]<=minute<HOURS[1]
        presence=_presence(d["presence"],minute)
        route=_approach(d["approach"],s,within)
        queue=_queue(d["queue"],s,within)
        referral=_referral(d["requested_referral"])
    except Invalid as exc:
        return no_authority("invalid_fixture")|{"field":str(exc)}
    status="reference_hours_open_but_site_and_roles_held" if within else "outside_reference_hours_site_and_roles_held"
    return no_authority(status)|{"location_reference":clinic_location_reference(),
            "requested_minute":minute,"availability":_availability(within),"candidates":presence,
            "occupation_counts_global_not_staff":{"health_service":5,"clinic_admin":3},
            "approach":route,"queue":queue,"referral":referral}

def _canonical(value):
    """Copy and encode only bounded, exact inert types; never call user hooks."""
    count=0
    def copy(v,depth):
        nonlocal count
        count+=1
        need(count<=MAX_CANON_NODES and depth<=MAX_CANON_DEPTH,"fixture data budget")
        t=type(v)
        if v is None or t is bool:
            return v
        if t is str:
            need(len(v)<=128,"fixture string budget")
            return v
        if t is int:
            need(-2**53<=v<=2**53,"fixture integer budget")
            return v
        if t is float:
            need(math.isfinite(v),"fixture finite number")
            return v
        if t is list:
            part=list.copy(v)
            need(len(part)<=16,"fixture list budget")
            return [copy(x,depth+1) for x in part]
        if t is dict:
            entries=tuple(dict.copy(v).items())
            need(len(entries)<=32 and all(type(k) is str and len(k)<=128 for k,_ in entries),"fixture key budget/type")
            return {k:copy(x,depth+1) for k,x in entries}
        raise Invalid("unsupported fixture value type")
    b=json.dumps(copy(value,0),sort_keys=True,separators=(",",":"),ensure_ascii=True,allow_nan=False).encode("ascii")
    return b,sha256(b).digest()


def _row_id(kind,value):
    need(type(value) is dict,"row fixture object")
    if kind=="presence":
        return choice(value.get("id"),LOCAL,"canonical presence row identity")
    if kind=="terrain":
        cell=value.get("cell")
        need(type(cell) is list and len(cell)==2,"canonical cell row identity")
        key=tuple(whole(x,-100,100,"cell row axis") for x in cell)
        need(key in CELLS,"canonical cell row identity")
        return key
    need(kind=="queue","known fixture row kind")
    return regular(value.get("ticket"),r"fixture_[0-9]{4}","canonical ticket row identity")


@dataclass(frozen=True,slots=True,init=False)
class FixtureRow:
    """A mint from a hypothetical observation, never an actual verified body or ticket."""
    scope:Stamp
    imprint:tuple
    kind:str
    row_id:str|tuple
    wire:bytes
    digest:bytes

    def __init__(self,secret,scope,kind,row_id,wire,digest):
        if secret is not _ROW_KEY:
            raise Invalid("typed fixture row must be minted at observation")
        for k,v in (("scope",scope),("imprint",imprint(scope)),("kind",kind),("row_id",row_id),
                    ("wire",wire),("digest",digest)):
            object.__setattr__(self,k,v)


def fixture_row(scope,kind,value):
    """Test-fixture mint. Do not call it to relabel old evidence at ingest."""
    need(valid(scope),"valid inert row scope")
    kind=choice(kind,("presence","terrain","queue"),"known fixture row kind")
    wire,digest=_canonical(value)
    return FixtureRow(_ROW_KEY,scope,kind,_row_id(kind,json.loads(wire)),wire,digest)


def _row(s,r,kind,expected_id=None):
    need(type(r) is FixtureRow and r.scope is s and r.imprint==imprint(s)
         and r.kind==kind and type(r.wire) is bytes and type(r.digest) is bytes
         and sha256(r.wire).digest()==r.digest,"stale, swapped, or unbound fixture row")
    value=json.loads(r.wire)
    rid=_row_id(kind,value)
    need(type(r.row_id) is type(rid) and r.row_id==rid
         and (expected_id is None or rid==expected_id),"swapped fixture row identity")
    return value


def _freeze_payload(s,raw):
    # Capture plain containers once. Rows supply a second, object-bound scope
    # decision, rather than trusting retagged copies of an earlier outer packet.
    need(type(raw) is dict,"strict versioned fixture envelope")
    top=fields(dict.copy(raw),SAMPLE_KEYS,"strict versioned fixture envelope")
    same_text(top["schema"],SCHEMA,"source fixture version")
    need(type(top["presence"]) is dict and type(top["approach"]) is dict,"typed snapshot groups")
    r=fields(dict.copy(top["presence"]),LOCAL.keys(),"exact two roster-only local IDs")
    approach=fields(dict.copy(top["approach"]),("origin","weather","terrain","crossing"),"approach fields")
    terrain=approach["terrain"]
    queue=top["queue"]
    need(terrain is None or (type(terrain) is list and len(terrain)<=2),"bounded fixture terrain rows")
    need(type(queue) is list and len(queue)<=MAX_TICKETS,"bounded fixture queue rows")
    terrain=None if terrain is None else list.copy(terrain)
    queue=list.copy(queue)
    need((terrain is None or len(terrain)<=2) and len(queue)<=MAX_TICKETS,"stable bounded fixture rows")
    fixed=top|{"presence":{id:None if row is None else _row(s,row,"presence",id) for id,row in r.items()},
               "approach":approach|{"terrain":None if terrain is None else [_row(s,row,"terrain") for row in terrain]},
               "queue":[_row(s,row,"queue") for row in queue]}
    return _canonical(fixed)


def assess(s,raw):
    """Unpaired inert fixture projection; never attests producer freshness."""
    if not valid(s):
        return no_authority("not_bound_to_exact_inert_site")
    expected=imprint(s)
    try:
        wire,_=_freeze_payload(s,raw)
        need(valid(s) and imprint(s)==expected,"fixture stamp drift while copying")
        return _assess_detached(Stamp(*expected),json.loads(wire))
    except Invalid as exc:
        return no_authority("invalid_fixture")|{"field":str(exc)}


class SnapshotReader:
    """One initial and one terminal *combined* read; never a live/native adapter.

    Providers offer (stamp, packet) in one read. No further callback happens
    after the terminal tuple; both stamp identity and immutable content must
    still match. This cannot prove that a fixture provider is truthful or its
    work is atomic, nor observe changes it made and undid before the read.
    """
    __slots__=("_busy","_reentered")
    def __init__(self):
        self._busy=False
        self._reentered=False

    def read(self,stamp,observe,*legacy_split_provider):
        if self._busy:
            self._reentered=True
            return no_authority("nested_read_refused")
        if legacy_split_provider:
            return no_authority("split_provider_not_supported")
        if not valid(stamp):
            return no_authority("not_bound_to_exact_inert_site")
        self._busy=True
        self._reentered=False
        expected=imprint(stamp)

        def bound(sample):
            return (type(sample) is tuple and len(sample)==2 and sample[0] is stamp
                    and valid(stamp) and imprint(stamp)==expected and not self._reentered)
        try:
            first=observe()
            if not bound(first):
                return no_authority("not_bound_to_exact_inert_site")
            first_wire,first_hash=_freeze_payload(stamp,first[1])
            if not bound(first):
                return no_authority("scope_changed_during_capture")
            answer=_assess_detached(Stamp(*expected),json.loads(first_wire))
            if "availability" not in answer:
                return answer
            last=observe()
            if not bound(last):
                return no_authority("scope_changed_before_return")
            try:
                last_wire,last_hash=_freeze_payload(stamp,last[1])
            except Invalid:
                return no_authority("payload_changed_before_return")
            if not bound(last):
                return no_authority("scope_changed_before_return")
            if first_hash!=last_hash or first_wire!=last_wire:
                return no_authority("payload_changed_before_return")
            return answer|{"two_fixture_reads_agreed":True,"fixture_wire_sha256":first_hash.hex()}
        except Invalid as exc:
            return no_authority("invalid_fixture")|{"field":str(exc)}
        except Exception:
            return no_authority("fixture_supplier_failed")
        finally:
            self._busy=False
            self._reentered=False
