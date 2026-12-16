"""LR-118 Débland detached attendance/staffing source proposal; fictional OROM only.
No files, time source, callbacks, Godot/project/UI API, scene state, signals, or commands.
"""
from typing import NamedTuple
from hashlib import sha1,sha256
from types import MappingProxyType
import json
import math

OWNER="581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
OWNER_BLOB="07055a69bb9c6cb1a373de87093db454b3e4b159"
BUNDLE_ACK="98699d0f50f181c8180e4357a6b0b254af33b0be"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER_COMMIT="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
ROSTER_BLOB="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
ROSTER_SHA="5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
DETACHED_SITE_COMMIT="6d1e63b2bcab3c3ec841af2a341c4b5839821be7"
PROBE_COMMIT="24e8d79a49f5cec8d5fde2e818096d54e4fc641b"
SITE_PLAN_SHA="64b366cb4cc87c4dc0e7ced949a3826518ec19e34307f8c792381ef251705766"
PROBE_SHA="ee1a5bd658d62beb0e64fc1f7dad1b1701323a851214ca2831b43de30c81682c"
SITE="lr106_debland_school"
VILLAGE="chashmasor"
NAME_TG="Мактаби Дебланд"
ROOT_XYZ=(251.,92.025,1530.)
DOOR_XYZ=(253.55,92.025,1530.)
BOARD_XYZ=(247.53,93.635,1530.)
STOCK_GRAVEL_LOOP=(268.,92.,1530.)
PHYSICAL_CELLS=((15,24),(16,24))
BOARD_HOURS=(480,930)
COVER_CENTER=(257.,92.,1530.)
COVER_RADIUS_M=12.
OBSERVER_NEAR_M=38.
OBSERVER_DRIFT_M=4.
BLOCKS=MappingProxyType({"school_am":(465,780),"school_pm":(720,1080)})
TEACHING_TEMPLATE=(540,1050)
STOCK_HOUSES=frozenset(("cha_home_01","cha_home_02","cha_home_03"))
# An accepted outline and a roster entry are not assignment/attendance evidence.
# These exact empty authority tables must never be read from a fixture.
STAFF_ASSIGNMENTS=()
STUDENT_ENROLMENTS=()
ACTUAL_SUBSTITUTE_POOL=()
PROFILE="detached_fictional_fixture_only"
SCHEMA="orom.lr118.debland-attendance-fixture/1.1"
RESULT="orom.lr118.debland-school-source-advice/1.1"
MAX_REPORTS=8
CLAIMS=("unknown","reported_absence","reported_arrival","reported_break")
MAX_CAPTURE_BYTES=8192
MAX_DEPTH=10
INITIAL_PHASE="initial_complete_fixture"
TERMINAL_PHASE="terminal_complete_fixture"

class Invalid(ValueError):
    pass

def need(ok,tag):
    if not ok:raise Invalid(tag)

def exact_map(o,keys,tag):
    need(type(o) is dict and len(o)==len(keys) and all(type(k) is str for k in o) and set(o)==set(keys),tag)
    return o

def integer(o,a,b,tag):
    need(type(o) is int and a<=o<=b,tag)
    return o

def scalar(o,a,b,tag):
    need(type(o) in (int,float) and a<=o<=b and math.isfinite(o),tag)
    return float(o)

def term(o,values,tag):
    need(type(o) is str and o in values,tag)
    return o

def identical(o,value,tag):
    need(type(o) is type(value) and o==value,tag)

def tf(o,tag):
    need(type(o) is bool,tag)
    return o

def window(n,pair):
    return pair[0]<=n<pair[1]

def age_stage(n):
    if 6<=n<=11:return "child"
    if 12<=n<=17:return "adolescent"
    if 18<=n<=120:return "adult"
    return None

class Row(NamedTuple):
    identity:str
    village:str
    family:str
    age:int
    stage:str
    role:str
    block:str
    home_state:str
    home_ref:str

