"""LR-126 narrow closed-read adapter: predeclared fixture capabilities only.
No account, authentication, runtime activation, or actual ownership.
"""
from dataclasses import dataclass
from hashlib import sha256
from types import MappingProxyType

import household_graph as G
import property_claims as _v1

AUTHOR="6ba83cdc573e45e085e586d1467f36d9de1ecc1872ffc4f9520dcf83b14e65f9"
AUTHOR_CODE="6b915c1ee2f36ab4347cd20fe5fac653cb6fc42aa05f8732a244804f69554d1a"
PEER="8b9719bacb96f5308436afb46e2ec6a4f8f534c21e03a55d117efb5b634744e5"
SCHEMA="orom.lr126.closed-fixture-property-read/1.1"
_TRUSTED_SETUP=object()

class Permit:
    """Opaque fixture identity. Possession, not matching fields, is required."""
    __slots__=()

@dataclass(frozen=True,slots=True)
class _Record:
    subject:object
    scope:object
    scope_value:tuple
    kind:str
    asset:str|None
    observed:object|None
    observation_value:tuple|None

class Reader:
    """Authority here means one registered artificial test fixture, nothing else."""
    __slots__=("_key","_subject","_records")
    def __init__(self,key,subject,records):
        if key is not _TRUSTED_SETUP:
            raise ValueError("only explicitly predeclared fixture setup")
        object.__setattr__(self,"_key",key)
        object.__setattr__(self,"_subject",subject)
        object.__setattr__(self,"_records",MappingProxyType(dict(records)))
    def __setattr__(self,k,v):
        raise AttributeError("immutable fixture reader")

@dataclass(frozen=True,slots=True)
class FixtureView:
    scope:object
    asset:str|None
    permit:Permit
    observation:object|None=None

@dataclass(frozen=True,slots=True)
class FixtureHandoff:
    subject:object
    reader:Reader
    cases:object


def _blank():
    # One wire shape for absent, guessed, not assigned, wrong reader, forged,
    # foreign and unknown. In particular, never consult private asset classes
    # before this boundary passes.
    return {"schema":SCHEMA,"status":"not_disclosed","source_class":None,"effects":dict(_v1.EFFECTS)}


def _scope_bits(kind,scope):
    if kind=="draft":
        if not _v1._co(scope,_v1.Scope):
            return None
        row=(scope.fixture,scope.viewer,scope.site,scope.epoch,scope.tick)
    else:
        if not G._ok(scope,G.Scope):
            return None
        row=(scope.name,scope.viewer,scope.site,scope.epoch,scope.frame)
    return row if all(type(x) is str for x in row[:3]) and all(type(x) is int for x in row[3:]) else None


def _access_bits(scope,obs):
    if not _v1._co(obs,_v1.AccessObservation) or obs.scope is not scope:
        return None
    row=(obs.asset,obs.viewer,obs.current_fact)
    return row if all(type(x) is str for x in row) else None


def _allow(subject,scope,kind,asset,obs,reader,permit):
    if (not _v1._co(reader,Reader) or reader._key is not _TRUSTED_SETUP or
        reader._subject is not subject or type(permit) is not Permit):
        return False
    expect=reader._records.get(permit)
    if (expect is None or expect.subject is not subject or expect.scope is not scope or
        expect.kind!=kind or not _v1._same(asset,expect.asset) or obs is not expect.observed):
        return False
    if _scope_bits(kind,scope)!=expect.scope_value:
        return False
    return obs is None or _access_bits(scope,obs)==expect.observation_value


def classify_draft(draft,scope,asset,access=None,*,reader=None,permit=None):
    if not _allow(draft,scope,"draft",asset,access,reader,permit):
        return _blank()
    got=_v1.classify_draft(draft,scope,asset,access)
    # No generic own-observation fallthrough for private visitors, even in a
    # trusted fixture. This adapter never projects a bare observation-only
    # or private-existence answer. Only a relation already declared as holder,
    # tenant or public allows the old data-only label to pass.
    if got["status"]!="new_fiction_property_reference_only":
        return _blank()
    return got|{"schema":SCHEMA,"viewer_binding":"exact_predeclared_fixture_only","host_viewer_authenticated":False}


def historical_home(scope,exact,*,reader=None,permit=None):
    if not _allow(exact,scope,"archive_home",None,None,reader,permit):
        return _blank()
    got=_v1.historical_home(scope,exact)
    if got["status"]=="not_disclosed":
        return _blank()
    return got|{"schema":SCHEMA,"viewer_binding":"exact_predeclared_fixture_only","host_viewer_authenticated":False}


