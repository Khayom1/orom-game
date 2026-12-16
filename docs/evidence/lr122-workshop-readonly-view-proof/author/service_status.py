"""LR-122/J2 detached read-only workshop status: inert values in, view out."""
from typing import NamedTuple

SITE="chashmasor"
SERVICE="chashmasor_workshop_inquiry"
ROUTE="workshop_status_read_only"
GENERIC="stock_generic_status"
V1="j2_workshop_source_only"
V11="j2_workshop_symbolic_geometry"
REDACTED="j4_redacted_j2_source_fixture"
DIAGNOSTIC="j3_mock_diagnostic_read_only"
V1_SCHEMA="orom.lr119.workshop-availability-source-only/1"
V11_SCHEMA="orom.lr119.workshop-symbolic-geometry/2"
ROUTE_KEYS=frozenset(("site_id","service_id","route_id","fixture_epoch"))
SIGNAL_KEYS=ROUTE_KEYS|{"origin","row"}
DIAG_KEYS=ROUTE_KEYS|{"origin","visible"}
STOCK_KEYS=frozenset(("site_id","kind","scheduled","staff_present","open","reason"))
TEXT_KEYS=frozenset(("schema","scope","site_id","service_id","status","reason","mechanic_state","access_state"))
NO_GRANTS=frozenset(("live_availability_verified","price_or_quote_available","appointment_authorized",
                     "repair_authorized","payment_authorized"))
INERT_KEYS=TEXT_KEYS|NO_GRANTS|{"closing_exclusive","scheduled"}
EXTRA_FALSE=frozenset(("stock_generic_service_open_is_repair_proof","appointment_booked","repair_started",
                      "placement_authorized","vehicle_mutation_authorized","body_or_save_mutation_authorized",
                      "future_reuse_authorized"))
FULL_KEYS=INERT_KEYS|EXTRA_FALSE|{"hours_in_game_minutes","mechanic_id","tea_host_id","tea_host_state","weather_shelter_hold"}
V11_FALSE=frozenset(("pair_agreement_proves_freshness","handoff_ready","native_architecture_clearance_verified",
                    "native_support_verified","native_los_verified"))
V11_HOLDS=dict(producer_authority="HOLD_NO_INDEPENDENT_PRODUCER",
                source_authority="HOLD_NO_LIVE_SOURCE_ATTESTATION",freshness="HOLD_NO_OBSERVED_EPOCH")
V11_KEYS=FULL_KEYS|V11_FALSE|V11_HOLDS.keys()
NO_MECHANIC=frozenset(("on_break","travelling_to_work","not_at_assigned_work","outside_work_anchor"))
DISPLAY={
    "unknown":("hours_unknown","CLOSED","Вазъи хизмат тасдиқ нашудааст."),
    "stale_fixture":("authority_stale","CLOSED","Намуна ба дархости ҷорӣ тааллуқ надорад."),
    "closed":("closed","CLOSED","Дар ҷадвали намунавӣ устохона баста аст."),
    "no_mechanic":("no_staff","UNSTAFFED","Дар намуна ҳузури усто тасдиқ нашудааст."),
    "tea_only":("no_staff","UNSTAFFED","Дар намуна танҳо мизбони чойхона ҳозир аст, на усто."),
    "generic_staff_only":("staff_unknown","CLOSED","Нишонаи умумии корманд ҳузури усторо тасдиқ намекунад."),
    "staffed_source_only":("staff_unknown","CLOSED","Ҷойи кори усто танҳо дар намуна нишон дода шудааст."),
    "symbolic_geometry_only":("staff_unknown","CLOSED","Ҷойгиршавӣ танҳо дар санҷиши манбаъ нишон дода шудааст."),
}

class View(NamedTuple):
    observed_code: str
    c_status_hint: str
    service_admission: str
    operator_message_tg: str
    diagnosis_visible: bool
    source_only: bool = True
    inquiry_enabled: bool = False
    booking_enabled: bool = False
    appointment_enabled: bool = False
    proven_staff: bool = False
    quote_enabled: bool = False
    start_enabled: bool = False
    payment_enabled: bool = False
    save_enabled: bool = False
    live_available: bool = False
    live_freshness_verified: bool = False
    handoff_ready: bool = False
    diagnosis_is_action: bool = False

def _view(code,diagnosis=False):
    return View(code,*DISPLAY[code],diagnosis)

def _row(value,keys):
    return (type(value) is dict and len(value)==len(keys)
            and all(type(k) is str and k in keys for k in value))

def _is_text(value,expected):
    return type(value) is str and value==expected

def _token(value):
    return type(value) is str and 0<len(value)<=96 and value.isascii()

def _epoch(value):
    return type(value) is int and 0<=value<=10**9