def sealed_relevant_roster(raw):
    """Select only explicitly relevant roles from the exact immutable fiction roster.
    The pinned record is input text, not game resident state. Don't export names.
    """
    need(type(raw) is bytes and len(raw)==43112 and sha256(raw).hexdigest()==ROSTER_SHA
         and sha1(b"blob 43112\0"+raw).hexdigest()==ROSTER_BLOB,"exact historical roster, not a live profile")
    whole=json.loads(raw)
    rows={}
    for h in whole["households"]:
        for x in h["members"]:
            if x["day_role"]!="teaching" and (x["day_role"]!="study" or h["site_id"]!=VILLAGE):
                continue
            key=x["id"]
            need(key not in rows,"duplicate source identity")
            bound=h["home_binding"]
            home=bound.get("home_id",bound.get("plot_key"))
            rows[key]=Row(key,h["site_id"],h["id"],x["age_years"],x["life_stage"],x["day_role"],
                          x["routine"],bound["state"],home)
    students=tuple(x for x in rows.values() if x.role=="study")
    teachers=tuple(x for x in rows.values() if x.role=="teaching")
    need(len(students)==26 and all(age_stage(x.age)==x.stage and x.block in BLOCKS for x in students),"source pupil classification")
    need(len(teachers)==5 and all(x.village!=VILLAGE and age_stage(x.age)=="adult" and x.stage=="adult" for x in teachers),
         "no local teaching occupation")
    return MappingProxyType(rows)

class Stamp(NamedTuple):
    owner:str
    site:str
    village:str
    footprint:str
    profile:str
    epoch:int
    frame:int
    day:int

STAMP_KEYS=("owner","site","village","footprint","profile","epoch","frame","day")
def values(s):
    return tuple(getattr(s,k) for k in STAMP_KEYS) if type(s) is Stamp else ()

def valid(s):
    return (type(s) is Stamp and all(type(getattr(s,k)) is str for k in STAMP_KEYS[:5]) and
            values(s)[:5]==(OWNER,SITE,VILLAGE,SITE_PLAN_SHA,PROFILE) and
            type(s.epoch) is int and 0<s.epoch<=10**9 and type(s.frame) is int and 0<=s.frame<=10**9
            and type(s.day) is int and 0<=s.day<100000)

def fixture_stamp(epoch,frame,day):
    q=Stamp(OWNER,SITE,VILLAGE,SITE_PLAN_SHA,PROFILE,epoch,frame,day)
    need(valid(q),"fixture stamp")
    return q

class Observation(NamedTuple):
    phase:str
    stamp:Stamp
    packet:bytes


def _bounded_bytes(b):
    return type(b) is bytes and 1<=len(b)<=MAX_CAPTURE_BYTES


def _capture_type(o,phase):
    return (type(o) is Observation and type(o.phase) is str and o.phase==phase and valid(o.stamp))


def _depth_before_parse(raw):
    # A quote-aware structural cap before decoding, independent of the parser's
    # recursion limits; this also caps malicious invalid arrays and objects.
    level=0
    quoted=False
    escape=False
    for c in raw:
        if quoted:
            if escape:escape=False
            elif c==92:escape=True
            elif c==34:quoted=False
        elif c==34:quoted=True
        elif c in (91,123): # [ {
            level+=1
            need(level<=MAX_DEPTH,"packet nesting exceeded")
        elif c in (93,125): # ] }
            level-=1
            need(level>=0,"malformed packet delimiters")
    need(not quoted and not escape and level==0,"malformed packet delimiters")


def _json_object(pairs):
    out={}
    for k,v in pairs:
        need(k not in out,"duplicate serialized member")
        out[k]=v
    return out


def _json_int(raw):
    need(len(raw)<=17,"oversized integer token")
    return int(raw)


def _json_float(raw):
    need(len(raw)<=32,"oversized decimal token")
    f=float(raw)
    need(math.isfinite(f),"nonfinite decimal token")
    return f


def _json_constant(_):
    raise Invalid("nonfinite constant")


def _decode_owned_bytes(raw):
    need(_bounded_bytes(raw),"fixed immutable fixture bytes")
    _depth_before_parse(raw)
    try:
        d=json.loads(raw.decode("ascii"),object_pairs_hook=_json_object,parse_constant=_json_constant,
                     parse_int=_json_int,parse_float=_json_float)
        same=json.dumps(d,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False).encode("ascii")
    except (UnicodeError,ValueError,RecursionError):
        raise Invalid("invalid bounded fixture JSON") from None
    need(raw==same,"noncanonical fixture bytes")
    return d


