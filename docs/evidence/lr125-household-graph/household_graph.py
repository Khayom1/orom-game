"""Pure LR-125 canonical fictional kin graph and separate planning graph.
No actor, household, native save, route, service, home or bed mutation.
"""
from collections import defaultdict
from dataclasses import dataclass
from hashlib import sha256
from itertools import combinations
import json
import re
from types import MappingProxyType

import household_scope as P
import pinned_source as Canon

OWNER_LR125="9108b5c0b56a49be9161e50a3b7c43d59baf3a71"
ROSTER=P.ROSTER
ROSTER_SHA=Canon.LOCKS["canon/roster.v1.json"][1]
STOCK=P.STOCK
TREE=P.STOCK_TREE
HOUSEHOLD_POLICY="e6355c9b7af4655e157673998813c2cb4e576f87"
PRESENCE_POLICY="a98288ddf09af33bc90f9863b4724e63cbc0ffea"
GRAPH_SCHEMA="orom.lr125.kinship.graph/1"
PAIR_SCHEMA="orom.lr125.kinship.pair/1"
DRAFT_FORMAT="orom.lr125.kinship.detached-references"
SOURCE_CLASS="exact_authored_fictional_roster"
DESIGN_CLASS="new_fiction_sandbox_only"
_FLAGS=MappingProxyType(dict.fromkeys(("is_actual_presence","may_visit","may_travel","may_activate",
                                      "may_claim_home","may_enter_private_space","may_use_bed",
                                      "may_enroll","may_start_meeting","may_rewrite_record","may_restore_native_save"),False))
_ROLES=MappingProxyType(dict(Canon.ROLES))
_ALLOWED_EXPLICIT=frozenset((("child",),("parent",),("partner",),("sibling",),("guardian",),("ward",),("grandparent",),
                            ("grandchild",),("grandparent","guardian"),("grandchild","ward")))
_SCENARIO=re.compile(r"sim125_[a-z0-9_]{1,40}",re.ASCII)
_FIXTURE=re.compile(r"fixture_lr125_[a-z0-9_]{1,30}",re.ASCII)
_ROSTER_MARKER=object()
_DESIGN_MARKER=object()


class Refused(ValueError):
    pass


def _need(v,k):
    if not v:
        raise Refused(k)


def _exact(v,w):
    return type(v) is type(w) and v==w


def _ok(x,t):
    return type(x) is t and all(hasattr(x,k) for k in t.__slots__)


def _scenario_id(v):
    return type(v) is str and _SCENARIO.fullmatch(v) is not None


def _stage(age):
    return "child" if age<12 else "adolescent" if age<18 else "adult" if age<65 else "elder"


def _json(data):
    return json.dumps(data,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False).encode("ascii")


def _sha(b):
    return sha256(b).hexdigest()


@dataclass(frozen=True,slots=True)
class Person:
    actor:str
    household:str
    site:str
    age:int
    stage:str


@dataclass(frozen=True,slots=True)
class Edge:
    kind:str
    left:str
    right:str


@dataclass(frozen=True,slots=True)
class Footing:
    site:str
    household:str
    home:str
    bed:str
    room_index:int


@dataclass(frozen=True,slots=True)
class Note:
    """Role of the other person, with exact supporting edge references internally."""
    role:str
    rule:str
    supporting_edges:tuple[str,...]


class Graph:
    __slots__=("identity","provenance","fingerprint","_people","_explicit","_projections","_footing","_edges")
    def __init__(self,construction,provenance,fp,people,explicit,projections,footing,edges):
        _need((construction is _ROSTER_MARKER and provenance==SOURCE_CLASS) or
              (construction is _DESIGN_MARKER and provenance==DESIGN_CLASS),"graph has only exact construction")
        for k,v in (("identity",construction),("provenance",provenance),("fingerprint",fp),("_people",people),
            ("_explicit",explicit),("_projections",projections),("_footing",footing),("_edges",edges)):
            object.__setattr__(self,k,v)
    def __setattr__(self,k,v):
        raise AttributeError("private immutable graph")


def _edge_id(e):
    return "kin_"+_sha(_json([e.kind,e.left,e.right]))[:32]


