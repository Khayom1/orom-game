#!/usr/bin/env python3
"""Deterministic LR-118 source readback and no-engine synthetic controls."""
from collections import Counter
from copy import deepcopy
from dataclasses import replace
import json
import math
import os
from pathlib import Path
import sys

# With -I, import exact local sibling source files, not ambient packages.
if __name__ == "__main__" and "__file__" in globals():
    sys.path.insert(0, str(Path(__file__).resolve().parent))
import household_scope as P
import pinned_source as S

STOCK_MATERIALIZATION = Path(os.environ["OROM_EXACT_STOCK_ROOT"])
ROSTER_MATERIALIZATION = Path(os.environ["OROM_EXACT_ROSTER_ROOT"])
COUNTS = Counter()
EXAMPLES = {}


def checked(group, case, condition):
    if not condition:
        raise RuntimeError(group + ": " + case)
    COUNTS[group] += 1


def sample(group, label, advice):
    checked(group, label + " inert effects", all(v is False for v in advice.as_record()["effects"].values()))
    EXAMPLES[label] = advice.as_record()


def direct_bytes(path):
    checked("source_paths", path.name + " regular/direct", path.is_file() and path.resolve() == path.absolute())
    return path.read_bytes()


def any_refusal(group, label, operation, error=S.SourceRefused):
    try:
        operation()
    except error:
        checked(group,label,True)
    else:
        checked(group,label,False)


def compile_frozen():
    raw = {k: direct_bytes(ROSTER_MATERIALIZATION / Path(k).name if k.startswith("canon/") else
                          STOCK_MATERIALIZATION / k) for k in S.LOCKS}
    c = S.compile_catalog(raw)
    for k, b in raw.items():
        midpoint = len(b) // 2
        altered = b[:midpoint] + bytes([b[midpoint] ^ 1]) + b[midpoint+1:]
        any_refusal("pin_negatives",k + " same length drift",lambda: S.compile_catalog(dict(raw, **{k:altered})))
        any_refusal("pin_negatives",k + " mutable bytearray",lambda: S.compile_catalog(dict(raw, **{k:bytearray(b)})))
    any_refusal("pin_negatives","missed roster",lambda: S.compile_catalog(dict(list(raw.items())[1:])))
    any_refusal("pin_negatives","foreign key",lambda: S.compile_catalog(dict(raw, unrelated=b"")))
    any_refusal("pin_negatives","unverified source map subclass",lambda: S.compile_catalog(type("Forged", (dict,), {})(raw)))
    any_refusal("pin_negatives","forged Catalog",lambda: P.Catalog(None,*({} for _ in range(5))),TypeError)
    any_refusal("pin_negatives","dataclass replace cannot alter sealed projection",lambda: replace(c, residents={}),TypeError)
    return c, S.decode_roster(raw["canon/roster.v1.json"])


