#!/usr/bin/env python3
"""Detached OROM v1.1: public help and separately proved relief coverage fixture."""
from math import isfinite
from typing import NamedTuple, TypeAlias

Point: TypeAlias = tuple[float, float, float]
Span: TypeAlias = tuple[int, int]
STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
SITE_PLAN = "e4ffccb08298bc3876ef2b16abf49b82b1b350cb82d9b1487897c05eeef9ff08"
SITE = "lr106_yoqand_public_help_candidate"
VILLAGE = "sarband"
NAME_TG = "Нуқтаи ёрии деҳа"
ROOT: Point = (18., 6.5, 190.)
ENTRANCE: Point = (15.65, 6.56, 190.)
COUNTER: Point = (18.86, 6.56, 190.51)
LOOP: Point = (6., 6.5, 190.)
SHOULDER: Point = (10.499523798725349, 6.5, 190.)
TOE: Point = (13.35, 6.5, 190.)
APPROACH: tuple[Point, ...] = (LOOP, SHOULDER, TOE, (14.85, 6.56, 190.), ENTRANCE,
                              (17.72, 6.56, 190.), (18.86, 6.56, 190.40), COUNTER)
OPEN = (480, 1080)
FRAMES = 2**31-1
FIXTURE = "lr118_fictional_help_desk_only"
SAMPLE_SCENE = "source-room-counter-projection-v1.1"
VISITOR = "fixture_help_visitor"
PRIMARY = "fixture_help_primary"
RESERVE = "fixture_help_substitute"
ACTUAL_STAFF_ASSIGNMENTS: tuple[()] = ()
ACTUAL_SUBSTITUTE_ASSIGNMENTS: tuple[()] = ()
ACTUAL_PUBLIC_SERVICE_ADMISSION: tuple[()] = ()
WORLD_HOLD = "HOLD_DETACHED_NO_ASSIGNED_STAFF_NO_NATIVE_OR_CONTINUE_ADMISSION"


class Stamp(NamedTuple):
    build: str
    plan: str
    site: str
    village: str
    scope: str
    room: str
    day: int
    frame: int


class Weather(NamedTuple):
    rain: float
    wind: float
    fog: float
    approaching: bool
    ground: str


class Access(NamedTuple):
    visitor: str
    travel: str
    route: tuple[Point, ...]
    stance: Point
    door: str
    visibility: str


class Duty(NamedTuple):
    worker: str
    site: str
    village: str
    day: int
    role: str
    age: int
    shift: Span
    pause: Span | None
    presence: str
    travel: str
    covers: str | None


class Absence(NamedTuple):
    stamp: Stamp
    minute: int
    worker: str
    relief: str
    claim: str
    source: str
    position_scope: str


class Observation(NamedTuple):
    stamp: Stamp
    minute: int
    closure: str
    weather: Weather
    access: Access
    duties: tuple[Duty, ...]
    primary_absence: Absence | None = None


class Request(NamedTuple):
    intent: str
    option: str


class Result(NamedTuple):
    world_status: str
    status: str
    notice_tg: str
    route_sample: tuple[Point, ...]
    duty_sample: str
    actual_effects: tuple[()]


def _result(status: str, notice: str = "", path: tuple[Point, ...] = (),
            duty: str = "") -> Result:
    return Result(WORLD_HOLD, status, notice, path, duty, ())


def _key(x: object, allowed: tuple[str, ...]) -> bool:
    return type(x) is str and x in allowed


def _int(x: object, low: int, high: int) -> bool:
    return type(x) is int and low <= x <= high


def _number(x: object, low: float, high: float) -> bool:
    return type(x) in (int, float) and low <= x <= high and isfinite(x)


def _span(x: object, outer: Span) -> bool:
    return (type(x) is tuple and len(x) == 2 and
            all(_int(v, outer[0], outer[1]) for v in x) and x[0] < x[1])


def _point(x: object) -> bool:
    return (type(x) is tuple and len(x) == 3 and
            all(_number(v, -4096., 4096.) for v in x))