def historical_car_category(exact,scope,asset,*,reader=None,permit=None):
    if not _allow(exact,scope,"archive_car",asset,None,reader,permit):
        return _blank()
    got=_v1.historical_car_category(exact,scope,asset)
    if got["status"]=="not_disclosed":
        return _blank()
    return got|{"schema":SCHEMA,"viewer_binding":"exact_predeclared_fixture_only","host_viewer_authenticated":False}


def _handoff(subject,case_specs):
    # Private trusted-setup helper. No request-side code can mint a ticket
    # from a viewer id, an asset id or caller-controlled scenario records.
    cards={};records={}
    for label,kind,scope,asset,obs in case_specs:
        bits=_scope_bits(kind,scope)
        if label in cards or bits is None or (obs is not None and _access_bits(scope,obs) is None):
            raise ValueError("bad fixed fixture setup")
        permit=Permit()
        records[permit]=_Record(subject,scope,bits,kind,asset,obs,None if obs is None else _access_bits(scope,obs))
        cards[label]=FixtureView(scope,asset,permit,obs)
    return FixtureHandoff(subject,Reader(_TRUSTED_SETUP,subject,records),MappingProxyType(cards))


def prepare_draft_test_fixture():
    """Fixed world, grants and declared observations, not a general viewer mint."""
    x=lambda v:"sim126_"+v
    a,b,t,v=(x(y) for y in ("holder_a","holder_b","visitor_tenant","no_claim"))
    ha,hb=(x(y) for y in ("household_first","household_second"))
    pi,jt,hh,pub=(x(y) for y in ("personal_item","two_holder_home","house_group_home","public_bench"))
    p=_v1.Resident; asset=_v1.Asset; term=_v1.Tenure
    d=_v1.compile_draft((p(a,ha,"sarband"),p(b,ha,"sarband"),p(t,hb,"sarband"),p(v,hb,"sarband")),
           (asset(pi,"sarband","personal_item","personal",(a,),None),
            asset(jt,"sarband","home","joint",(a,b),None),
            asset(hh,"sarband","home","household",(),ha),
            asset(pub,"sarband","common_fixture","public",(),None)),
           (term(jt,a,"owner_occupant",(a,),0,18),term(hh,a,"household_member_occupant",(ha,),18,40),
            term(jt,t,"tenant",(a,b),20,40)))
    specs=(("personal",a,pi,28,None),("personal_present",a,pi,28,"present"),("personal_unknown",a,pi,28,"unknown"),
           ("joint",b,jt,28,None),("household",a,hh,28,None),("household_unproved_occupancy",b,hh,28,None),
           ("public",v,pub,28,"not_present"),("tenant",t,jt,28,"present"),("tenant_start",t,jt,20,None),
           ("tenant_final_included",t,jt,39,None),("tenant_before",t,jt,19,None),("tenant_end",t,jt,40,None))
    records=[]
    for label,actor,where,minute,seen in specs:
        q=_v1.Scope("fixture_lr126_predeclared_view",actor,"sarband",4,minute)
        obs=None if seen is None else _v1.AccessObservation(q,where,actor,seen)
        records.append((label,"draft",q,where,obs))
    return _handoff(d,tuple(records))


def prepare_archive_test_fixture(graph, exact_wire):
    """Create a FRESH bounded archive subject for a fixed set of fixture viewers.

    There is no operation that issues tickets against a caller's existing
    archive subject, names arbitrary viewers or registers a live dataset.
    """
    exact=_v1.bind_exact_historical(graph,exact_wire)
    key=sha256(_v1._canon([_v1.SCHEMA,_v1.HISTORICAL,_v1.HISTORICAL_SHA,_v1.CANON_GRAPH,_v1.OWNER])).hexdigest()
    if (not _v1._co(exact,_v1.ExactFacts) or exact._key is not _v1._FROZEN_SOURCE or
        not _v1._same(exact.fingerprint,key) or not _v1._same(exact._graph.fingerprint,_v1.CANON_GRAPH)):
        raise ValueError("predeclared archive requires the exact detached source audit")
    specs=(("navruz_home","archive_home","navruz","sarband",None),
           ("navruz_historic","archive_car","navruz","sarband","family_01_car"),
           ("bahrom_historic","archive_car","bahrom","sarband","family_03_car"),
           ("aziz_historic","archive_car","bog_aziz","bogiston","bogiston_pickup"),
           ("shared_history","archive_car","mehrona","sarband","beach"),
           ("p023_home_held","archive_home","p023_n01","bogiston",None))
    rows=[]
    for label,kind,viewer,site,asset in specs:
        rows.append((label,kind,G.Scope("fixture_lr125_archive_viewer",viewer,site,4,90),asset,None))
    return _handoff(exact,tuple(rows))