def canonical_tests(c, raw):
    # Independently index only authored triples; no transitive closure, suffix
    # matches, guessed family or inference from the project's legacy relative.
    expected = {}
    inverse = {"partner": ("partner","partner"),"parent_of": ("child","parent"),
               "grandparent_of": ("grandchild","grandparent"),"guardian_of": ("ward","guardian"),
               "sibling": ("sibling","sibling")}
    edge_kinds = Counter()
    for household in raw["households"]:
        for kind, a, b in household["family_edges"]:
            edge_kinds[kind] += 1
            left, right = inverse[kind]
            expected.setdefault((a,b), []).append(left)
            expected.setdefault((b,a), []).append(right)
    for actor in c.residents:
        for other in c.residents:
            d = P.decide(c,P.Request("recognize",actor,other))
            target = tuple(sorted(expected.get((actor,other),[])))
            checked("all_ordered_roster_pairs", actor+" "+other, d.roles_of_other == target
                    and d.status == ("source_fact" if target else "hold" if actor == other else "unknown")
                    and d.place is None and d.room_index is None and d.acquaintance is None)
    checked("independent_projection", "actual source edge count",sum(edge_kinds.values())==185
            and sum(len(v) for v in expected.values())==370 and len(expected)==358)
    # Structural proof order changes don't affect facts. They remain forbidden
    # at the public pin ABI; this only exercises the internal wire decoding.
    shuffled = deepcopy(raw)
    shuffled["households"].reverse()
    for home in shuffled["households"]:
        home["members"].reverse()
        home["family_edges"].reverse()
    checked("invariance", "internal relationship/member/roster order",
            S._project_roster(shuffled) == S._project_roster(raw))
    two_kids = P.decide(c,P.Request("recognize","family_01_n01","family_01_n02"))
    checked("invariance","co-residence/parent overlap doesn't invent siblings",two_kids.status=="unknown")
    checked("invariance","grandmother not assigned via transitive path",
            P.decide(c,P.Request("recognize","family_02_n01","family_02_n02")).status=="unknown")
    checked("invariance","explicit siblings, no inference", P.decide(c,P.Request("recognize","p014_n02","p014_n01")).roles_of_other==("sibling",))
    for kind, target in (
        ("partner","mehrona"),("child","family_01_n01"),("unknown","bog_rustam"),
    ):
        sample("examples", "navruz_"+kind, P.decide(c,P.Request("recognize","navruz",target)))
    sample("examples","p023_guardian_and_grandparent",P.decide(c,P.Request("recognize","p023_n02","p023_n01")))
    sample("examples","p023_wards_and_grandchildren",P.decide(c,P.Request("recognize","p023_n01","p023_n02")))
    for wrong in ("p023","P023_N01","p023_n01 ","заррина","Заррина","p023_n1","p023_n01\u200d",
                  "p023-n01","bog_infill_03","p023_n01\0"," sarband","yoqand","Ёҳғанд"):
        checked("aliases",wrong,not P.decide(c,P.Request("recognize","p023_n02",wrong)).roles_of_other)
    checked("invariance","truly unknown vs unintroduced known target",
            P.decide(c,P.Request("recognize","navruz","made_up_id"))==P.decide(c,P.Request("recognize","navruz","bog_rustam")))
    checked("invariance","canonical fact independent of no-contact/gaze/empty weather scope",
            P.decide(c,P.Request("recognize","navruz","mehrona"), P.Frame(P.Moment("fixture_unknown",1,0,"chashmasor")))
            ==P.decide(c,P.Request("recognize","navruz","mehrona")))
    edits = {
        "same household duplicate resident":lambda h: h[0]["members"].append(deepcopy(h[0]["members"][0])),
        "cross household duplicate resident":lambda h: h[1]["members"].append(deepcopy(h[0]["members"][0])),
        "duplicate household":lambda h: h.append(deepcopy(h[0])),
        "duplicate home":lambda h: h[1].update(home_binding=deepcopy(h[0]["home_binding"])),
        "duplicate directed edge":lambda h: h[0]["family_edges"].append(deepcopy(h[0]["family_edges"][1])),
        "reversed duplicate partner edge":lambda h: h[0]["family_edges"].append(["partner","mehrona","navruz"]),
        "cross-boundary edge":lambda h: h[0]["family_edges"].append(["sibling","navruz","bog_rustam"]),
        "self-edge":lambda h: h[0]["family_edges"].append(["sibling","navruz","navruz"]),
        "unknown kind":lambda h: h[0]["family_edges"].append(["cousins","navruz","mehrona"]),
        "conflicting pair kind":lambda h: h[0]["family_edges"].append(["sibling","navruz","mehrona"]),
        "bad age bool":lambda h: h[0]["members"][0].update(age_years=True),
        "age role conflict":lambda h: h[0]["members"][2].update(age_years=13),
        "adult work attached to minor":lambda h: h[0]["members"][2].update(day_role="woodwork"),
        "minor appointed guardian":lambda h: h[0]["family_edges"].append(["guardian_of","family_01_n01","family_01_n02"]),
        "minor partner":lambda h: h[0]["family_edges"].append(["partner","family_01_n01","family_01_n02"]),
        "plot ID differs by silent alias":lambda h: h[0]["home_binding"].update(home_id="home_01 "),
    }
    for label, operation in edits.items():
        mutated = deepcopy(raw)
        operation(mutated["households"])
        any_refusal("internal_source_shape_negatives", label, lambda:S._project_roster(mutated))
    any_refusal("internal_source_shape_negatives","duplicate wire JSON key",lambda:S.decode_roster(b'{"id":"navruz","id":"p023_n01"}'))
    any_refusal("internal_source_shape_negatives","foreign non-JSON constant",lambda:S.decode_roster(b'{"age":NaN}'))
    return edge_kinds


