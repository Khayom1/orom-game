"""Inert LR-118 household, acquaintance, and familiar-place advice for fictional data.

No callback, file, time, scene, network, persistence, mutation, or authority.
The typed observation classes below represent hypothetical fixture facts only.
"""
from dataclasses import dataclass
import math
import re
from types import MappingProxyType
from typing import Mapping

OWNER = "581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
OWNER_BLOB = "07055a69bb9c6cb1a373de87093db454b3e4b159"
STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
STOCK_TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER = "a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
PROJECTION = "orom.lr118.household-scope-projection/1"
RESULT = "orom.lr118.household-scope-advice/1"
SITES = ("sarband", "bogiston", "chashmasor")  # Exact source identifiers only.
EFFECTS = MappingProxyType(dict.fromkeys(("native_executed", "may_activate", "may_enter",
    "may_move", "may_reserve", "may_sleep", "may_greet", "may_visit", "may_mutate",
    "may_transfer_property", "may_persist", "may_share_map", "may_emit_audio_or_ui"), False))
# Policy caps, not inferred stock schedule or wall-clock. The input unit is a
# caller's hypothetical logical second; a valid mode never reads elapsed time.
TTL = 1800
MAX_CONTACTS = MAX_PLACES = 8
MAX_TICK = 2**31 - 1
MAX_GREETING_M = 2.8  # #90 rural/village action_available use a strict bound.
INTRODUCTIONS = MappingProxyType({"introduced": "acquaintance",
    "neighbor_introduction": "known_neighbor", "coworker_introduction": "known_coworker",
    "self_reported_relative": "reported_relative"})
HISTORICAL = MappingProxyType({"bog_infill_01": "household_p021",
    "bog_infill_02": "household_p022", "bog_infill_03": "household_p023"})
P023 = ("p023_n01", "p023_n02", "p023_n03")
_VALID_ID = re.compile(r"[a-z][a-z0-9_]{0,63}", re.ASCII)
_FIXTURE = re.compile(r"fixture_[a-z0-9_]{1,32}", re.ASCII)
_CATALOG_SEAL = object()


def is_id(value):
    return type(value) is str and _VALID_ID.fullmatch(value) is not None


def one_of(value, choices):
    return type(value) is str and value in choices


def whole(value, low=0, high=MAX_TICK):
    return type(value) is int and low <= value <= high


def boolean(value):
    return type(value) is bool


@dataclass(frozen=True, slots=True)
class Resident:
    site: str
    household: str
    age: int
    stage: str
    roster_home: str | None


@dataclass(frozen=True, slots=True)
class StockHome:
    site: str
    household: str
    bed: str
    room_index: int  # local index of a documented room; never an invented scene ID.


@dataclass(frozen=True, slots=True, init=False)
class Catalog:
    seal: object
    residents: Mapping[str, Resident]
    directed_roles: Mapping[tuple[str, str], tuple[str, ...]]
    stock_homes: Mapping[str, StockHome]  # key: exact stable resident ID
    public_places: Mapping[str, str]      # key: exact stock outdoor tea-yard ID
    common_rooms: Mapping[str, tuple[str, str]]  # exact sofa anchor -> (site, own home)

    def __init__(self, construction_key, residents, directed_roles, stock_homes, public_places, common_rooms):
        if construction_key is not _CATALOG_SEAL:
            raise TypeError("catalog requires exact-source compilation")
        for key, value in (("seal", construction_key), ("residents", residents),
                           ("directed_roles", directed_roles), ("stock_homes", stock_homes),
                           ("public_places", public_places), ("common_rooms", common_rooms)):
            object.__setattr__(self, key, value)


@dataclass(frozen=True, slots=True)
class Moment:
    # All evidence is bound to one hypothetical scene; separate Moment objects
    # may have the same value, but only the current object can witness now.
    fixture: str
    epoch: int
    second: int
    site: str


@dataclass(frozen=True, slots=True)
class Contact:
    moment: Moment
    observer: str
    other: str
    place: str
    distance_m: int | float
    visible: bool
    calm: bool
    awake: bool
    seen_together: bool
    invitation_to_meet_here: bool = False
    introduction: str | None = None
    same_common_room: bool = False


@dataclass(frozen=True, slots=True)
class SeenPlace:
    moment: Moment
    observer: str
    place: str
    physically_seen: bool


@dataclass(frozen=True, slots=True)
class OwnAccess:
    moment: Moment
    observer: str
    home: str
    reachable: bool
    unlocked_access_observed: bool
    bed: str | None = None
    room_index: int | None = None
    bed_state: str = "unknown"
    room_access_observed: bool = False


@dataclass(frozen=True, slots=True)
class Memory:
    contacts: tuple[Contact, ...] = ()
    places: tuple[SeenPlace, ...] = ()