def withheld(reason):
    return {"schema":RESULT,"status":reason,"school_id":SITE,"fictional_detached_only":True,
            "current_school_mounted":False,"current_school_open":False,"teacher_confirmed":0,
            "attendance_confirmed":0,"lessons_or_grades_recorded":0,"may_announce_school_live":False,
            "may_attend_or_move":False,"may_assign_or_enroll":False,"may_substitute":False,
            "may_write_school_record":False,"may_save_or_mount":False,"real_identities_processed":False}

def _weather(o):
    if o is None:return "unknown"
    w=exact_map(o,("rain","wind","fog"),"weather")
    amounts=[scalar(w[k],0,1,"weather "+k) for k in ("rain","wind","fog")]
    return "shelter_threshold_exceeded" if any(x>lim for x,lim in zip(amounts,(.08,.73,.55))) else "within_stock_thresholds"

def _access(o,s):
    d=exact_map(o,("actor_distance_m","primary_offset_m","cover_ready","cover_center","cover_radius_m","cells","path_boundary","scope"),
                "hypothetical access summary")
    term(d["scope"],("fixture_only",),"no current native access receipt")
    gap=None if d["actor_distance_m"] is None else scalar(d["actor_distance_m"],0,4000,"actor distance")
    offset=None if d["primary_offset_m"] is None else scalar(d["primary_offset_m"],0,2000,"primary observer offset")
    area=d["cover_center"]
    need(type(area) is list and len(area)==3 and tuple(scalar(a,-3000,3000,"cover center") for a in area)==COVER_CENTER,"exact dry cover center")
    need(scalar(d["cover_radius_m"],0,300,"cover radius")==COVER_RADIUS_M,"exact dry cover radius")
    cover=d["cover_ready"]
    if cover is not None:tf(cover,"cover flag")
    aperture=term(d["path_boundary"],("unknown","blocked","fixture_clear"),"aperture is not actual safe path")
    seen=set();objects=set();problems=set()
    rows=d["cells"]
    need(type(rows) is list and len(rows)<=2,"two-cell bounded data")
    for cell in rows:
        c=exact_map(cell,("key","frame","ready_frame","grid_m","lod","physics","visual","body_rid","shape_rid"),
                    "terrain row")
        need(type(c["key"]) is list and len(c["key"])==2,"cell key")
        key=tuple(integer(i,-100,100,"cell axis") for i in c["key"])
        need(key in PHYSICAL_CELLS and key not in seen,"exact same school cell IDs and unique rows")
        seen.add(key)
        frame=integer(c["frame"],0,10**9,"cell frame")
        ready=integer(c["ready_frame"],0,10**9,"cell ready frame")
        grid=scalar(c["grid_m"],.01,32,"cell grid")
        lod=integer(c["lod"],0,8,"cell lod")
        body=integer(c["body_rid"],1,2**53,"fixture body RID")
        shape=integer(c["shape_rid"],1,2**53,"fixture shape RID")
        need(body!=shape and body not in objects and shape not in objects,"one physical identity per shape/cell")
        objects.update((body,shape))
        physical=tf(c["physics"],"physics flag")
        visible=tf(c["visual"],"visual flag")
        if frame!=s.frame or ready>=s.frame:problems.add("stale_or_not_ready")
        if grid!=2. or lod!=0 or not physical or not visible:problems.add("not_exact_lod0_visible_physical_fixture")
    if gap is None or offset is None or cover is not True:
        return "hold_unknown_actor_observer_or_cover"
    if gap>OBSERVER_NEAR_M or offset>OBSERVER_DRIFT_M or seen!=set(PHYSICAL_CELLS):
        return "hold_outside_observer_or_required_cells_missing"
    if problems:
        return "hold_" + ("stale_or_not_ready" if "stale_or_not_ready" in problems else "not_exact_lod0_visible_physical_fixture")
    if aperture!="fixture_clear":
        return "hold_unknown_or_blocked_path"
    return "dry_access_fields_consistent_but_not_native"