def home_context(c, actor, tick=2000, fixture="fixture_home_proof", epoch=1):
    res, stock = c.residents[actor], c.stock_homes[actor]
    m = P.Moment(fixture, epoch, tick, stock.site)
    a = P.OwnAccess(m, actor, res.roster_home, True, True, stock.bed, stock.room_index, "clear", True)
    return res.roster_home, stock.bed, P.Frame(m,access=a)


def home_tests(c):
    contacts = []
    for actor, stock in c.stock_homes.items():
        home, bed, f = home_context(c,actor)
        for action, where, reason, room in (("return_home",home,"own_familiar_home_fixture",None),
                ("familiar_place",home,"own_familiar_home_fixture",None),
                ("familiar_place",home+"_yard","own_familiar_home_fixture",None),
                ("familiar_place",bed,"own_bed_fixture",stock.room_index),
                ("rest",bed,"own_bed_fixture",stock.room_index)):
            d = P.decide(c,P.Request(action,actor,place=where),f)
            checked("own_place_positive",actor+":"+action+":"+where,
                    d.status=="advice" and d.reason==reason and d.room_index==room and d.place==where)
        contact_access = f.access
        a = contact_access
        for name, changed in (("missing",None),("dict instead of witness",{"home":home}),
                ("equal-value cloned moment",replace(a,moment=replace(f.moment))),
                ("stale epoch",replace(a,moment=replace(f.moment,epoch=2))),
                ("past logical second",replace(a,moment=replace(f.moment,second=1999))),
                ("foreign fixture",replace(a,moment=replace(f.moment,fixture="fixture_wrong"))),
                ("other observer",replace(a,observer="p023_n01")),
                ("wrong access home",replace(a,home="bog_infill_03")),("locked",replace(a,unlocked_access_observed=False)),
                ("integer access",replace(a,unlocked_access_observed=1)),("blocked",replace(a,reachable=False)),
                ("forged reachable",replace(a,reachable=1)),("bed unobserved",replace(a,bed=None)),
                ("wrong bed",replace(a,bed=home+"_bed_"+str(3-stock.room_index))),
                ("room unobserved",replace(a,room_index=None)),("room 0",replace(a,room_index=0)),
                ("float room",replace(a,room_index=float(stock.room_index))),("bool room",replace(a,room_index=True)),
                ("wrong room",replace(a,room_index=3-stock.room_index)),
                ("private room access unknown",replace(a,room_access_observed=None)),
                ("unknown bed state",replace(a,bed_state="unknown")),("occupied by other",replace(a,bed_state="occupied")),
                ("guess free",replace(a,bed_state="FREE")),("missing bed state",replace(a,bed_state=None))):
            got=P.decide(c,P.Request("rest",actor,place=bed),replace(f,access=changed))
            checked("own_place_refusals",actor+":"+name,got.status=="hold" and got.place is None and got.room_index is None)
        checked("own_place_positive",actor+":self occupancy only",
                P.decide(c,P.Request("rest",actor,place=bed),replace(f,access=replace(a,bed_state="self"))).status=="advice")
        for wrong in (home.upper(),home+"_bed_0",home+"_bed_"+str(3-stock.room_index),"bog_infill_03_bed_1",
                      "bog_infill_01","p023","home_99_bed_1","home_02_right_room","home_02_sofa_a"):
            checked("own_place_refusals",actor+":"+wrong,P.decide(c,P.Request("rest",actor,place=wrong),f).status=="hold")
        other = next(p for p in c.stock_homes if p != actor and c.residents[p].roster_home == home)
        place = home+"_sofa_a"
        contact = P.Contact(f.moment,actor,other,place,1.23,True,True,True,True,same_common_room=True)
        b = P.OwnAccess(f.moment,other,home,True,True)
        room = replace(f,contact=contact,other_access=b)
        req = P.Request("greet",actor,other,place)
        checked("private_family_positive",actor, P.decide(c,req,room).reason=="own_shared_room_greeting_fixture")
        alternate=home+"_sofa_b"
        checked("private_family_positive",actor+" right",P.decide(c,replace(req,place=alternate),
                replace(room,contact=replace(contact,place=alternate))).reason=="own_shared_room_greeting_fixture")
        for label, v in (("no own access",replace(room,access=None)),("no peer access",replace(room,other_access=None)),
                 ("same witness twice",replace(room,other_access=a)),("old peer access",replace(room,other_access=replace(b,moment=replace(f.moment))),
                 ),("locked peer",replace(room,other_access=replace(b,unlocked_access_observed=False))),
                 ("partition obstruction",replace(room,contact=replace(contact,visible=False))),
                 ("different room",replace(room,contact=replace(contact,same_common_room=False))),
                 ("room integer",replace(room,contact=replace(contact,same_common_room=1))),
                 ("tucked away asleep",replace(room,contact=replace(contact,awake=False))),
                 ("unseen pose",replace(room,contact=replace(contact,seen_together=False))),
                 ("unexpected intimate invite",replace(room,contact=replace(contact,invitation_to_meet_here=True))),
                 ("rebadged public intro",replace(room,contact=replace(contact,introduction="introduced")))):
            checked("private_family_negative",actor+":"+label,P.decide(c,req,v).status=="hold")
        for where in (bed, home+"_yard",home+"_hall","bog_infill_03_sofa_a"):
            checked("private_family_negative",actor+":"+where,P.decide(c,replace(req,place=where),
                replace(room,contact=replace(contact,place=where))).status=="hold")
        checked("private_family_negative",actor+":no private visit",P.decide(c,replace(req,action="visit"),room).status=="hold")
        checked("private_family_negative",actor+":no private memory",
                P.remember(c,actor,replace(room,seen=P.SeenPlace(f.moment,actor,place,True))).memory==P.Memory())
        contacts.append((req,room))
    for req, room in contacts[:1]:
        sample("examples","shared_living_room_family_greet",P.decide(c,req,room))
    home,bed,f=home_context(c,"bog_mavluda")
    sample("examples","mavluda_supported_bed",P.decide(c,P.Request("rest","bog_mavluda",place=bed),f))
    for actor in P.P023:
        for suffix in ("","_yard","_bed_1","_bed_2","_bed_3","_hall"):
            for action in ("return_home","familiar_place","rest"):
                d = P.decide(c,P.Request(action,actor,place="bog_infill_03"+suffix))
                checked("historical_p023",actor+":"+action+suffix,d.reason=="historical_home_not_in_stock" and d.place is None)
    sample("examples","p023_old_home_not_active",P.decide(c,P.Request("rest","p023_n01",place="bog_infill_03_bed_1")))
    for actor, res in c.residents.items():
        if actor not in c.stock_homes:
            d=P.decide(c,P.Request("rest",actor,place="bog_home_01_bed_1"))
            checked("roster_only_no_loaned_bed",actor,d.reason=="roster_only_no_stock_home_or_bed")
        if res.age < 18:
            d=P.decide(c,P.Request("visit",actor,"bog_mavluda",place="bogiston_tea_yard_0_0"))
            checked("age_safety",actor,d.reason=="minor_independent_visit_unproven" and d.place is None)
    checked("age_safety","known own minor has no unsupervised home visit",
            P.decide(c,P.Request("visit","p023_n01","p023_n02",place="bogiston_tea_yard_0_0")).reason=="minor_independent_visit_unproven")
    checked("age_safety","unseen unrelated minor does not leak any difference",
            P.decide(c,P.Request("visit","bog_mavluda","p023_n02",place="bogiston_tea_yard_0_0"))
            ==P.decide(c,P.Request("visit","bog_mavluda","not_known",place="bogiston_tea_yard_0_0")))


