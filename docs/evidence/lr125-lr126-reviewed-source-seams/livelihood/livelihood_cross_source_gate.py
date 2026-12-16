"""Detached LR-126 joint compatibility; no runtime adapter or game effects."""
from dataclasses import dataclass, field
import json
from math import ceil, dist, isfinite

import livelihood_evidence as L
import bakery_pilot as B
import garden_routine as G

SCHEMA="orom.lr126.readonly-local-prior-compatibility/1"
PUBLIC_SELECTION="a06bb4a6a52df1e4a0a43bb33ad9cd8dc1fbbd9c"
BAKERY_SHA="8a88febfac43fc1a1f23bcdb35ba8fc2f0bafb6dfece4b14d98ab19d995eb4e0"
GARDEN_SHA="daebe08d676298d135c010d6a5f98f29d87002dfd1957ef9b1027033aad06279"
BEFORE="explicit_before_review"
TERMINAL="explicit_before_return"
BAKERY_ROWS={"bog_rustam":"baker","bog_mavluda":"shopkeeper"}
GARDEN_ROWS={"bog_said":"garden","bog_zebo":"household"}
EFFECTS=("may_work","may_hire_or_change_schedule","may_open_service","may_serve","may_move_or_route",
         "may_enter_or_change_doors","may_assign_land_or_harvest","may_transfer_money_or_inventory",
         "may_modify_stock_profile_or_save","may_activate_native")


@dataclass(frozen=True,slots=True,eq=False)
class Cut:
    """Harness-issued independent scope, NOT derived from two raw clocks.

    The harness designates exact stock source identity and binds two distinct
    typed producer tokens before it assembles a current pair. Neither
    integer clock matching nor this toy object's identity proves real time.
    """
    schema: str
    fixture: str
    actor: str
    site: str
    home: str
    venue: str
    role: str
    minute: int
    local_stamp: L.Stamp
    prior_token: B.Context|G.Stamp


@dataclass(frozen=True,slots=True)
class LocalSample:
    cut: Cut
    phase: str
    observation: L.Snapshot


@dataclass(frozen=True,slots=True)
class GardenSample:
    cut: Cut
    phase: str
    observation: G.Observation


@dataclass(frozen=True,slots=True)
class BakerySample:
    cut: Cut
    phase: str
    context: B.Context
    payload: bytes


@dataclass(frozen=True,slots=True)
class Review:
    status: str
    reason: str
    branch: str|None
    local_reference_under_its_own_rules: bool
    earlier_source_captured: bool
    earlier_source_reason: str|None
    # Never sends a route, coordinates, private anchor or earnings record.
    effect_flags: tuple[()]=field(default=(),init=False)

    def as_record(self):
        return {"schema":SCHEMA,"status":self.status,"reason":self.reason,"branch":self.branch,
                "local_reference_under_its_own_rules":self.local_reference_under_its_own_rules,
                "earlier_source_captured":self.earlier_source_captured,"earlier_source_reason":self.earlier_source_reason,
                "effects":dict.fromkeys(EFFECTS,False)}


def _hold(reason,branch=None,local=False,paired=False,prior=None):
    return Review("hold",reason,branch,local,paired,prior)


def _ok(branch,prior):
    return Review("eligible_for_further_fixture_review","both_detached_current_evidence_streams_align",
                  branch,True,True,prior)


def _token(s):
    return type(s) is str and s.startswith("fixture_") and 9<=len(s)<=44 and L._id(s)


def _same_house(cut,person,source):
    return (type(person) is L.Person and person.basis=="stock_adult" and person.age>=18 and
            person.site==cut.site and person.home==cut.home and person.stock_role==cut.role and
            type(source) is L.Post and source.source_role==cut.role and source.venue==cut.venue)


def _complete(row,kind):
    return type(row) is kind and len(row)==len(kind._fields)


def _has_slots(obj,names):
    return all(hasattr(obj,k) for k in names)


def _complete_local(obs):
    return (_complete(obs,L.Snapshot) and _complete(obs.stamp,L.Stamp) and _complete(obs.conditions,L.Conditions)
            and all(v is None or _complete(v,kind) for v,kind in (
                (obs.qualification,L.Qualification),(obs.arrival,L.Arrival),
                (obs.permission,L.Permission),(obs.supply,L.Supply))))


def _complete_garden(o):
    return (_complete(o,G.Observation) and _complete(o.stamp,G.Stamp) and _complete(o.actor,G.Actor)
            and _complete(o.access,G.Access) and (o.weather is None or _complete(o.weather,G.Weather)))


