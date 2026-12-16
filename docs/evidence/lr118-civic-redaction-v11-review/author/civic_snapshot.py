"""Detached LR-118 civic fixture consensus. No UI, site access, clock or world.
Feed the exact separately reviewed sources and bounded typed observations only.
"""
from dataclasses import dataclass
from hashlib import sha256
import json
import re
import sys
from types import MappingProxyType, ModuleType

STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
ROSTER="5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
SCHEMA="orom.lr118.civic-snapshot-source-display/1"

@dataclass(frozen=True,slots=True)
class Pin:
    commit:str
    code:str
    manifest:str
    peer:str
    site:str
    village:str
    module:str
    axes:tuple[str,...]

PINS=MappingProxyType({
    "school":Pin("4372390aeeaf60e518c177fb1a784d3e3915adea",
                 "f091f5d22d7bcf6fb26f1aa5818aa809a7c85292c3dfa3ffa39bc98b0399587d",
                 "91013e529da8fc6b70530231bc0e507076f240490d6cacf27d01a4d808743547",
                 "91b46ea49f1e0002688ce2f3de465b0d143c0e134df56c858852ac11ba02a5e1",
                 "lr106_debland_school","chashmasor","school_pilot_v11",("epoch","frame","day","minute")),
    "clinic":Pin("76250215ba14d6366e1dc4acd991c27d796c0562",
                 "9d4ee9b5825e9d0024998d62cf6f6b5166338379d22b5f5068639baf9b232161",
                 "5db416c6083e7db1182fbd48f962bcefcafb60edfb98544375c69b176f10aa7f",
                 "c6b9fe1735b998e926235d876da80d1d918f224ce66e9f575b4e14f011c8fd8a",
                 "lr106_chikal_suman_east_candidate","bogiston","clinic_pilot",("epoch","frame","tick","minute")),
    "help":Pin("1b85a8ad52a42084fe572db6d10177b890b8e184",
               "d262525a1cea4695a4457fb5a8c82c63553b58d153efe65206f12decb3fa151c",
               "b01425ce0d31d797eb4d1a685712adca353a7109a62e94630e1c902a1ba31268",
               "6a2d292da17ab451ecfa172991304b710aec220732af41ae2a75960e44bbeb9b",
               "lr106_yoqand_public_help_candidate","sarband","help_desk_v11",("frame","day","minute")),
})
AXES=("epoch","frame","day","tick","minute")
FALSE_FLAGS=("native_current_observation","simultaneous_native_capture","live_freshness","service_open_verified",
             "personnel_or_presence_verified","child_enrollment_or_attendance_verified","actual_clinic_action",
             "staffing_verified","may_serve","may_move","may_issue_route","may_assign","may_dispatch","may_save",
             "dispatch_or_payment","j4_ui_changed")
_SCOPE_TAG=re.compile(r"fixture_[a-z0-9_]{1,32}",re.ASCII)
_PACK=object()


class InvalidSource(ValueError):
    pass


@dataclass(frozen=True,slots=True)
class SourceFiles:
    commit:str
    code:bytes
    manifest:bytes
    peer:bytes


class ExactSources:
    __slots__=("_school","_clinic","_help","_school_model","_key")
    def __init__(self,key,school,clinic,help_source,model):
        if key is not _PACK:
            raise InvalidSource("exact published source binding required")
        self._school,self._clinic,self._help,self._school_model=school,clinic,help_source,model
        self._key=key


def _need(x,why):
    if not x:
        raise InvalidSource(why)


def _complete(x,c):
    return type(x) is c and all(hasattr(x,k) for k in c.__slots__)


def _named_complete(x,c):
    return type(x) is c and tuple.__len__(x)==len(c._fields)


def _exact_bytes(x,h,cap):
    return type(x) is bytes and 0<len(x)<=cap and sha256(x).hexdigest()==h


def _exec_pinned(kind,p,code):
    # Only hashes embedded above reach this interpreter. This is not a
    # generic plugin loader; there is no import path from the caller.
    name="_orom_civic_exact_"+kind+"_"+p.code[:12]
    m=ModuleType(name)
    previous=sys.modules.get(name)
    sys.modules[name]=m
    try:
        exec(compile(code,"<pinned civic "+p.module+">","exec"),m.__dict__)
    finally:
        if previous is None:
            del sys.modules[name]
        else:
            sys.modules[name]=previous
    return m