def public_tests(c):
    actor,other = "bog_rustam","bog_said"
    m = P.Moment("fixture_public",3,2500,"bogiston")
    spot = "bogiston_tea_yard_0_0"
    c0 = P.Contact(m,actor,other,spot,2.4,True,True,True,True)
    f = P.Frame(m,contact=c0)
    recognize = P.Request("recognize",actor,other)
    greet = P.Request("greet",actor,other,spot)
    visit = replace(greet,action="visit")
    location = P.Request("familiar_place",actor,place=spot)
    sample("examples","unfamiliar_same_village_generic_greeting",P.decide(c,greet,f))
    checked("unseen_people_invariance","generic greeting no role/name/place",
            P.decide(c,greet,f)==P.Advice("advice","generic_public_greeting_fixture"))
    checked("unseen_people_invariance","co-villager with actual presence no explicit introduction",
            P.decide(c,recognize,f)==P.Advice("unknown","no_direct_knowledge"))
    checked("unseen_people_invariance","same task tag/area never adds coworker",
            P.decide(c,P.Request("recognize","bog_said","bog_aziz")).acquaintance is None)
    checked("unseen_people_invariance","report with invite but no knowing",
            P.decide(c,visit,replace(f,contact=replace(c0,invitation_to_meet_here=True))).reason=="public_visit_person_not_verified")
    checked("unseen_people_invariance","same site not enough for a place",
            P.decide(c,location,P.Frame(m)).reason=="public_place_not_personally_witnessed")
    for kind, reason in (("introduced","acquaintance"),("neighbor_introduction","known_neighbor"),
                         ("coworker_introduction","known_coworker"),("self_reported_relative","reported_relative")):
        seen = replace(c0,introduction=kind)
        x = replace(f,contact=seen)
        now = P.decide(c,recognize,x)
        checked("directed_observation_positive",kind,now.acquaintance==reason and now.roles_of_other==() and now.place is None)
        # A witnessed report is never promoted to a family role or eligible
        # visit without established acquaintance, by either memo or invite.
        noinvite=P.decide(c,visit,x)
        checked("unseen_people_invariance",kind+": no invite",noinvite.status=="hold")
        invite=replace(x,contact=replace(seen,invitation_to_meet_here=True))
        d = P.decide(c,visit,invite)
        checked("public_visit_scope",kind,(d.reason=="invited_public_meet_fixture")== (kind!="self_reported_relative"))
        checked("directed_observation_positive",kind+": contextual greet",P.decide(c,greet,x).reason=="familiar_public_greeting_fixture")
        sample("examples","directed_"+kind,now)
        rx = P.remember(c,actor,x)
        checked("bounded_memory",kind+": store separate value",x.memory==P.Memory() and rx.memory.contacts==(seen,))
        before = replace(m,second=m.second - 1)
        end = replace(m,second=m.second + P.TTL)
        in_time = replace(end,second=end.second - 1)
        later=P.Frame(in_time,rx.memory)
        checked("bounded_memory",kind+": until TTL-1",P.decide(c,recognize,later)==now)
        checked("bounded_memory",kind+": no future record",P.decide(c,recognize,P.Frame(before,rx.memory)).reason=="invalid_fixture_frame")
        for label,bad_m in (("ttl exact",end),("ttl after",replace(end,second=end.second+1)),
                ("epoch changed",replace(in_time,epoch=4)),("fixture changed",replace(in_time,fixture="fixture_other")),
                ("site changed",replace(in_time,site="chashmasor"))):
            checked("bounded_memory",kind+":"+label,P.decide(c,recognize,P.Frame(bad_m,rx.memory)).reason=="no_direct_knowledge")
        for label,bad_memory in (("duplicate",P.Memory((seen,seen))),("list",P.Memory([seen])),
                ("substituted owner",P.Memory((replace(seen,observer=other),))),("dict",{"contacts":(seen,)})):
            checked("bounded_memory",kind+":"+label,P.decide(c,recognize,P.Frame(in_time,bad_memory)).status=="hold")
        checked("directed_observation_positive",kind+": no involuntary mutual recognition",
                P.decide(c,P.Request("recognize",other,actor),x).acquaintance is None)
        checked("directed_observation_positive",kind+": no third actor inheritance",
                P.decide(c,P.Request("recognize","bog_mavluda",other),later).acquaintance is None)
        checked("public_visit_scope",kind+": not scheduling a remote meetup",P.decide(c,visit,later).status=="hold")
        checked("bounded_memory",kind+": persistent storage off",P.remember(c,actor,P.Frame(end,rx.memory)).memory==P.Memory())
    # With a documented family edge, introducing an unrelated label cannot
    # replace it. Same old observation never grants a private threshold.
    relative=P.Request("recognize",actor,"bog_mavluda")
    kin=replace(c0,other="bog_mavluda",introduction="coworker_introduction")
    checked("invariance","observed coworker can't overwrite partner",
            P.decide(c,relative,replace(f,contact=kin))==P.decide(c,relative))
    for kind in ("coworker_introduction","neighbor_introduction"):
        cross=replace(c0,other="cha_somon",introduction=kind)
        d=P.decide(c,P.Request("recognize",actor,"cha_somon"),replace(f,contact=cross))
        checked("public_visit_scope","allow same observed scope, not guessed cross-site neighborhood "+kind,
                d.acquaintance==("known_coworker" if kind=="coworker_introduction" else None))
    # Two people the world can source by ID aren't always present or reachable.
    for label,change in (
        ("link absent",None),("equal cloned observation marker",replace(c0,moment=replace(m))),
        ("stale epoch",replace(c0,moment=replace(m,epoch=2))),("pre-frame tick",replace(c0,moment=replace(m,second=2499))),
        ("wrong site",replace(c0,moment=replace(m,site="sarband"))),("wrong person",replace(c0,other="bog_madina")),
        ("self observe",replace(c0,other=actor)),("wrong observer",replace(c0,observer=other)),
        ("private threshold",replace(c0,place="bog_home_01_yard")),("workplace back room",replace(c0,place="bogiston_staff")),
        ("actual but different place",replace(c0,place="bogiston_tea_yard_1_0")),("blocked gaze",replace(c0,visible=False)),
        ("line of sight integer",replace(c0,visible=1)),("fleeing or upset",replace(c0,calm=False)),
        ("asleep",replace(c0,awake=False)),("not both present",replace(c0,seen_together=False)),
        ("distance equal 2.8",replace(c0,distance_m=2.8)),("distance next >2.8",replace(c0,distance_m=math.nextafter(2.8,math.inf))),
        ("distance bool",replace(c0,distance_m=True)),("distance NaN",replace(c0,distance_m=float("nan"))),
        ("distance huge",replace(c0,distance_m=10**400)),("distance infinity",replace(c0,distance_m=float("inf"))),
        ("distance negative",replace(c0,distance_m=-1e-15)),("fresh but invented category",replace(c0,introduction="family")),
        ("invitation bool coercion",replace(c0,invitation_to_meet_here=1)),("wire-shaped contact",{"observer":actor,"other":other})):
        checked("local_contact_refusals",label,P.decide(c,greet,replace(f,contact=change)).status=="hold")
    one_ulp=replace(f,contact=replace(c0,distance_m=math.nextafter(2.8,0.0)))
    checked("distance_boundary","one f64 below 2.8 is in bounded fixture",P.decide(c,greet,one_ulp).status=="advice")
    checked("invariance","distance -0, +0 and integer 0 do not alter locality",
            P.decide(c,greet,replace(f,contact=replace(c0,distance_m=-0.0)))
            ==P.decide(c,greet,replace(f,contact=replace(c0,distance_m=0.0)))
            ==P.decide(c,greet,replace(f,contact=replace(c0,distance_m=0))))
    for label,wrong in (("old version or wrong mode","old"),("wrapper dict",{"fixture":"fixture_public"}),
                 ("bad epoch",replace(m,epoch=True)),("bad seconds float",replace(m,second=2500.0)),
                 ("negative seconds",replace(m,second=-1)),("world alias",replace(m,site="yoqand")),
                 ("site case variant",replace(m,site="BOGISTON")),("unbounded second",replace(m,second=2**31)),
                 ("invalid fixture key",replace(m,fixture="user://profile"))):
        checked("fixture_boundary",label,P.decide(c,greet,replace(f,moment=wrong)).status=="hold")
    # Sole presence observation is independent of introduction/greeting.
    see=P.SeenPlace(m,actor,spot,True)
    presence=replace(f,seen=see,contact=None)
    sample("examples","familiar_public_spot_after_presence",P.decide(c,location,presence))
    checked("place_memory","direct no-peer observation",P.decide(c,location,presence).place==spot)
    current = replace(m,second=4000)
    fseen=P.Frame(current,P.remember(c,actor,presence).memory)
    checked("place_memory","bounded self memory",P.decide(c,location,fseen).place==spot)
    for label,bad in (("actual but not personally seen",replace(location,place="bogiston_tea_yard_0_1")),
                      ("staff room is not public",replace(location,place="bogiston_staff")),
                      ("unknown private cross-home",replace(location,place="bog_home_02")),
                      ("unknown display name",replace(location,place="Боғистон")),
                      ("unmodified raw shared area guess",replace(location,place="bogiston"))):
        checked("place_memory",label,P.decide(c,bad,presence).place is None)
    for aplace in c.public_places:
        a_site=c.public_places[aplace]
        am=replace(m,site=a_site)
        ar=P.Request("familiar_place",actor,place=aplace)
        obs=P.SeenPlace(am,actor,aplace,True)
        checked("public_places_exact",aplace,P.decide(c,ar,P.Frame(am,seen=obs)).place==aplace)
        checked("public_places_exact",aplace+": same site not default known",P.decide(c,ar,P.Frame(am)).place is None)
        checked("public_places_exact",aplace+": another actor's familiarity",
                P.decide(c,ar,P.Frame(am,seen=replace(obs,observer=other))).place is None)
        checked("public_places_exact",aplace+": unseen flag",P.decide(c,ar,P.Frame(am,seen=replace(obs,physically_seen=False))).place is None)
        checked("public_places_exact",aplace+": detached equal marker",
                P.decide(c,ar,P.Frame(am,seen=replace(obs,moment=replace(am)))).place is None)
    for bad in (P.Memory(places=(see,see)),P.Memory(places=[see]),P.Memory(places=(replace(see,observer=other),)),
                P.Memory(places=(replace(see,physically_seen=1),))):
        checked("place_memory","malformed place history",P.decide(c,location,P.Frame(m,bad)).reason=="invalid_fixture_frame")
    # Saturation belongs to the reducer only, never to automatic mutation.
    other_ids=sorted(set(c.stock_homes)-{actor})[:10]
    memo=P.Memory()
    for index, target in enumerate(other_ids):
        now=replace(m,second=m.second+index)
        obs=replace(c0,moment=now,other=target,introduction="introduced")
        memo=P.remember(c,actor,P.Frame(now,memo,obs)).memory
        checked("memory_capacity","bounded contacts step "+str(index),len(memo.contacts)==min(index+1,8))
    checked("memory_capacity","only latest eight exact person IDs",tuple(x.other for x in memo.contacts)
            ==tuple(reversed(other_ids[-8:])))
    bad= P.Memory(tuple(replace(c0,other=t,introduction="introduced") for t in other_ids))
    checked("memory_capacity","injected oversized contacts are refused",
            P.decide(c,recognize,P.Frame(m,bad)).reason=="invalid_fixture_frame")
    memo=P.Memory()
    for index, (target_place,site) in enumerate(c.public_places.items()):
        now=replace(m,site=site,second=m.second+index)
        obs=P.SeenPlace(now,actor,target_place,True)
        memo=P.remember(c,actor,P.Frame(now,memo,seen=obs)).memory
        checked("memory_capacity","bounded places step "+str(index),len(memo.places)==min(index+1,8))
    latest=list(c.public_places)[-8:]
    checked("memory_capacity","only latest eight exact place IDs", tuple(x.place for x in memo.places)==tuple(reversed(latest)))
    bad=P.Memory(places=tuple(P.SeenPlace(replace(m,site=site),actor,place,True) for place,site in c.public_places.items()))
    checked("memory_capacity","injected oversized places are refused",
            P.decide(c,location,P.Frame(m,bad)).reason=="invalid_fixture_frame")
    # Unique inputs made in either iteration order select the same latest output.
    old=[replace(c0,moment=replace(m,second=m.second-3),other=t,introduction="introduced") for t in other_ids[:8]]
    a = P.remember(c,actor,P.Frame(m,P.Memory(tuple(old)))).memory
    b = P.remember(c,actor,P.Frame(m,P.Memory(tuple(reversed(old))))).memory
    checked("invariance","tie eviction ordering independent of input iteration",a==b)
    checked("invariance","no instruction API payload",P.decide(c,{"actor":actor,"action":"greet"},f).status=="hold")
    checked("invariance","fake profile or wire frame",P.decide(c,greet,{"moment":m,"contact":c0}).status=="hold")