PACKET_KEYS=("schema","stock","roster","shape_probe","stamp","minute","closure","weather","access","reports","substitute_candidate")
REPORT_KEYS=("id","school_id","family","age","role","block","presence")

def _classification(rows, raw, minute, availability):
    need(type(raw) is list and len(raw)<=MAX_REPORTS,"bounded explicit resident reports")
    seen=set()
    result=[]
    for d in raw:
        r=exact_map(d,REPORT_KEYS,"report accepts no names, locations, live grades or authorization")
        person=rows.get(term(r["id"],rows.keys(),"known fictional identity only"))
        need(person.identity not in seen,"duplicate or contradictory role/timing report")
        seen.add(person.identity)
        identical(r["school_id"],SITE,"same school ownership")
        identical(r["family"],person.family,"exact roster household label")
        identical(r["age"],person.age,"age cannot be overridden")
        role=term(r["role"],("student","teacher","substitute"),"role is not a work permission")
        expected="student" if person.role=="study" else "teacher"
        need(role==expected or role=="substitute" and expected=="teacher","student/worker role conflict")
        identical(r["block"],person.block,"exact source template, not a newly assigned class")
        claim=term(r["presence"],CLAIMS,"hypothetical presence only")
        if role=="student":
            need(person.village==VILLAGE and age_stage(person.age)==person.stage and person.stage in ("child","adolescent"),
                 "matching local minor study label")
            block=BLOCKS[person.block]
            common=(max(BOARD_HOURS[0],block[0]),min(BOARD_HOURS[1],block[1]))
            home_state="original_stock_household_not_child_body_or_bed" if person.home_ref in STOCK_HOUSES else "placement_unresolved_no_household_route"
            if not window(minute,common):status="outside_combined_reference_window"
            elif availability!="reference_window_but_no_assigned_staff_or_enrollees":status="held_time_weather_or_access"
            elif claim=="reported_arrival":status="reported_arrival_not_attendance_or_enrollment"
            else:status="study_label_without_attendance"
            public={"id":person.identity,"role":role,"age":person.age,"life_stage":person.stage,"cohort_template":person.block,
                    "source_generic_work_or_study_window":list(block),"reference_window_overlap":list(common),
                    "source_home_ref":person.home_ref,"source_home_evidence":home_state,"stock_child_body_or_own_bed":None,
                    "reconciled_current_school_assignment":None,"counts_as_attendance":False}
        else:
            need(person.role=="teaching" and person.stage=="adult" and age_stage(person.age)=="adult",
                 "adult historic teaching occupation only")
            status="nonlocal_occupation_not_a_staff_or_substitute_link"
            public={"id":person.identity,"role":role,"age":person.age,"life_stage":person.stage,"occupation":"teaching",
                    "roster_village":person.village,"generic_work_template_window":list(TEACHING_TEMPLATE),
                    "inside_generic_work_template_window":window(minute,TEACHING_TEMPLATE),
                    "source_home_ref":person.home_ref,"reconciled_school_post_or_shift":None,
                    "substitute_approved":False,"counts_as_present_staff":False}
        public["reported_presence_unverified"]=claim
        public["state"]=status
        result.append(public)
    return result

def _substitute(rows,who):
    if who is None:
        return {"state":"no_linked_reserve_known","candidate":None,"automatically_assigned":False}
    p=rows.get(term(who,rows.keys(),"known source person only"))
    need(p.role=="teaching" and p.stage=="adult" and age_stage(p.age)=="adult",
         "never substitute a pupil or another occupation")
    return {"state":"historical_nonlocal_teaching_label_not_a_proposed_transfer","candidate":p.identity,
            "roster_village":p.village,"linked_local_staff":False,"automatically_assigned":False}

