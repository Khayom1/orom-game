"""LR126 detached civic calendar: compare typed fixture claims; cannot run a service."""
from hashlib import sha256
import json
from types import MappingProxyType
from typing import NamedTuple

OWNER="2aed6ee715ea7a3493eea49c9a150a5e0c33dc00"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
ROSTER="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
LIVELIHOOD="a06bb4a6a52df1e4a0a43bb33ad9cd8dc1fbbd9c"
SCHEMA="orom.lr126.detached-civic-day-evidence/1"

class Station(NamedTuple):
    site:str
    village:str
    commit:str
    open_window:tuple[int,int]
    requests:tuple[str,...]
    source_authority_missing:tuple[str,...]

SCHOOL=Station("lr106_debland_school","chashmasor","4372390aeeaf60e518c177fb1a784d3e3915adea",(480,930),
    ("board_reference","attendance_evidence","substitution_evidence"),
    ("school_teacher_assignment","teacher_current_presence","student_enrollment","class_or_break_calendar",
     "actual_entry_and_room_capacity","accepted_substitute_assignment"))
CLINIC=Station("lr106_chikal_suman_east_candidate","bogiston","76250215ba14d6366e1dc4acd991c27d796c0562",(480,1020),
    ("reception_evidence","exam_room_evidence","referral_reference"),
    ("clinic_reception_assignment","reception_current_presence","clinic_examination_assignment",
     "mapped_examination_room","current_path_and_crossing_approval","mapped_receiving_service"))
CIVIC=Station("lr106_yoqand_public_help_candidate","sarband","1b85a8ad52a42084fe572db6d10177b890b8e184",(480,1080),
    ("directions_reference","lost_property_reference","relief_evidence"),
    ("civic_counter_assignment","current_primary_at_counter","current_counter_access",
     "confirmed_nonconflicting_primary_absence","independently_assigned_relief"))
STATIONS=MappingProxyType({x.site:x for x in (SCHOOL,CLINIC,CIVIC)})
EFFECTS=MappingProxyType(dict.fromkeys(("native_open","native_appointment","actual_teacher_or_student_attendance",
    "staff_assignment","relief_dispatch","care_or_treatment","civic_contact_or_case","movement",
    "referred_or_dispatched","actual_property_record","persistence"),False))
GRADES=("not_reported","reported_absent","matched_fixture_only","contradictory")
NOAUTH=("declared_station_not_mounted_or_admitted","no_current_producer_or_service_authority",
        "same_game_day_role_status_not_authenticated","livelihood_catalog_reference_is_not_shift_or_permit")

class SliceKey(NamedTuple):
    owner:str
    stock:str
    roster:str
    livelihood:str
    scope:str
    station:str
    request:str
    epoch:int
    day:int
    minute:int
    ordinal:int

class Proof(NamedTuple):
    key:SliceKey
    station:str
    commit:str
    item:str
    grade:str

class Relief(NamedTuple):
    key:SliceKey
    primary_shift:str
    primary_spot:str
    relief_spot:str
    separate_absence_spot:str|None
    separately_sampled:bool

class Capture(NamedTuple):
    key:SliceKey
    phase:str
    station:str
    prior_commit:str
    closed:str
    weather:str
    access:str
    proofs:tuple[Proof,...]
    relief:Relief|None

class Decision(NamedTuple):
    status:str
    station:str|None
    published_reference_window:tuple[int,int]|None
    within_reference_window:bool|None
    operating_availability:str
    blockers:tuple[str,...]
    missing_live_evidence:tuple[str,...]
    matched_fixture_only:tuple[str,...]
    relief_sample:str|None
    same_fixture_receipt:str|None

    def as_record(self):
        return dict(self._asdict(),effects=dict(EFFECTS))


def _in(t,a,b):return type(t) is int and a<=t<=b
def _term(t,options):return type(t) is str and t in options


def _valid_key(k):
    return (type(k) is SliceKey and all(type(v) is str for v in k[:7]) and
            k[:5]==(OWNER,STOCK,ROSTER,LIVELIHOOD,SCHEMA) and k.station in STATIONS and
            k.request in STATIONS[k.station].requests and _in(k.epoch,1,10**9) and
            _in(k.day,0,99999) and _in(k.minute,0,1439) and _in(k.ordinal,1,10**9))