def decisions_tests(c):
    actor="bog_rustam"
    home,bed,f=home_context(c,actor)
    c0=P.Contact(f.moment,actor,"bog_said","bogiston_tea_yard_0_0",1.2,True,True,True,True,True,"neighbor_introduction")
    frame=replace(f,contact=c0)
    for bits,want in (
        ((True,True,True),"own_familiar_home_fixture"),
        ((False,True,True),"own_familiar_home_fixture"),
        ((True,False,True),"own_bed_fixture"),
        ((False,False,True),"invited_public_meet_fixture"),
        ((False,False,False),"no_local_action_suggested"),
    ):
        d=P.choose(c,P.Needs(actor,*bits),frame)
        checked("independent_priority",str(bits),d.reason==want)
    sample("examples","tired_adult_selects_inert_own_rest_advice",P.choose(c,P.Needs(actor,True,False,True),frame))
    sample("examples","adult_explicitly_invited_public_meeting",P.choose(c,P.Needs(actor,False,False,True),frame))
    for label,bad in (("other bed in exact home",replace(f.access,bed=home+"_bed_2")),
                      ("occupied",replace(f.access,bed_state="occupied")),
                      ("locked",replace(f.access,unlocked_access_observed=False)),("no access",None)):
        d=P.choose(c,P.Needs(actor,True,False,True),replace(frame,access=bad))
        checked("independent_priority",label,d.status=="hold" and d.place is None)
    checked("independent_priority","uninvited greeting not private visit",
            P.choose(c,P.Needs(actor,False,False,True),replace(frame,contact=replace(c0,invitation_to_meet_here=False))).reason
            =="familiar_public_greeting_fixture")
    checked("independent_priority","truthy needs rejected",P.choose(c,P.Needs(actor,1,False,True),frame).status=="hold")
    checked("independent_priority","archived guardian no move",P.choose(c,P.Needs("p023_n01",True,True,True),frame).status=="hold")