def _workshop_route(q):
    return (_is_text(q["site_id"],SITE) and _is_text(q["service_id"],SERVICE)
            and _is_text(q["route_id"],ROUTE) and _epoch(q["fixture_epoch"]))

def _stock(s):
    if not _row(s,STOCK_KEYS) or not _is_text(s["site_id"],SITE) or not _is_text(s["kind"],"workshop"):
        return "unknown"
    if not all(type(s[k]) is bool for k in ("scheduled","staff_present","open")) or not _token(s["reason"]):
        return "unknown"
    if s["open"]!=(s["scheduled"] and s["staff_present"]):
        return "unknown"
    if not s["scheduled"] and s["reason"]=="closed_hours":return "closed"
    if s["scheduled"] and not s["staff_present"] and s["reason"]=="staff_away":return "no_mechanic"
    if s["open"] and s["reason"]=="ready":return "generic_staff_only"
    return "unknown"

def _evidence(s,origin):
    keys={V1:FULL_KEYS,V11:V11_KEYS,REDACTED:INERT_KEYS}[origin]
    if not _row(s,keys) or not all(_token(s[k]) for k in TEXT_KEYS):
        return "unknown"
    if (s["schema"]!=(V11_SCHEMA if origin==V11 else V1_SCHEMA) or s["scope"]!="source_only_synthetic"
            or s["site_id"]!=SITE or s["service_id"]!=SERVICE or s["closing_exclusive"] is not True):
        return "unknown"
    if not all(s[k] is False for k in NO_GRANTS):
        return "unknown"
    if origin!=REDACTED:
        if not all(s[k] is False for k in EXTRA_FALSE):
            return "unknown"
        hours=s["hours_in_game_minutes"]
        if (type(hours) is not list or len(hours)!=2 or not all(type(x) is int for x in hours)
                or hours!=[540,1050] or not _is_text(s["mechanic_id"],"cha_somon")
                or not _is_text(s["tea_host_id"],"cha_nigina") or not _token(s["tea_host_state"])):
            return "unknown"
    if origin==V11:
        if not (all(s[k] is False for k in V11_FALSE) and all(_is_text(s[k],v) for k,v in V11_HOLDS.items())):
            return "unknown"
    status,reason,worker,access,schedule=(s[k] for k in ("status","reason","mechanic_state","access_state","scheduled"))
    if status=="held" and reason=="stale_or_changed_snapshot":
        if origin==REDACTED:
            return "stale_fixture" if type(schedule) is bool else "unknown"
        if (schedule is None and s["weather_shelter_hold"] is None and
                all(s[k]=="unknown" for k in ("mechanic_state","tea_host_state","access_state"))):
            return "stale_fixture"
        return "unknown"
    if type(schedule) is not bool or (origin!=REDACTED and type(s["weather_shelter_hold"]) is not bool):
        return "unknown"
    if not schedule:
        return "closed" if status=="held" and reason=="closed_hours" else "unknown"
    if origin!=REDACTED and s["weather_shelter_hold"]:
        return "unknown"
    if status=="held":
        if reason=="tea_host_only_not_mechanic" and worker=="on_break":
            if origin!=REDACTED and s["tea_host_state"]!="at_assigned_work_anchor":return "unknown"
            return "tea_only"
        return "no_mechanic" if worker in NO_MECHANIC and reason==worker else "unknown"
    if worker!="at_assigned_work_anchor":return "unknown"
    if origin==V11:
        return ("symbolic_geometry_only" if (status,reason,access)==
                ("symbolic_inquiry_geometry_only","current_symbolic_workshop_geometry_only","symbolic_counter_line") else "unknown")
    return ("staffed_source_only" if (status,reason,access)==
            ("synthetic_inquiry_candidate_only","current_synthetic_workshop_inquiry_candidate","counter_access_in_fixture") else "unknown")

def project(request,signal=None,diagnostic=None):
    """These are fixture identities/labels, never producer grants or freshness proof."""
    if not _row(request,ROUTE_KEYS) or not _workshop_route(request):
        return _view("unknown")
    epoch=request["fixture_epoch"]
    diagnosis=(_row(diagnostic,DIAG_KEYS) and _workshop_route(diagnostic) and
               _is_text(diagnostic["origin"],DIAGNOSTIC) and diagnostic["fixture_epoch"]==epoch and
               diagnostic["visible"] is True)
    if not _row(signal,SIGNAL_KEYS) or not _workshop_route(signal):
        return _view("unknown",diagnosis)
    origin=signal["origin"]
    if not _token(origin) or origin not in (GENERIC,V1,V11,REDACTED):
        return _view("unknown",diagnosis)
    if signal["fixture_epoch"]!=epoch:
        return _view("stale_fixture",diagnosis)
    if origin==GENERIC:
        return _view(_stock(signal["row"]),diagnosis)
    return _view(_evidence(signal["row"],origin),diagnosis)