@dataclass(frozen=True, slots=True)
class Frame:
    moment: Moment
    memory: Memory = Memory()
    contact: Contact | None = None
    seen: SeenPlace | None = None
    access: OwnAccess | None = None
    other_access: OwnAccess | None = None


@dataclass(frozen=True, slots=True)
class Request:
    action: str  # recognize, greet, visit, familiar_place, return_home, rest
    actor: str
    other: str | None = None
    place: str | None = None


@dataclass(frozen=True, slots=True)
class Needs:
    actor: str
    tired: bool
    shelter_now: bool
    social_interest: bool


@dataclass(frozen=True, slots=True)
class Advice:
    status: str
    reason: str
    roles_of_other: tuple[str, ...] = ()
    acquaintance: str | None = None
    place: str | None = None
    room_index: int | None = None

    def as_record(self):
        # This is an evidence diagnostic, not a save, NPC utterance or route.
        return {"schema": RESULT, "owner": OWNER, "status": self.status,
                "reason": self.reason, "roles_of_other": list(self.roles_of_other),
                "acquaintance": self.acquaintance, "place": self.place,
                "room_index": self.room_index, "effects": dict(EFFECTS)}


@dataclass(frozen=True, slots=True)
class RecallResult:
    memory: Memory
    reason: str


def _catalog(value):
    return type(value) is Catalog and value.seal is _CATALOG_SEAL


def _moment(value):
    return (type(value) is Moment and type(value.fixture) is str
            and _FIXTURE.fullmatch(value.fixture) is not None and whole(value.epoch, 1)
            and whole(value.second) and one_of(value.site, SITES))


def _actual_resident(catalog, actor):
    return is_id(actor) and actor in catalog.stock_homes


def _public(catalog, moment, place):
    return is_id(place) and catalog.public_places.get(place) == moment.site


def _2p8(value):
    return (type(value) in (int, float) and 0.0 <= value < MAX_GREETING_M
            and math.isfinite(value))


def _clear_contact(catalog, contact, actor):
    return (type(contact) is Contact and _moment(contact.moment)
            and _actual_resident(catalog, contact.observer) and _actual_resident(catalog, contact.other)
            and contact.observer == actor and contact.observer != contact.other and is_id(contact.place)
            and _2p8(contact.distance_m) and contact.visible is True and contact.calm is True
            and contact.awake is True and contact.seen_together is True
            and boolean(contact.invitation_to_meet_here) and boolean(contact.same_common_room)
            and (contact.introduction is None or one_of(contact.introduction, INTRODUCTIONS)))


def _local_contact(catalog, contact, actor):
    # Only outdoor common locations teach nonfamily encounters. A home sofa
    # never becomes a public place or goes into acquaintance/place memory.
    return (_clear_contact(catalog, contact, actor)
            and _public(catalog, contact.moment, contact.place))


def _observed_place(catalog, seen, actor):
    return (type(seen) is SeenPlace and _moment(seen.moment)
            and _actual_resident(catalog, seen.observer) and seen.observer == actor
            and seen.physically_seen is True
            and _public(catalog, seen.moment, seen.place))


def _same_scope(earlier, now):
    return earlier.fixture == now.fixture and earlier.epoch == now.epoch


def _fresh(earlier, now):
    return (_same_scope(earlier, now) and earlier.site == now.site
            and 0 <= now.second - earlier.second < TTL)


def _intro(catalog, row):
    kind = row.introduction
    if kind is None:
        return None
    if kind == "neighbor_introduction":
        a, b = catalog.residents[row.observer], catalog.residents[row.other]
        # Shared site alone proves nothing; typed explicit intro is still needed.
        if a.site != b.site or a.site != row.moment.site or a.household == b.household:
            return None
    # "self_reported_relative" is just a remembered report. Only the roster
    # contributes kinship, regardless of how many reports a frame contains.
    return INTRODUCTIONS[kind]


def _memory(catalog, memory, actor, now):
    if (type(memory) is not Memory or type(memory.contacts) is not tuple
            or type(memory.places) is not tuple or len(memory.contacts) > MAX_CONTACTS
            or len(memory.places) > MAX_PLACES):
        return False
    known_targets, known_places = set(), set()
    for row in memory.contacts:
        if (not _local_contact(catalog, row, actor) or _intro(catalog, row) is None
                or row.other in known_targets
                or (_same_scope(row.moment, now) and row.moment.second > now.second)):
            return False
        known_targets.add(row.other)
    for row in memory.places:
        if (not _observed_place(catalog, row, actor) or row.place in known_places
                or (_same_scope(row.moment, now) and row.moment.second > now.second)):
            return False
        known_places.add(row.place)
    return True


def _frame(catalog, value, actor):
    return type(value) is Frame and _moment(value.moment) and _memory(catalog, value.memory, actor, value.moment)