def _cut(c,cut):
    if (type(c) is not L.Catalog or type(cut) is not Cut or not _has_slots(cut,Cut.__slots__)
            or type(cut.schema) is not str or cut.schema!=SCHEMA
            or not _token(cut.fixture) or not all(L._id(k) for k in (
                cut.actor,cut.site,cut.home,cut.venue,cut.role))
            or not L._whole(cut.minute,0,1439) or not _complete(cut.local_stamp,L.Stamp) or not L._stamp(cut.local_stamp)):
        return None
    ls=cut.local_stamp
    if (ls.actor,ls.venue,ls.role,ls.minute)!=(cut.actor,cut.venue,cut.role,cut.minute):
        return None
    if type(getattr(c,"_Catalog__data",None)) is not tuple:
        return None
    person=c.people.get(cut.actor)
    if (cut.site==B.SITE and cut.venue==B.VENUE and BAKERY_ROWS.get(cut.actor)==cut.role and
            _same_house(cut,person,c.posts.get(cut.actor)) and
            c.posts[cut.actor].qualification_reference==BAKERY_SHA and type(cut.prior_token) is B.Context
            and _has_slots(cut.prior_token,B.CONTEXT_FIELDS) and B.valid_context(cut.prior_token)):
        return ("bakery",c.posts[cut.actor])
    if (cut.site==G.SITE and cut.venue==G.HOME and cut.home==G.HOME and GARDEN_ROWS.get(cut.actor)==cut.role and
            _same_house(cut,person,c.garden.get(cut.actor)) and
            c.garden[cut.actor].qualification_reference==GARDEN_SHA and _complete(cut.prior_token,G.Stamp)
            and G._stamp(cut.prior_token)):
        return ("garden",c.garden[cut.actor])
    return None


def _bookends(cut,before,terminal,kind):
    return (type(before) is kind and type(terminal) is kind and before is not terminal and
            _has_slots(before,kind.__slots__) and _has_slots(terminal,kind.__slots__) and before.cut is cut and terminal.cut is cut and type(before.phase) is str and type(terminal.phase) is str
            and before.phase==BEFORE and terminal.phase==TERMINAL)


def _local(c,cut,l0,l1):
    if not _bookends(cut,l0,l1,LocalSample):
        return None
    x,y=l0.observation,l1.observation
    if (not _complete_local(x) or not _complete_local(y) or x is y
            or x.stamp is not cut.local_stamp or y.stamp is not cut.local_stamp):
        return None
    return L.evaluate(c,x,y)


def _nonfinite(_):
    raise ValueError("non-primitive source number")


def _pairs(pairs):
    out={}
    for k,v in pairs:
        if k in out:
            raise ValueError("duplicate fixture key")
        out[k]=v
    return out


def _bakery_wire(value):
    if type(value) is not bytes or not 0<len(value)<=B.MAX_SNAPSHOT_BYTES:
        return None
    try:
        raw=json.loads(value.decode("ascii"),object_pairs_hook=_pairs,parse_constant=_nonfinite)
        canonical,_=B._canonical_snapshot(raw)
        return raw if type(raw) is dict and set(raw)==B.SAMPLE_FIELDS and canonical==value else None
    except (B.Invalid,ValueError,TypeError,RecursionError,OverflowError):
        return None


def _wind_match(local,prior):
    """Exact agreed decimal milli projection, no rounding-up of a safe claim."""
    vals=(local.rain_milli,local.wind_milli,local.fog_milli)
    return (type(prior) is tuple and len(prior)==3 and all(L._whole(v,0,1000) for v in vals) and
            all(type(x) in (float,int) and isfinite(x) and x==v/1000 for x,v in zip(prior,vals)))


def _distance_agrees(local,point,anchor):
    # The LR126 transport is integral mm; conservatively round UP from the
    # exact retained source point witness, never across the accepted upper
    # cutoff. This is detached arithmetic, not a native position read.
    return L._whole(local,0,1_000_000) and ceil(1000*dist(point,anchor))==local