def bind_exact_sources(files,roster):
    """Take only exact local copies of three published code/manifest/peer objects."""
    _need(type(files) is dict and len(files)==3 and all(type(k) is str for k in files) and
          set(files)==set(PINS) and _exact_bytes(roster,ROSTER,65536),"exact civic set and roster")
    selected={}
    for k,p in PINS.items():
        f=files[k]
        _need(_complete(f,SourceFiles) and type(f.commit) is str and f.commit==p.commit and
              _exact_bytes(f.code,p.code,32768) and _exact_bytes(f.manifest,p.manifest,8192) and
              _exact_bytes(f.peer,p.peer,8192),"provenance:"+k)
        m=json.loads(f.manifest)
        t=json.loads(f.peer)
        key="files" if k=="clinic" else "source_files"
        _need(m[key][p.module+".py"]["sha256"]==p.code and m["native_engine_started"] is False and
              (t["manifest"]==p.manifest and t["live"] is False if k=="school" else
               t["exact_author"]==p.manifest and t["native"] is False and t["active_authorization"] is False if k=="clinic" else
               t["source_manifest"]==p.manifest and t["actual_authority"] is False),"peer linking:"+k)
        selected[k]=f.code
    s,c,h=(_exec_pinned(k,p,selected[k]) for k,p in PINS.items())
    _need((s.BASE,s.TREE,s.OWNER,s.ROSTER_SHA)==(c.BASE,c.TREE,c.OWNER,c.ROSTER_SHA)==(STOCK,TREE,OWNER,ROSTER) and
          h.STOCK==STOCK and all((m.SITE,m.VILLAGE)==(p.site,p.village) for m,p in zip((s,c,h),PINS.values())),
          "exact source baseline and sites")
    return ExactSources(_PACK,s,c,h,s.SchoolPilot(roster))


@dataclass(frozen=True,slots=True)
class Scope:
    """External fiction-only assembly label, not an observed producer epoch."""
    fixture:str
    owner:str
    stock:str
    tree:str
    epoch:int
    frame:int
    day:int
    tick:int
    minute:int


@dataclass(frozen=True,slots=True)
class ClinicCapture:
    stamp:object
    packet:dict


@dataclass(frozen=True,slots=True)
class Capture:
    # This is the caller's already-scoped fiction-only carrier. The adapter
    # never stamps a prior row into a new epoch or infers the missing axes.
    scope:Scope
    phase:str
    source_capture:object


@dataclass(frozen=True,slots=True)
class Submission:
    scope:Scope
    kind:str
    site:str
    village:str
    commit:str
    manifest:str
    peer:str
    initial:object
    terminal:object


@dataclass(frozen=True,slots=True)
class Row:
    kind:str
    display_class:str
    closure_state:str


@dataclass(frozen=True,slots=True)
class Decision:
    status:str
    scope:Scope|None=None
    rows:tuple[Row,...]=()

    def as_record(self):
        # Never include upstream source positions/rays/routes, role identifiers,
        # holdings, attendance, advice, treatment metadata, or staff counts.
        return {"schema":SCHEMA,"status":self.status,"only_detached_reference":True,
                "evidence_label_display_eligible":self.scope is not None,
                "common_upstream_axes":["frame","minute"] if self.scope is not None else [],
                "fixture_scope":None if self.scope is None else {
                    "epoch":self.scope.epoch,"frame":self.scope.frame,
                    "day":self.scope.day,"tick":self.scope.tick,"minute":self.scope.minute,
                    "not_upstream_live_proof":True},
                "rows":[{"kind":r.kind,"site":PINS[r.kind].site,"village":PINS[r.kind].village,
                         "pinned_public_source":PINS[r.kind].commit,"display_class":r.display_class,
                         "closure_state":r.closure_state,
                         "matching_upstream_axes":list(PINS[r.kind].axes),
                         "axes_only_from_detached_envelope":[a for a in AXES if a not in PINS[r.kind].axes]}
                        for r in self.rows],
                "effect_flags":dict.fromkeys(FALSE_FLAGS,False)}


def _int(x,a,b):
    return type(x) is int and a<=x<=b


def _same(v,w):
    return type(v) is type(w) and v==w


def _scope(s):
    return (_complete(s,Scope) and type(s.fixture) is str and _SCOPE_TAG.fullmatch(s.fixture) is not None and
            all(_same(x,y) for x,y in ((s.owner,OWNER),(s.stock,STOCK),(s.tree,TREE))) and
            _int(s.epoch,1,10**9) and _int(s.frame,1,10**9) and _int(s.day,0,99999) and
            _int(s.tick,0,10**9) and _int(s.minute,0,1439))


def _matching_scope(s,stamp,pin):
    return all(_same(getattr(stamp,a),getattr(s,a)) for a in pin.axes if a!="minute")