def _valid(o,phase):
    if type(o) is not Capture or not _valid_key(o.key) or not _term(o.phase,(phase,)):
        return False
    k=o.key; s=STATIONS[k.station]
    if (not _term(o.station,(k.station,)) or not _term(o.prior_commit,(s.commit,)) or
        not _term(o.closed,("fixture_pause","not_reported","no_fixture_pause")) or
        not _term(o.weather,("blocked","unknown","matched_dry_fixture")) or
        not _term(o.access,("blocked","unknown","matched_local_fixture")) or
        type(o.proofs) is not tuple or len(o.proofs)>len(s.source_authority_missing)):
        return False
    if not all(type(p) is Proof and p.key is k and _term(p.station,(k.station,)) and _term(p.commit,(s.commit,)) and
        _term(p.item,s.source_authority_missing) and _term(p.grade,GRADES) for p in o.proofs):
        return False
    if len({p.item for p in o.proofs})!=len(o.proofs):return False
    r=o.relief
    return (r is None or (s==CIVIC and k.request=="relief_evidence" and type(r) is Relief and r.key is k and
        _term(r.primary_shift,("on_shift","break","off_shift","unknown")) and
        _term(r.primary_spot,("at_counter","away","en_route","unknown")) and
        _term(r.relief_spot,("at_counter","away","en_route","unknown")) and type(r.separately_sampled) is bool and
        (r.separate_absence_spot is None or _term(r.separate_absence_spot,("away","en_route")))))


def _desk(r):
    if r is None:return "no_relief_presence_fixture"
    if ((r.primary_spot==r.relief_spot=="at_counter") or
            (r.separate_absence_spot is not None and r.separate_absence_spot!=r.primary_spot)):
        return "conflicting_current_counter_presence"
    if r.relief_spot!="at_counter":
        return "no_current_relief_counter_sample"
    if (r.primary_shift not in ("break","off_shift") or not r.separately_sampled or
        r.primary_spot not in ("away","en_route") or r.primary_spot!=r.separate_absence_spot):
        return "separate_matching_primary_absence_unverified"
    return "compatible_relief_fixture_only_no_staff_assignment"


def _blank(reason):
    return Decision(reason,None,None,None,"not_available",(),(),(),None,None)


def evaluate(initial:Capture,terminal:Capture) -> Decision:
    """No callbacks, source action, native authority, inferred closure removals or writes."""
    if not _valid(initial,"initial") or not _valid(terminal,"terminal"):
        return _blank("invalid_or_misbound_civic_observation")
    if initial.key is not terminal.key or initial[2:]!=terminal[2:]:
        return _blank("terminal_civic_evidence_changed")
    k=terminal.key; s=STATIONS[k.station]
    schedule=s.open_window[0]<=k.minute<s.open_window[1]
    claims={p.item:p.grade for p in terminal.proofs}
    relief=_desk(terminal.relief) if s==CIVIC and k.request=="relief_evidence" else None
    blockers=[]
    if terminal.closed=="fixture_pause":blockers.append("explicit_fixture_closure")
    if not schedule:blockers.append("out_of_detached_reference_window")
    if terminal.closed=="not_reported":blockers.append("closure_state_unknown")
    if terminal.weather!="matched_dry_fixture":blockers.append("weather_"+terminal.weather)
    if terminal.access!="matched_local_fixture":blockers.append("local_access_"+terminal.access)
    if any(v=="contradictory" for v in claims.values()):blockers.append("conflicting_role_or_presence_report")
    if relief and relief!="compatible_relief_fixture_only_no_staff_assignment":blockers.append(relief)
    blockers.extend(NOAUTH)
    # The entire input is a bounded validated tuple. A reporting fingerprint
    # is useful for repeatability; it cannot authorize or authenticate a read.
    digest=sha256(json.dumps(terminal,separators=(",",":"),allow_nan=False).encode()).hexdigest()
    matched=tuple(item for item in s.source_authority_missing if claims.get(item)=="matched_fixture_only")
    only_reference=not any(x not in NOAUTH for x in blockers)
    return Decision("within_window_but_no_actual_authority" if only_reference else "maintain_closed_or_unknown",
                    s.site,s.open_window,schedule,"not_available",tuple(blockers),
                    s.source_authority_missing,matched,relief,digest)