def _make(people,rows,footing,marker):
    # The exact roster compiler and the explicitly separate scenario graph
    # share invariants, not headings, evidence, actor namespace or authority.
    canon=marker is _ROSTER_MARKER
    ident=P.is_id if canon else _scenario_id
    _need(type(people) is tuple and 1<=len(people)<=(159 if canon else 64) and type(rows) is tuple and len(rows)<=370,
          "bounded graph shape")
    persons={}; sites={}
    for p in people:
        _need(_ok(p,Person) and ident(p.actor) and ident(p.household) and P.one_of(p.site,P.SITES) and
            P.whole(p.age,0,120) and type(p.stage) is str and p.stage==_stage(p.age) and p.actor not in persons,
            "stable identity or exact life-stage/age mismatch")
        _need(sites.setdefault(p.household,p.site)==p.site,"one authored home site per household")
        persons[p.actor]=p
    _need(not set(sites)&set(persons),"household and actor IDs cannot alias")
    direct=defaultdict(set); exact_keys={}
    parents=defaultdict(dict); children=defaultdict(dict); partners={}
    explicit_sib={}; grand={}
    for row in rows:
        _need(_ok(row,Edge) and P.one_of(row.kind,_ROLES) and ident(row.left) and ident(row.right) and
              row.left!=row.right and row.left in persons and row.right in persons,"typed known endpoints and edge kind")
        kind,a,b=row.kind,row.left,row.right
        p,q=persons[a],persons[b]
        _need(not canon or p.household==q.household,"source changes require exact canonical household provenance")
        if kind in ("partner","sibling"):
            a,b=sorted((a,b))
            p,q=persons[a],persons[b]
        clean=Edge(kind,a,b); rid=_edge_id(clean)
        _need(rid not in exact_keys,"duplicate or reversed duplicate symmetric edge")
        _need((kind=="partner" and min(p.age,q.age)>=18) or kind=="sibling" or
              (kind=="parent_of" and p.age>=18 and p.age-q.age>=12) or
              (kind=="grandparent_of" and p.age>=18 and p.age-q.age>=24) or
              (kind=="guardian_of" and p.age>=18 and q.age<18),"explicit relationship age threshold")
        if kind=="partner":
            _need(a not in partners and b not in partners,"duplicate concurrent partner claims")
            partners[a]=b;partners[b]=a
        if kind=="parent_of":
            _need(len(parents[b])<2,"bounded authored parent set")
            parents[b][a]=rid;children[a][b]=rid
        if kind=="sibling":
            explicit_sib[(a,b)]=rid
        if kind=="grandparent_of":
            grand[(a,b)]=rid
        x,y=_ROLES[kind]
        direct[(a,b)].add(x);direct[(b,a)].add(y)
        exact_keys[rid]=clean
    explicit={pair:tuple(sorted(roles)) for pair,roles in direct.items()}
    _need(all(x in _ALLOWED_EXPLICIT for x in explicit.values()),"conflicting explicit kin roles")

    # All parent chains have at most the age-proof depth even in a synthetic
    # scenario. Distinct lengths for the same ancestor are held as ambiguous.
    chains={}
    for child in sorted(persons):
        found={}
        def walk(node, length, support, seen):
            for parent,key in sorted(parents.get(node,{}).items()):
                n=length+1
                _need(parent not in seen and n<=10,"cyclic or out-of-domain parent chain")
                ids=tuple(sorted(support+(key,)))
                if parent in found:
                    old_length,old_support=found[parent]
                    _need(old_length==n,"incompatible generation lengths for same ancestor")
                    found[parent]=(n,min(old_support,ids))
                else:
                    found[parent]=(n,ids)
                walk(parent,n,ids,seen|{parent})
        walk(child,0,(),{child})
        for parent,(n,bits) in found.items():
            _need(persons[parent].age-persons[child].age>=12*n and
                  partners.get(child)!=parent and tuple(sorted((child,parent))) not in explicit_sib,
                  "ancestor and partnership/sibling conflict")
            chains[(parent,child)]=(n,bits)
    for (a,b) in grand:
        _need(chains.get((a,b),(2,()))[0]==2 and (b,a) not in chains and partners.get(a)!=b,
              "recorded grandparent conflicts with proved genealogy")

    support_sib={(a,b):("authored_sibling",(rid,)) for (a,b),rid in explicit_sib.items()}
    shared={}
    for parent,kids in sorted(children.items()):
        for a,b in combinations(sorted(kids),2):
            proof=tuple(sorted((kids[a],kids[b])))
            shared[(a,b)]=min(proof,shared.get((a,b),proof))
            _need((a,b) not in chains and (b,a) not in chains and (a,b) not in grand and (b,a) not in grand and
                  partners.get(a)!=b,"shared-parent sibling conflicts with ancestor or partner")
            support_sib.setdefault((a,b),("shared_parent",proof))

    # Store one deterministic minimal witness per rule and pair. Nothing can
    # derive from similar names, homes, guardians, partners, or a prose story.
    draft=defaultdict(dict)
    def add(a,b,x,y,rule,ids):
        _need(a!=b and all(e in exact_keys for e in ids),"lineage projection referenced absent fact")
        ids=tuple(sorted(set(ids)))
        for i,j,r in ((a,b,x),(b,a,y)):
            old=draft[(i,j)].get((r,rule))
            if old is None or ids<old:
                draft[(i,j)][(r,rule)]=ids
    for (a,b),bits in sorted(shared.items()):
        add(a,b,"sibling_via_recorded_shared_parent","sibling_via_recorded_shared_parent","shared_parent",bits)
    for (parent,child),(n,bits) in sorted(chains.items()):
        if n==2:
            add(parent,child,"grandchild_via_recorded_parents","grandparent_via_recorded_parents","two_parent_edges",bits)
        elif n>2:
            add(parent,child,"descendant_via_recorded_parents","ancestor_via_recorded_parents","parent_chain_3_or_more",bits)
    for (a,b),(rule,ids) in sorted(support_sib.items()):
        for uncle,parent in ((a,b),(b,a)):
            for kid,rid in sorted(children.get(parent,{}).items()):
                if kid!=uncle and (kid,uncle) not in chains and (uncle,kid) not in chains:
                    add(kid,uncle,"sibling_of_recorded_parent","child_of_recorded_sibling","parent_and_"+rule,ids+(rid,))
        for l,k1 in sorted(children.get(a,{}).items()):
            for r,k2 in sorted(children.get(b,{}).items()):
                if (l!=r and not (set(parents[l])&set(parents[r])) and (l,r) not in chains and (r,l) not in chains and
                    (min(l,r),max(l,r)) not in explicit_sib):
                    add(l,r,"cousin_via_sibling_parents","cousin_via_sibling_parents","two_parents_and_"+rule,ids+(k1,k2))
    derived={ij:tuple(Note(r,k,n) for (r,k),n in sorted(d.items())) for ij,d in draft.items()}
    if canon:
        _need(len(footing)==18 and len({v.home for v in footing.values()})==9 and
              len({v.bed for v in footing.values()})==18 and set(footing)<=set(persons),"exact stock placement boundary")
    else:
        _need(not footing,"new fiction cannot own a stock bed or home")
    rev={"schema":GRAPH_SCHEMA,"owner":OWNER_LR125,"kind":SOURCE_CLASS if canon else DESIGN_CLASS,
         "people":[[p.actor,p.household,p.site,p.age,p.stage] for p in sorted(persons.values(),key=lambda q:q.actor)],
         "edges":[[k,v.kind,v.left,v.right] for k,v in sorted(exact_keys.items())],
         "derived":[[a,b,[[n.role,n.rule,list(n.supporting_edges)] for n in ns]] for (a,b),ns in sorted(derived.items())],
         "source_footing":[[a,f.site,f.household,f.home,f.bed,f.room_index] for a,f in sorted(footing.items())]}
    if canon:
        rev.update(roster=ROSTER,roster_sha256=ROSTER_SHA,stock=STOCK,tree=TREE,
                   household_policy=HOUSEHOLD_POLICY,presence_policy=PRESENCE_POLICY)
    return Graph(marker,rev["kind"],_sha(_json(rev)),MappingProxyType(persons),MappingProxyType(explicit),
                 MappingProxyType(derived),MappingProxyType(dict(footing)),MappingProxyType(exact_keys))