def _stamp(x: object) -> bool:
    return (type(x) is Stamp and _key(x.build, (STOCK,)) and _key(x.plan, (SITE_PLAN,)) and
            _key(x.site, (SITE,)) and _key(x.village, (VILLAGE,)) and _key(x.scope, (FIXTURE,)) and
            _key(x.room, (SAMPLE_SCENE,)) and _int(x.day, 0, 99_999) and _int(x.frame, 1, FRAMES))


def _weather(w: object) -> bool:
    return (type(w) is Weather and all(_number(x, 0., 1.) for x in w[:3]) and
            type(w.approaching) is bool and _key(w.ground, ("dry", "wet", "unknown")))


def _access(x: object) -> bool:
    return (type(x) is Access and _key(x.visitor, (VISITOR,)) and
            _key(x.travel, ("clear", "blocked", "unknown")) and type(x.route) is tuple and
            len(x.route) <= len(APPROACH) and all(_point(p) for p in x.route) and
            _point(x.stance) and _key(x.door, ("centered", "jamb", "unknown")) and
            _key(x.visibility, ("chest_and_eye_clear", "occluded", "unknown")))


def _duty(d: object, day: int) -> bool:
    if (type(d) is not Duty or not _key(d.worker, (PRIMARY, RESERVE)) or
        not _key(d.site, (SITE,)) or not _key(d.village, (VILLAGE,)) or
        not _int(d.day, day, day) or not _key(d.role, ("primary", "substitute")) or
        not _int(d.age, 18, 120) or not _span(d.shift, OPEN) or
        (d.pause is not None and not _span(d.pause, d.shift)) or
        not _key(d.presence, ("at_desk", "away", "en_route", "unknown")) or
        not _key(d.travel, ("local_walk_proved_in_fixture", "blocked", "unknown"))):
        return False
    if d.worker == PRIMARY:
        return d.role == "primary" and d.covers is None
    return d.role == "substitute" and _key(d.covers, (PRIMARY,))


def _absence(a: object, s: Stamp, t: int) -> bool:
    return a is None or (type(a) is Absence and a.stamp is s and _int(a.minute, t, t) and
                         _key(a.worker, (PRIMARY,)) and _key(a.relief, (RESERVE,)) and
                         _key(a.claim, ("away", "en_route")) and
                         _key(a.source, ("independent_presence_fixture",)) and
                         _key(a.position_scope, ("not_at_public_counter_in_fixture",)))


def _snapshot(x: object) -> bool:
    return (type(x) is Observation and _stamp(x.stamp) and
            _int(x.minute, 0, 1439) and _key(x.closure, ("none", "posted", "unknown")) and
            _weather(x.weather) and _access(x.access) and type(x.duties) is tuple and
            len(x.duties) <= 2 and all(_duty(x1, x.stamp.day) for x1 in x.duties) and
            _absence(x.primary_absence, x.stamp, x.minute))


def _intent(x: object) -> bool:
    if type(x) is not Request:
        return False
    if _key(x.intent, ("lost_item",)):
        return _key(x.option, ("bag", "keys", "other"))
    if _key(x.intent, ("wayfinding",)):
        return _key(x.option, ("loop", "tea", "shore"))
    if _key(x.intent, ("public_help",)):
        return _key(x.option, ("blocked", "lost"))
    return False


def _in(t: int, span: Span) -> bool:
    return span[0] <= t < span[1]


def _ready(d: Duty, t: int) -> bool:
    return (_in(t, d.shift) and (d.pause is None or not _in(t, d.pause)) and
            d.presence == "at_desk" and d.travel == "local_walk_proved_in_fixture")