def _valid_clinic_stamp(c,stamp):
    if type(stamp) is not c.Stamp:
        return False
    try:
        return c.valid(stamp)
    except AttributeError as e:
        # No broad swallowing: only a genuinely uninitialized known member of
        # this exact local stamp is a structural refusal.
        if type(e) is AttributeError and e.obj is stamp and type(e.name) is str and e.name in c.STAMP_KEYS and not hasattr(stamp,e.name):
            return False
        raise


def _clinical_capture(c,s,p,a,b):
    if not (_complete(a,ClinicCapture) and _complete(b,ClinicCapture) and a is not b and a.stamp is b.stamp and
            _valid_clinic_stamp(c,a.stamp) and _matching_scope(s,a.stamp,p)):
        return False
    # Exact dictionaries with primitive keys only; no caller callbacks,
    # source mixed-key probes, or arbitrary code on the observation path.
    return all(type(x.packet) is dict and len(x.packet)==len(c.SAMPLE_KEYS) and
               all(type(k) is str for k in x.packet) and set(x.packet)==set(c.SAMPLE_KEYS)
               and _same(x.packet["minute"],s.minute) for x in (a,b))


def _school_capture(m,s,p,a,b):
    return (_named_complete(a,m.Observation) and _named_complete(b,m.Observation) and a is not b and a.stamp is b.stamp and
            _named_complete(a.stamp,m.Stamp) and m.valid(a.stamp) and _matching_scope(s,a.stamp,p) and
            _same(a.phase,m.INITIAL_PHASE) and _same(b.phase,m.TERMINAL_PHASE))


def _help_capture(m,s,p,a,b):
    def shape(x):
        return (_named_complete(x,m.Observation) and _named_complete(x.stamp,m.Stamp) and
                _named_complete(x.weather,m.Weather) and _named_complete(x.access,m.Access) and
                type(x.duties) is tuple and len(x.duties)<=2 and all(_named_complete(t,m.Duty) for t in x.duties) and
                (x.primary_absence is None or _named_complete(x.primary_absence,m.Absence)))
    return (shape(a) and shape(b) and a is not b and a.stamp is b.stamp and
            m._stamp(a.stamp) and _matching_scope(s,a.stamp,p) and
            _same(a.minute,s.minute) and _same(b.minute,s.minute))


def _school(suite,s,a,b):
    m=suite._school
    r=suite._school_model.read(a,b)
    f=r.get("time")
    if (type(f) is not dict or not _same(f.get("minute"),s.minute) or not _same(f.get("game_day"),s.day) or
        r["schema"]!=m.RESULT or r["school_id"]!=m.SITE or r["fictional_detached_only"] is not True or
        any(v is not False for k,v in r.items() if k.startswith("may_")) or
        any(r[k] is not False for k in ("current_school_mounted","current_school_open","real_identities_processed")) or
        any(not _same(r[k],0) for k in ("teacher_confirmed","attendance_confirmed","lessons_or_grades_recorded")) or
        any(r[k]!=[] for k in ("staff_assignments","enrolments","actual_substitute_pool"))):
        return None
    closure={"fixture_local_pause":"reported_fixture_closure","unknown":"unknown",
             "no_fixture_closure_reported":"no_fixture_notice_not_live"}.get(r["scope"]["closure"])
    state={"outside_authored_board_window":"outside_reference_window","fixture_closure_reported":"reported_fixture_closure",
           "closure_state_unknown":"unknown","hold_unknown_weather_or_shelter":(
               "unknown" if r["scope"]["weather"]=="unknown" else "weather_hold"),
           "hold_unverified_school_access":"unknown",
           "reference_window_but_no_assigned_staff_or_enrollees":"source_ready_reference_only"}.get(r["status"])
    return Row("school",state,closure) if state is not None and closure is not None else None