def compile_grounded(exact_sources):
    catalog=Canon.compile_catalog(exact_sources)
    data=Canon.decode_roster(exact_sources["canon/roster.v1.json"])
    people=[];edges=[];stock={}
    for home in data["households"]:
        for actor in home["members"]:
            name=actor["id"]
            exact=catalog.residents[name]
            person=Person(name,home["id"],home["site_id"],actor["age_years"],actor["life_stage"])
            _need((exact.household,exact.site,exact.age,exact.stage)==(person.household,person.site,person.age,person.stage),
                  "independent household projection same identity")
            people.append(person)
            current=catalog.stock_homes.get(name)
            if current is not None:
                stock[name]=Footing(current.site,current.household,exact.roster_home,current.bed,current.room_index)
        edges.extend(Edge(*r) for r in home["family_edges"])
    _need(len(people)==159 and len(edges)==185 and len(data["households"])==40 and
          all(catalog.residents[a].roster_home=="bog_infill_03" and a not in stock for a in P.P023),
          "exact roster counts or held p023")
    out=_make(tuple(people),tuple(edges),stock,_ROSTER_MARKER)
    _need(out._explicit==catalog.directed_roles,"exact explicit role direction and reciprocal evidence parity")
    return out


def compile_new_fiction(people,edges):
    """Opt-in simulation graph for explicitly new fiction with no canonical aliases."""
    return _make(people,edges,{},_DESIGN_MARKER)