def _staff(rows: tuple[Duty, ...], t: int, absence: Absence | None) -> tuple[str, str]:
    if not rows:
        return ("no_fixture_assignment", "")
    if len(rows) == 2 and rows[0].worker == rows[1].worker:
        return ("conflicting_fixture_assignment", "")
    primary = next((d for d in rows if d.worker == PRIMARY), None)
    reserve = next((d for d in rows if d.worker == RESERVE), None)
    if primary is None:
        return ("primary_assignment_missing", "")

    # Occupancy is independent from shift, break, travel and proposed relief
    # window. A schedule cannot erase a contradictory current desk claim.
    if ((reserve is not None and primary.presence == reserve.presence == "at_desk") or
        (absence is not None and primary.presence != absence.claim)):
        return ("conflicting_fixture_assignment", "")
    if _ready(primary, t):
        return ("fixture_assigned", "primary")
    if reserve is None or not _ready(reserve, t):
        return ("fixture_staff_unconfirmed", "")
    # This separately typed, same-stamp, same-minute witness is a synthetic
    # fixture input, not an authentic observation or a real absence receipt.
    # An explicit absence must also have the bounded local-travel projection.
    if (absence is None or primary.presence not in ("away", "en_route") or
        primary.travel != "local_walk_proved_in_fixture"):
        return ("fixture_primary_absence_unverified", "")
    return ("fixture_assigned", "substitute")


def _compare_capture(before: Observation, terminal: Observation) -> bool:
    # At this point every nested object is an exact immutable tuple subtype
    # declared here or a bounded built-in scalar. No protocol hooks run.
    # Duty order is part of the captured payload; changes require another sample.
    return before == terminal


def preview(request: Request, capture: Observation, terminal: Observation) -> Result:
    """Return only staged in-world strings/known segment, never a live authorization.

    The caller supplies complete immutable captures, not live sampling functions.
    A same-stamp change in any scalar, role, path, or closure refuses the original
    answer; this still cannot establish trusted capture provenance.
    """
    if not _intent(request):
        return _result("unsupported_request")
    if not _snapshot(capture) or not _snapshot(terminal):
        return _result("invalid_fixture_capture")
    if not _compare_capture(capture, terminal):
        return _result("fixture_capture_changed")
    if capture.closure == "unknown":
        return _result("closure_unverified")
    if capture.closure == "posted":
        return _result("posted_closure_sample", "Дар ин намуна нуқта муваққатан баста аст.")
    if not _in(capture.minute, OPEN):
        return _result("outside_posted_window", "Соатҳои пешниҳодӣ: 08:00 то 18:00.")
    w, a = capture.weather, capture.access
    if w.ground == "unknown":
        return _result("weather_access_unverified")
    if w.ground != "dry" or w.approaching or w.rain > .08 or w.wind > .73 or w.fog > .55:
        return _result("weather_hold_sample", "Бо ин обу ҳаво гузаргоҳ дар намуна дастрас нест.")
    if (a.travel != "clear" or a.route != APPROACH or a.door != "centered" or
        a.visibility != "chest_and_eye_clear" or
        (a.stance[0]-COUNTER[0])**2 + (a.stance[2]-COUNTER[2])**2 > .20**2 or
        abs(a.stance[1]-COUNTER[1]) > .06):
        return _result("counter_access_unverified")
    state, duty = _staff(capture.duties, capture.minute, capture.primary_absence)
    if state != "fixture_assigned":
        return _result(state)
    if request.intent == "lost_item":
        if request.option == "keys":
            return _result("neutral_text_sample", "Ҷайб ва ҷойи охирини нишастаро санҷед.", duty=duty)
        if request.option == "bag":
            return _result("neutral_text_sample", "Ҷойи охирини гузоштани халтаро санҷед.", duty=duty)
        return _result("neutral_text_sample", "Ҷойи охирини дидани ашёро санҷед.", duty=duty)
    if request.intent == "public_help":
        if request.option == "blocked":
            return _result("neutral_text_sample", "Аз қисми бастаи роҳ нагузаред. Ба роҳи ошно баргардед.", duty=duty)
        return _result("neutral_text_sample", "Ба нишонаи охирини шинос баргардед.", duty=duty)
    if request.option == "loop":
        return _result("local_segment_sample", "Аз ҳамон даромадгоҳ ба роҳи гирди деҳа баргардед.",
                       tuple(reversed(APPROACH)), duty)
    return _result("beyond_verified_segment", "Масир ба ин макон аз нуқтаи ёрӣ тасдиқ нашудааст.", duty=duty)