def main():
    c,raw=compile_frozen()
    kinds=canonical_tests(c,raw)
    home_tests(c)
    public_tests(c)
    decisions_tests(c)
    rec={"schema":P.PROJECTION,"status":"AUTHOR_SOURCE_ONLY_PENDING_INDEPENDENT_REVIEW",
         "owner_cut":P.OWNER,"owner_blob_parent_verified":P.OWNER_BLOB,
         "stock":{"commit":P.STOCK,"tree":P.STOCK_TREE},
         "roster":{"commit":P.ROSTER,"edge_kinds":dict(kinds),"households":len(raw["households"]),
                   "residents":len(c.residents),"role_records":370,"ordered_direct_kin_pairs":len(c.directed_roles),
                   "stock_residents":len(c.stock_homes),"stock_homes":len(set(c.residents[a].roster_home for a in c.stock_homes)),
                   "stock_own_beds":len({row.bed for row in c.stock_homes.values()}),
                   "stock_common_room_anchors":len(c.common_rooms),"stock_public_tea_yard_anchors":len(c.public_places),
                   "historical_bogiston_home_ids_held":list(P.HISTORICAL)},
         "pins":{k:dict(zip(("bytes","sha256","git_blob"),value)) for k,value in S.LOCKS.items()},
         "examples":EXAMPLES,"checks":dict(COUNTS),"checks_total":sum(COUNTS.values()),
         "effects":dict(P.EFFECTS),"source_only":True,
         "not_tested_or_claimed":["native execution","actual residents' positions or behaviour","actual loaded geometry or access",
                                  "real profiles/slots/save compatibility","engine wiring", "J3/J4/SC001", "delivery/build/APK"]}
    print(json.dumps(rec,ensure_ascii=False,sort_keys=True,indent=2))


if __name__ == "__main__":
    main()