@dataclass(frozen=True,slots=True)
class Scope:
    name:str
    viewer:str
    site:str
    epoch:int
    frame:int


@dataclass(frozen=True,slots=True)
class BilateralFictionDisclosure:
    scope:Scope
    actor:str
    other:str
    actor_agrees:bool
    other_agrees:bool


@dataclass(frozen=True,slots=True)
class PairQuery:
    scope:Scope
    actor:str
    other:str
    disclosure:BilateralFictionDisclosure|None=None


@dataclass(frozen=True,slots=True)
class PairRead:
    status:str
    actor:str|None=None
    other:str|None=None
    explicit_roles_of_other:tuple[str,...]=()
    explicit_roles_of_actor:tuple[str,...]=()
    projected_lineage_roles:tuple[str,...]=()
    projected_lineage_roles_of_actor:tuple[str,...]=()
    provenance:str|None=None
    graph_fingerprint:str|None=None

    def as_record(self):
        return {"schema":PAIR_SCHEMA,"status":self.status,"actor":self.actor,"other":self.other,
                "explicit_roles_of_other":list(self.explicit_roles_of_other),"explicit_roles_of_actor":list(self.explicit_roles_of_actor),
                "projected_lineage_roles":list(self.projected_lineage_roles),
                "projected_lineage_roles_of_actor":list(self.projected_lineage_roles_of_actor),
                "provenance":self.provenance,"graph_fingerprint":self.graph_fingerprint,
                "source_roster_ref":ROSTER if self.provenance==SOURCE_CLASS else None,
                "linked_source_policies":[HOUSEHOLD_POLICY,PRESENCE_POLICY] if self.provenance==SOURCE_CLASS else [],
                "effects":dict(_FLAGS)}


def _graph(x):
    return _ok(x,Graph) and (x.identity is _ROSTER_MARKER or x.identity is _DESIGN_MARKER)


def _local(x,scope):
    if (not _graph(x) or not _ok(scope,Scope) or type(scope.name) is not str or _FIXTURE.fullmatch(scope.name) is None or
        not P.is_id(scope.viewer) or not P.one_of(scope.site,P.SITES) or not P.whole(scope.epoch,1) or not P.whole(scope.frame)):
        return None
    person=x._people.get(scope.viewer)
    return person if person is not None and person.site==scope.site else None


def read_relationship(graph, now, pair):
    """A first-person fiction view, not a world roster lookup or proof of familiarity."""
    actor=_local(graph,now)
    if (actor is None or not _ok(pair,PairQuery) or pair.scope is not now or
        not _exact(pair.actor,actor.actor) or not P.is_id(pair.other) or pair.other==pair.actor):
        return PairRead("not_disclosed")
    other=graph._people.get(pair.other)
    if other is None or other.site!=now.site:
        return PairRead("not_disclosed")
    if actor.household!=other.household:
        c=pair.disclosure
        if not (graph.identity is _DESIGN_MARKER and _ok(c,BilateralFictionDisclosure) and c.scope is now and
                _exact(c.actor,pair.actor) and _exact(c.other,pair.other) and c.actor_agrees is True and c.other_agrees is True):
            return PairRead("not_disclosed")
    elif pair.disclosure is not None:
        return PairRead("not_disclosed")
    ab=(pair.actor,pair.other);ba=tuple(reversed(ab))
    explicit=graph._explicit.get(ab,());rev=graph._explicit.get(ba,())
    paths=lambda pair:tuple(sorted({n.role for n in graph._projections.get(pair,())}))
    w=paths(ab);z=paths(ba)
    if not explicit and not w:
        return PairRead("not_disclosed")
    return PairRead("authored_or_projected_fictional_relation_only",*ab,explicit,rev,w,z,
                    graph.provenance,graph.fingerprint)