def _bakery(cut,post,local,b0,b1):
    branch="bakery"
    if (not _bookends(cut,b0,b1,BakerySample) or b0.context is not cut.prior_token
            or b1.context is not cut.prior_token):
        return _hold("prior_bakery_current_pair_or_context_missing_or_foreign",branch,True)
    p0,p1=_bakery_wire(b0.payload),_bakery_wire(b1.payload)
    if p0 is None or p1 is None:
        return _hold("prior_bakery_payload_missing_malformed_or_not_canonical",branch,True)
    if not all(L._whole(p.get("minute"),0,1439) and p["minute"]==cut.minute for p in (p0,p1)):
        return _hold("bakery_local_and_prior_minutes_unmatched",branch,True)
    if b0.payload!=b1.payload:
        return _hold("prior_bakery_terminal_payload_changed",branch,True)
    for p in (p0,p1):
        # Narrow positive references are only stationary roles. No storage,
        # transport/supply/queue or route hint is forwarded into this gate.
        if p.get("queue")!=[] or p.get("supply") is not None or p.get("route_origin") is not None or p.get("incoming")!=0:
            return _hold("bakery_queue_supply_or_route_is_outside_this_join",branch,True)
    bookends=iter(((cut.prior_token,B.BEFORE_PHASE,p0),(cut.prior_token,B.AFTER_PHASE,p1)))
    # No user callback. The pinned source sees exactly two privately materialized
    # JSON primitive values; the wrapper holds if its two-source compare fails.
    previous=B.SnapshotAdapter().read(cut.prior_token,lambda:next(bookends))
    if (type(previous) is not dict or previous.get("two_fixture_reads_agreed") is not True or
            previous.get("actual_freshness_verified") is not False or
            previous.get("producer_authority")!="HOLD_NO_NATIVE_PRODUCER"):
        return _hold("prior_bakery_pair_not_reviewed_by_exact_source",branch,True)
    venue=previous["service"]
    worker=previous["staff"][cut.actor]
    if (venue.get("site")!=cut.site or venue.get("venue")!=cut.venue or venue.get("minute")!=cut.minute or
            worker.get("job")!=cut.role or worker.get("home")!=cut.home or
            worker.get("stock_goal")!=post.post or local.arrival.anchor!=post.post):
        return _hold("prior_bakery_actor_village_home_role_or_anchor_mismatch",branch,True,True)
    if worker.get("inside_separate_routine_window") is not True:
        return _hold("prior_bakery_individual_shift_closed_even_if_venue_open",branch,True,True,"outside_individual_routine")
    if (worker.get("sample_state")!="at_original_post" or
        worker.get("schedule_location_plan",{}).get("state")!="retain_original_post_in_reference_window"
        or previous.get("reason")!="dry_supply_available"):
        return _hold("prior_bakery_current_post_weather_access_or_stock_held",branch,True,True,"prior_bakery_not_ready")
    rd=p1.get("staff",{}).get(cut.actor)
    weather=p1.get("weather")
    if (type(rd) is not dict or type(weather) is not dict or venue.get("bread_stock")!=local.supply.available_units or
            not _wind_match(local.conditions,tuple(weather.get(k) for k in ("rain","wind","fog"))) or
            not _distance_agrees(local.arrival.distance_mm,tuple(rd["position"]),B.ADULTS[cut.actor].position)):
        return _hold("bakery_local_and_prior_cover_different_current_facts",branch,True,True)
    return _ok(branch,"retain_original_post_in_reference_window")


def _garden(cut,post,local,g0,g1):
    branch="garden"
    if not _bookends(cut,g0,g1,GardenSample):
        return _hold("prior_garden_current_pair_or_context_missing_or_foreign",branch,True)
    a,b=g0.observation,g1.observation
    if (not _complete_garden(a) or not _complete_garden(b) or not G._snapshot(a) or not G._snapshot(b) or a is b or
        a.stamp is not cut.prior_token or b.stamp is not cut.prior_token):
        return _hold("prior_garden_observation_missing_or_foreign",branch,True)
    if a.minute!=cut.minute or b.minute!=cut.minute:
        return _hold("garden_local_and_prior_minutes_unmatched",branch,True)
    if a!=b:
        return _hold("prior_garden_terminal_payload_changed",branch,True)
    actor=b.actor
    if ((actor.identity,actor.site,actor.home,actor.role)!=(cut.actor,cut.site,cut.home,cut.role)
         or actor.age!=G.GROWERS[cut.actor].age):
        return _hold("prior_garden_actor_village_home_or_role_mismatch",branch,True,True)
    previous=G.choose("household_garden",a,b)
    if previous.actual_effects!=() or previous.world_status!=G.HOLD:
        return _hold("prior_garden_result_outside_inert_contract",branch,True,True)
    # A covered-shelter reference, an arriving/active route, a first start
    # from idle, or any hold never joins a report saying currently gardening.
    if previous.state!="retain_reported_own_garden_reference" or previous.source_anchor_ids:
        return _hold("prior_garden_cover_weather_footing_route_or_activity_veto",branch,True,True,previous.state)
    if (previous.source_goal!=post.post or b.access.anchor!=post.post or local.arrival.anchor!=post.post or
            b.actor.sampled_activity!="garden" or b.weather is None or b.weather.approaching is not False
            or b.weather.surface!=local.conditions.ground or b.access.ground_claim!="fixture_supported"
            or b.access.prior_route_empty is not True or b.access.arrived is not True or b.access.seated is not False
            or not _wind_match(local.conditions,b.weather[:3])
            or not _distance_agrees(local.arrival.distance_mm,b.access.foot,G.POINTS[post.post])):
        return _hold("garden_local_and_prior_cover_different_current_facts",branch,True,True)
    if cut.role=="household" and actor.wander!=local.conditions.household_wander_milli/1000:
        return _hold("garden_local_and_prior_cover_different_current_facts",branch,True,True)
    return _ok(branch,previous.state)


def evaluate(c,cut,local_before,local_terminal,prior_before,prior_terminal):
    """Two exact detached source views. No fallback or positive from labels."""
    bound=_cut(c,cut)
    if bound is None:
        return _hold("no_exact_supported_actor_site_home_role_and_cut")
    branch,post=bound
    local=_local(c,cut,local_before,local_terminal)
    if local is None:
        return _hold("local_current_pair_missing_or_foreign",branch)
    if (local.world_status!=L.WORLD or local.effect_flags!=() or local.disposition!="fixture_reference_only"
            or local.positive_reference_anchor!=post.post):
        return _hold("local_livelihood_reference_held_or_unpaired",branch)
    obs=local_terminal.observation
    if branch=="bakery":
        return _bakery(cut,post,obs,prior_before,prior_terminal)
    return _garden(cut,post,obs,prior_before,prior_terminal)