def _clinic(suite,s,a,b):
    m=suite._clinic
    # Only the two already supplied frames can be returned by this private
    # fixture callback. The upstream decides type/row seals, canonical copy,
    # recheck and complete terminal byte equality.
    calls=[]
    q=((a.stamp,a.packet),(b.stamp,b.packet))
    def supplier():
        n=len(calls)
        calls.append(n)
        if n>=2:
            raise InvalidSource("unexpected extra clinic fixture read")
        return q[n]
    r=m.SnapshotReader().read(a.stamp,supplier)
    if (not _same(r.get("requested_minute"),s.minute) or r.get("two_fixture_reads_agreed") is not True or calls!=[0,1] or
        r["schema"]!=m.RESULT or r["site"]!=m.SITE or r["owner"]!=OWNER or
        any(v is not False for k,v in r.items() if k.startswith("may_")) or
        any(r[k] is not False for k in ("mounted","currently_open","real_medical_service_or_patient_data",
                                       "native_staff_or_arrival_observed","actual_freshness_verified")) or
        not _same(r["stock_writes"],0) or any(r["availability"][k]["staff_ids"]!=[] for k in ("reception","examination"))):
        return None
    reason=r["approach"]["state"]
    if reason=="outside_candidate_reference_hours":
        state="outside_reference_window"
    elif reason=="hold_weather":
        state="unknown" if r["approach"]["weather"]=="unknown" else "weather_hold"
    elif reason in ("unknown_source_origin","hold_2m_stock_cell_observation","hold_shared_delivery_crossing"):
        state="unknown"
    elif reason=="all_dry_requirements_shaped_in_fixture_but_unmounted":
        state="source_ready_reference_only"
    else:
        return None
    # The pinned clinic contract has no independent closure signal. A paired
    # dry reference cannot fill that gap.
    return Row("clinic",state,"not_supplied_by_source")


def _help(suite,a,b):
    m=suite._help
    # Fixed unprivileged intent. No caller can inject wayfinding, service
    # actions, identity lookup, or take upstream reply text/route out.
    r=m.preview(m.Request("lost_item","other"),a,b)
    if (type(r) is not m.Result or r.world_status!=m.WORLD_HOLD or r.actual_effects!=() or
        r.route_sample!=() or m.ACTUAL_STAFF_ASSIGNMENTS!=() or m.ACTUAL_SUBSTITUTE_ASSIGNMENTS!=() or
        m.ACTUAL_PUBLIC_SERVICE_ADMISSION!=()):
        return None
    state={"closure_unverified":"unknown","posted_closure_sample":"reported_fixture_closure",
           "outside_posted_window":"outside_reference_window","weather_access_unverified":"unknown",
           "weather_hold_sample":"weather_hold","counter_access_unverified":"unknown",
           "no_fixture_assignment":"unknown","primary_assignment_missing":"unknown",
           "fixture_staff_unconfirmed":"unknown","fixture_primary_absence_unverified":"unknown",
           "neutral_text_sample":"source_ready_reference_only"}.get(r.status)
    closure={"none":"no_fixture_notice_not_live","posted":"reported_fixture_closure","unknown":"unknown"}.get(a.closure)
    return Row("help",state,closure) if state is not None and closure is not None else None


def arbitrate(suite,now,submissions):
    """Display classification only from a coherent batch; a malformed batch is blank."""
    if (not _complete(suite,ExactSources) or suite._key is not _PACK or not _scope(now) or
        type(submissions) is not tuple or len(submissions)!=len(PINS)):
        return Decision("hold_invalid_or_unbound_batch")
    by_kind={}
    for q in submissions:
        if not _complete(q,Submission) or q.scope is not now or type(q.kind) is not str or q.kind not in PINS or q.kind in by_kind:
            return Decision("hold_invalid_or_unbound_batch")
        by_kind[q.kind]=q
    for kind,p in PINS.items():
        q=by_kind[kind]
        if not all(_same(x,y) for x,y in ((q.site,p.site),(q.village,p.village),(q.commit,p.commit),
                                        (q.manifest,p.manifest),(q.peer,p.peer))):
            return Decision("hold_site_or_provenance_mismatch")
    for kind in PINS:
        q=by_kind[kind]
        for carrier,phase in ((q.initial,"initial"),(q.terminal,"terminal")):
            if not _complete(carrier,Capture) or carrier.scope is not now or not _same(carrier.phase,phase):
                return Decision("hold_cross_capture_scope_or_shape_mismatch")
    # Complete preflight precedes any local evaluation. A wrong site token
    # cannot be hidden by otherwise plausible downstream fields.
    school,clinic,help_job=(by_kind[k] for k in PINS)
    first,last=school.initial.source_capture,school.terminal.source_capture
    cfirst,clast=clinic.initial.source_capture,clinic.terminal.source_capture
    hfirst,hlast=help_job.initial.source_capture,help_job.terminal.source_capture
    if not (_school_capture(suite._school,now,PINS["school"],first,last) and
            _clinical_capture(suite._clinic,now,PINS["clinic"],cfirst,clast) and
            _help_capture(suite._help,now,PINS["help"],hfirst,hlast)):
        return Decision("hold_cross_capture_scope_or_shape_mismatch")
    rows=(_school(suite,now,first,last),_clinic(suite,now,cfirst,clast),_help(suite,hfirst,hlast))
    if any(r is None for r in rows):
        return Decision("hold_invalid_conflicting_or_changed_source_fixture")
    return Decision("detached_labels_only",now,rows)