def _current_contact(catalog, frame, actor, other, place):
    c = frame.contact
    return (_local_contact(catalog, c, actor) and c.moment is frame.moment
            and c.other == other and c.place == place)


def _know_acquaintance(catalog, frame, actor, other):
    c = frame.contact
    if (_local_contact(catalog, c, actor) and c.moment is frame.moment and c.other == other
            and (kind := _intro(catalog, c)) is not None):
        return kind
    return next((_intro(catalog, row) for row in frame.memory.contacts
                 if row.other == other and _fresh(row.moment, frame.moment)), None)


def _known_place(catalog, frame, actor, place):
    s = frame.seen
    c = frame.contact
    return ((_observed_place(catalog, s, actor) and s.moment is frame.moment and s.place == place)
            or (_local_contact(catalog, c, actor) and c.moment is frame.moment and c.place == place)
            or any(row.place == place and _fresh(row.moment, frame.moment)
                   for row in frame.memory.places)
            or any(row.place == place and _fresh(row.moment, frame.moment)
                   for row in frame.memory.contacts))


def remember(catalog, actor, frame):
    """Return at most eight contacts and places each, without updating any state."""
    if not _catalog(catalog) or not _actual_resident(catalog, actor) or not _frame(catalog, frame, actor):
        return RecallResult(Memory(), "invalid_fixture_memory")
    now = frame.moment
    c, s = frame.contact, frame.seen
    contacts = {row.other: row for row in frame.memory.contacts
                if _same_scope(row.moment, now) and 0 <= now.second - row.moment.second < TTL}
    places = {row.place: row for row in frame.memory.places
              if _same_scope(row.moment, now) and 0 <= now.second - row.moment.second < TTL}
    if _local_contact(catalog, c, actor) and c.moment is now and _intro(catalog, c) is not None:
        contacts[c.other] = c
    if _observed_place(catalog, s, actor) and s.moment is now:
        places[s.place] = s
    def newest(rows, id_key, cap):
        return tuple(sorted(rows.values(), key=lambda e: (-e.moment.second, id_key(e)))[:cap])
    return RecallResult(Memory(newest(contacts, lambda e: e.other, MAX_CONTACTS),
                               newest(places, lambda e: e.place, MAX_PLACES)), "fixture_memory_only")


def _own_access(witness, now, actor, home):
    return (type(witness) is OwnAccess and witness.moment is now
            and is_id(witness.observer) and witness.observer == actor
            and is_id(witness.home) and witness.home == home and witness.reachable is True
            and witness.unlocked_access_observed is True)


def _family_greeting(catalog, frame, actor, other, place, roles):
    # A present conversation may be recommended in the *already reached*
    # shared room if both stock residents and both access facts name this home.
    # This is never a guest route, bed permission, or physical visit command.
    common = catalog.common_rooms.get(place)
    if frame is None or common is None or not roles or not _actual_resident(catalog, other):
        return False
    site, home = common
    a, b = catalog.residents[actor], catalog.residents[other]
    c = frame.contact
    return (site == frame.moment.site and a.roster_home == home and b.roster_home == home
            and a.household == b.household and _clear_contact(catalog, c, actor)
            and c.moment is frame.moment and c.other == other and c.place == place
            and c.same_common_room is True and c.introduction is None
            and c.invitation_to_meet_here is False and _own_access(frame.access, frame.moment, actor, home)
            and _own_access(frame.other_access, frame.moment, other, home))


def _private(catalog, action, actor, place, frame):
    # Never "repair" an ID or infer assignment from a matching substring,
    # co-residency, family roles, property labels, a proposed plot or same site.
    if any(place == key or place.startswith(key + "_") for key in HISTORICAL):
        return Advice("hold", "historical_home_not_in_stock")
    stock = catalog.stock_homes.get(actor)
    if stock is None:
        return Advice("hold", "roster_only_no_stock_home_or_bed")
    person = catalog.residents[actor]
    own_home = person.roster_home
    if action == "rest":
        allowed = (stock.bed,)
    elif action == "return_home":
        allowed = (own_home,)
    else:  # own familiar home, yard, or designated bed only
        allowed = (own_home, own_home + "_yard", stock.bed)
    if place not in allowed:
        return Advice("hold", "not_exact_own_assignment")
    if frame is None or frame.moment.site != stock.site:
        return Advice("hold", "current_local_access_unproven")
    access = frame.access
    if not _own_access(access, frame.moment, actor, own_home):
        return Advice("hold", "current_local_access_unproven")
    if place == stock.bed:
        if (not is_id(access.bed) or access.bed != stock.bed or not whole(access.room_index, 1, 2)
                or access.room_index != stock.room_index or access.room_access_observed is not True
                or not one_of(access.bed_state, ("clear", "self"))):
            return Advice("hold", "own_room_or_bed_unavailable")
        return Advice("advice", "own_bed_fixture", place=place, room_index=stock.room_index)
    return Advice("advice", "own_familiar_home_fixture", place=place)