def classify_local_home(graph,now):
    """Return only the current fictional viewer's exact authored assignment."""
    person=_local(graph,now)
    slot=graph._footing.get(person.actor) if person is not None else None
    return {"schema":"orom.lr125.kinship.own-home-source-reference/1",
            "status":"own_stock_assignment_reference_only" if slot is not None else "unproven_or_not_disclosed",
            "own_reference":None if slot is None else {"home":slot.home,"bed":slot.bed,"room_index":slot.room_index,
                                                       "assignment_is_not_title_or_permission":True},
            "effects":dict(_FLAGS)}


_DRAFT_KEYS=("format","version","stock_commit","roster_commit","roster_sha256","viewer","resident_refs")
_DRAFT_V2=_DRAFT_KEYS+("graph_fingerprint","explicit_edge_refs")


def _decode(wire):
    def pairs(rows):
        data={}
        for k,v in rows:
            _need(k not in data,"duplicate detached draft key")
            data[k]=v
        return data
    def reject(_):
        raise Refused("nonfinite detached draft scalar")
    data=json.loads(wire.decode("ascii"),object_pairs_hook=pairs,parse_constant=reject)
    _need(_json(data)==wire,"not canonical detached wire bytes")
    return data


def inspect_detached_draft(graph,now,wire):
    """Supports two explicitly new inert wire revisions; not an OROMWORLD save reader."""
    def out(why,version=None):
        return {"schema":"orom.lr125.kinship.detached-draft-compatibility/1","status":why,"wire_version":version,
                "wrote_or_imported_nothing":True,"effects":dict(_FLAGS)}
    local=_local(graph,now)
    if local is None or graph.identity is not _ROSTER_MARKER or local.actor not in graph._footing:
        return out("no_current_exact_stock_actor_for_draft")
    if type(wire) is not bytes or not 0<len(wire)<=4096 or wire.startswith(b"OROMWORLD"):
        return out("not_a_bounded_detached_draft_native_format_not_supported")
    try:
        d=_decode(wire)
        _need(type(d) is dict and type(d.get("version")) is int and d["version"] in (1,2),"unsupported wire revision")
        version=d["version"]
        _need(set(d)==set(_DRAFT_KEYS if version==1 else _DRAFT_V2) and
              all(_exact(d[k],v) for k,v in (("format",DRAFT_FORMAT),("stock_commit",STOCK),("roster_commit",ROSTER),
                  ("roster_sha256",ROSTER_SHA),("viewer",now.viewer))),"wrong roster, viewer, or attached authority fields")
        rr=d["resident_refs"]
        _need(type(rr) is list and 1<=len(rr)<=8 and all(P.is_id(i) for i in rr) and rr==sorted(set(rr)) and now.viewer in rr,
              "malformed, duplicate or missing current resident token")
        _need(all((p:=graph._people.get(i)) is not None and p.site==local.site and p.household==local.household for i in rr),
              "identity outside exact private household")
        if version==2:
            _need(_exact(d["graph_fingerprint"],graph.fingerprint),"stale graph revision")
            er=d["explicit_edge_refs"]
            _need(type(er) is list and len(er)<=16 and all(P.is_id(i) for i in er) and er==sorted(set(er)),
                  "invalid detached explicit edge references")
            _need(all((q:=graph._edges.get(i)) is not None and q.left in rr and q.right in rr and now.viewer in (q.left,q.right)
                      for i in er),"private or projected edge cannot persist as a source assertion")
    except (UnicodeError,ValueError,RecursionError):
        return out("hold_invalid_or_stale_detached_draft")
    return out("compatible_detached_references_only",version)