class SchoolPilot:
    """Pure detached evaluation. Repository and real credentials are not an API."""
    __slots__=("_relevant",)
    def __init__(self,exact_roster_bytes):
        self._relevant=sealed_relevant_roster(exact_roster_bytes)

    def _evaluate_verified(self,s,packet):
        try:
            need(valid(s),"exact detached stamp")
            q=exact_map(packet,PACKET_KEYS,"strict packet shape")
            for k,v in (("schema",SCHEMA),("stock",BASE),("roster",ROSTER_SHA),("shape_probe",PROBE_SHA)):
                identical(q[k],v,"immutable "+k)
            stamp=exact_map(q["stamp"],STAMP_KEYS,"bound packet stamp")
            for k,v in zip(STAMP_KEYS,values(s)):
                identical(stamp[k],v,"same stamp "+k)
            minute=integer(q["minute"],0,1439,"source game minute")
            closure=term(q["closure"],("unknown","no_fixture_closure_reported","fixture_local_pause"),"fixture closure")
            w=_weather(q["weather"])
            access=_access(q["access"],s)
            schedule=window(minute,BOARD_HOURS)
            if not schedule:
                reason="outside_authored_board_window"
            elif closure=="fixture_local_pause":
                reason="fixture_closure_reported"
            elif closure=="unknown":
                reason="closure_state_unknown"
            elif w!="within_stock_thresholds":
                reason="hold_unknown_weather_or_shelter"
            elif access!="dry_access_fields_consistent_but_not_native":
                reason="hold_unverified_school_access"
            else:
                reason="reference_window_but_no_assigned_staff_or_enrollees"
            held_rows=_classification(self._relevant,q["reports"],minute,reason)
            reserve=_substitute(self._relevant,q["substitute_candidate"])
        except Invalid as exc:
            return withheld("invalid_or_conflicting_fixture")|{"field":str(exc)}
        return withheld(reason)|{
            "source_location":{"name_tg":NAME_TG,"village_id":VILLAGE,"proposed_root_xyz":list(ROOT_XYZ),
                  "door_xyz":list(DOOR_XYZ),"board_xyz":list(BOARD_XYZ),"stock_gravel_link":list(STOCK_GRAVEL_LOOP),
                  "required_current_terrain_cells":[list(x) for x in PHYSICAL_CELLS],"travel_path_authorized":False},
            "time":{"game_day":s.day,"minute":minute,"draft_board_window":list(BOARD_HOURS),
                    "within_authored_board_window":schedule,"calendar_or_actual_classes_known":False,"fixed_breaks":None,
                    "AM_study_reference_clipped_to_board":[480,780],"PM_study_reference_clipped_to_board":[720,930],
                    "overlap_without_room_or_staff_resolution":schedule and 720<=minute<780},
            "scope":{"closure":closure,"weather":w,"access":access,"no_child_transport":True,
                     "partial_33_terrain_shape_probes_do_not_create_attendance":True},
            "staff_assignments":list(STAFF_ASSIGNMENTS),"enrolments":list(STUDENT_ENROLMENTS),
            "actual_substitute_pool":list(ACTUAL_SUBSTITUTE_POOL),"substitute":reserve,"reports":held_rows,
            "roster_counts":{"global_historic_teaching_labels":5,"same_village_teaching_labels":0,
                   "local_study_labels":26,"children_6_11_labels":15,"adolescents_12_17_labels":11,
                   "school_am_labels":19,"school_pm_labels":7,"study_labels_in_original_homes":6,
                   "awaiting_home_placement_labels":20},
            "presence_is_fixture_not_attendance":True}

    def read(self,initial,terminal):
        """Match two complete inert phase-tagged samples; no supplier invocation.

        Stamp object identity, complete byte equality and packet-embedded stamp
        values are separate requirements. There is no live authenticity or
        runtime permission, even for identical valid bytes.
        """
        if not _capture_type(initial,INITIAL_PHASE):
            return withheld("not_bound_to_detached_school")
        if (not _capture_type(terminal,TERMINAL_PHASE) or terminal is initial or
            terminal.stamp is not initial.stamp):
            return withheld("school_scope_changed_or_unbound_terminal")
        if not _bounded_bytes(initial.packet) or not _bounded_bytes(terminal.packet):
            return withheld("invalid_or_oversized_fixture_capture")
        # Compare the whole immutable input, not a time token, identity of a
        # mutable container, partial digest or derived set of decisions.
        if initial.packet!=terminal.packet:
            return withheld("fixture_payload_changed_at_terminal")
        try:
            owned=_decode_owned_bytes(initial.packet)
        except Invalid as exc:
            return withheld("invalid_or_conflicting_fixture")|{"field":str(exc)}
        return self._evaluate_verified(initial.stamp,owned)