def decide(catalog, request, frame=None):
    """Pure bounded decision; an advice classification is never permission."""
    if (not _catalog(catalog) or type(request) is not Request
            or not one_of(request.action, ("recognize", "greet", "visit", "familiar_place", "return_home", "rest"))
            or not is_id(request.actor) or request.actor not in catalog.residents):
        return Advice("hold", "unknown_request_or_actor")
    action, actor, other, place = request.action, request.actor, request.other, request.place
    social = action in ("recognize", "greet", "visit")
    # An invalid target, extra parameter or alias is not normalized and cannot
    # disclose a reason attached to whatever identity the caller may mean.
    if social:
        if not is_id(other) or other == actor:
            return Advice("hold", "unknown_or_self_target")
    elif other is not None:
        return Advice("hold", "unexpected_target")
    if action == "recognize":
        if place is not None:
            return Advice("hold", "unexpected_place")
        roles = catalog.directed_roles.get((actor, other), ())
        if roles:
            return Advice("source_fact", "documented_direct_relationship", roles_of_other=roles)
    elif not is_id(place):
        return Advice("hold", "unknown_place")
    if frame is not None and not _frame(catalog, frame, actor):
        return Advice("hold", "invalid_fixture_frame")
    if action == "recognize":
        kind = _know_acquaintance(catalog, frame, actor, other) if frame is not None else None
        return Advice("advice", "locally_observed_acquaintance", acquaintance=kind) if kind is not None else Advice("unknown", "no_direct_knowledge")
    if not social:
        if action == "familiar_place" and place in catalog.public_places:
            if (frame is not None and _public(catalog, frame.moment, place)
                    and _known_place(catalog, frame, actor, place)):
                return Advice("advice", "witnessed_public_place_fixture", place=place)
            return Advice("hold", "public_place_not_personally_witnessed")
        return _private(catalog, action, actor, place, frame)
    roles = catalog.directed_roles.get((actor, other), ())
    if action == "visit" and (catalog.residents[actor].age < 18 or
                              (roles and catalog.residents[other].age < 18)):
        # The actor's own age or known direct kin's age can matter. This must
        # not become a world-wide age/roster lookup for an unknown target.
        return Advice("hold", "minor_independent_visit_unproven")
    if not _actual_resident(catalog, actor):
        return Advice("hold", "roster_only_no_stock_contact")
    if place not in catalog.public_places:
        if action == "greet" and _family_greeting(catalog, frame, actor, other, place, roles):
            return Advice("advice", "own_shared_room_greeting_fixture", roles_of_other=roles)
        return Advice("hold", "shared_location_or_current_access_unproved")
    if frame is None or not _current_contact(catalog, frame, actor, other, place):
        return Advice("hold", "current_local_contact_unproven")
    kind = None if roles else _know_acquaintance(catalog, frame, actor, other)
    if action == "greet":
        return Advice("advice", "familiar_public_greeting_fixture" if roles or kind else
                      "generic_public_greeting_fixture", roles_of_other=roles, acquaintance=kind)
    if not (roles or kind in ("known_neighbor", "known_coworker", "acquaintance")):
        return Advice("hold", "public_visit_person_not_verified")
    if not frame.contact.invitation_to_meet_here:
        return Advice("hold", "no_current_public_invitation")
    return Advice("advice", "invited_public_meet_fixture", roles_of_other=roles,
                  acquaintance=kind, place=place)


def choose(catalog, needs, frame):
    """A non-omniscient choice using needs plus one local hypothetical frame.

    Safety/shelter and rest are evaluated before social interest. A blocked own
    destination does not trigger a search through other homes or a remote route.
    """
    if (not _catalog(catalog) or type(needs) is not Needs or not _actual_resident(catalog, needs.actor)
            or not all(boolean(v) for v in (needs.tired, needs.shelter_now, needs.social_interest))
            or not _frame(catalog, frame, needs.actor)):
        return Advice("hold", "invalid_fixture_needs")
    actor = needs.actor
    if needs.shelter_now:
        return decide(catalog, Request("return_home", actor, place=catalog.residents[actor].roster_home), frame)
    if needs.tired:
        return decide(catalog, Request("rest", actor, place=catalog.stock_homes[actor].bed), frame)
    c = frame.contact
    if not needs.social_interest or not _clear_contact(catalog, c, actor) or c.moment is not frame.moment:
        return Advice("hold", "no_local_action_suggested")
    if c.invitation_to_meet_here:
        visit = decide(catalog, Request("visit", actor, c.other, c.place), frame)
        if visit.status == "advice":
            return visit
    return decide(catalog, Request("greet", actor, c.other, c.place), frame)
