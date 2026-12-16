#!/usr/bin/env python3
"""Independent LR-125 lane 1 source peer. Only detached graph/draft data."""
import argparse
import ast
from collections import Counter,defaultdict,deque
from dataclasses import replace
from hashlib import sha1,sha256
from itertools import combinations,product
import json
from pathlib import Path
import re
import subprocess
import sys
import types

STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="9108b5c0b56a49be9161e50a3b7c43d59baf3a71"
OWNER_BLOB="269a52aa96b71bce4f921a20123344a445683d71"
ROSTER="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
AUTHOR="c46fc23ba86bc4f76c48d50d93c81a47cf2d270f26ae20cf7dcc4db082505b0a"
REPLAY="ed0aa9b4f3bf41b32b7fd0fe66faf852cc4799279866f7332559dcaeb65a8b1c"
GRAPH="0c850ee3a12806491e2ca889c91acf65ee21815700a9086da2d9368f7e186fd2"
SCRIPT="4e29679d76994f2f4d81f411f207beafba4bc5dfb45919554195671c29db6a48"
PUBLIC_H="e6355c9b7af4655e157673998813c2cb4e576f87"
PUBLIC_P="a98288ddf09af33bc90f9863b4724e63cbc0ffea"
VILLAGE_BASE="6db48ba570fcfdffc08b58c836dd4c2c4fb2fa55382e311afd6d7db35a0b02b0"
VILLAGE_REPLAY="cefce533ba220412a302c6652513fee34b6392e6913e6669dab5d7911b2867df"
ROOTS={"household":"orom-lr118-household-public-j2","presence":"orom-lr118-household-presence-public-j2"}
PREFIX={"household":"docs/evidence/lr118-household-source/","presence":"docs/evidence/lr118-household-presence-source-review/"}
RELATIONS={"parent_of":("child","parent"),"grandparent_of":("grandchild","grandparent"),"guardian_of":("ward","guardian"),
           "partner":("partner","partner"),"sibling":("sibling","sibling")}
C=Counter()
ENV={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
    "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"","GIT_TERMINAL_PROMPT":"0"}

def need(v,label):
    if not v:raise ValueError(label)

def tick(name,v):
    need(v,name);C[name]+=1

def sha(b):
    return sha256(b).hexdigest()

def oid(k,b):
    return sha1((k+" "+str(len(b))+"\0").encode()+b).hexdigest()

def wire(o):
    return json.dumps(o,sort_keys=True,separators=(",",":"),ensure_ascii=True,allow_nan=False).encode("ascii")

def decode(b):
    def pairs(seq):
        out={}
        for k,v in seq:
            need(k not in out,"duplicate exact source key")
            out[k]=v
        return out
    def constant(_):raise ValueError("nonfinite exact source")
    return json.loads(b,object_pairs_hook=pairs,parse_constant=constant)

def read(p,h=None):
    need(p.is_file() and p.absolute()==p.resolve() and 0<p.stat().st_size<900000,"direct source")
    b=p.read_bytes()
    need(h is None or sha(b)==h,"exact file digest: "+p.name)
    return b

def git(db,*a):
    return subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(db),*a],check=True,capture_output=True,
                          timeout=15,env=ENV).stdout

def module(data,p,n):
    m=types.ModuleType(n);m.__file__=str(p);sys.modules[n]=m
    exec(compile(data,str(p),"exec"),m.__dict__)
    return m

def load(a):
    z=a.candidate
    manifest=decode(read(z/"freeze-manifest.json",AUTHOR))
    need(set(manifest["files"])|{"freeze-manifest.json","SHA256SUMS"}=={x.name for x in z.iterdir() if x.is_file()},
         "closed candidate file collection")
    raw={}
    for n,f in manifest["files"].items():
        b=read(z/n,f["sha256"]);tick("frozen_author_preimage",len(b)==f["bytes"]);raw[n]=b
    need(sha(raw["household_graph.py"])==GRAPH and sha(raw["replay_graph.py"])==SCRIPT and sha(raw["source-replay.json"])==REPLAY and
         manifest["owner"]==OWNER and manifest["roster"]==ROSTER and manifest["assertions"]==26413 and manifest["native_save_device_or_stock_authority"] is None,
         "author exact provenance")
    sums=dict((n,d) for d,n in (r.split("  ") for r in read(z/"SHA256SUMS").decode().splitlines()))
    need(sums=={n:sha(b) for n,b in raw.items()}|{"freeze-manifest.json":AUTHOR},"frozen author sum map")
    pub=decode(raw["public-provenance.json"])
    need(pub["owner"]["commit"]==OWNER and pub["owner"]["git_blob"]==OWNER_BLOB and pub["household"]["commit"]==PUBLIC_H and
         pub["presence"]["commit"]==PUBLIC_P,"owner and earlier public commits")
    store={};refs={}
    for label,maximum in (("household",8),("presence",5)):
        rows=pub[label]["rows"]
        need(len(rows)==maximum,"published row partition")
        for r in rows:
            name=r["file"] if "file" in r else r["path"].removeprefix(PREFIX[label])
            must_oid=r["git_blob"] if "git_blob" in r else r["blob"]
            file=a.shared/ROOTS[label]/name
            value=read(file,r["sha256"])
            tick("mandatory_all_three_public_checks_for_both_metadata_shapes",
                 sha(value)==r["sha256"] and oid("blob",value)==must_oid and len(value)==r["bytes"])
            store[(label,name)]=(file,value)
            refs[label+"/"+name]=must_oid
    inherited=decode(store[("household","independent-replay.json")][1])
    presence=decode(store[("presence","peer/replay-IB.json")][1])
    need(inherited["total"]==2484 and inherited["runtime_accepted"] is False and presence["native"] is False,"earlier reviews held runtime")
    bp=a.shared/"orom-lr125-village-scenario-verifier"
    read(bp/"freeze-manifest.json",VILLAGE_BASE);read(bp/"scenario-replay.json",VILLAGE_REPLAY)
    result=subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(z/"replay_graph.py"),
        "--shared",str(a.shared),"--stock-git",str(a.stock_git),"--stock-dir",str(a.stock_dir),"--roster-dir",str(a.roster_dir)],
        env=ENV,capture_output=True,check=True,timeout=100,cwd=z)
    tick("both_boundary_families_replay_exact_author_for_current_mode",result.stdout==raw["source-replay.json"])
    path,data=store[("household","household_scope.py")];P=module(data,path,"household_scope")
    path,data=store[("household","pinned_source.py")];H=module(data,path,"pinned_source")
    G=module(raw["household_graph.py"],z/"household_graph.py","lr125_graph_exact")
    h=git(a.stock_git,"cat-file","commit",STOCK)
    tick("stock_git_owner_and_tree",oid("commit",h)==STOCK and h.startswith(("tree "+TREE+"\n").encode()) and
         oid("tree",git(a.stock_git,"cat-file","tree",TREE))==TREE)
    sources={}
    for k,(n,s,i) in H.LOCKS.items():
        p=a.roster_dir/Path(k).name if k.startswith("canon/") else a.stock_dir/k
        b=read(p,s)
        tick("exact_stock_or_fictional_roster_preimage",len(b)==n and sha(b)==s and oid("blob",b)==i)
        if not k.startswith("canon/"):
            tick("game_text_only_raw_index_parity",git(a.stock_git,"cat-file","blob",STOCK+":"+k)==b)
        sources[k]=b
    native=git(a.stock_git,"cat-file","blob",STOCK+":game/world_save.gd")
    tick("native_format_only_as_known_text_constant",b'const MAGIC:="OROMWORLD2"' in native)
    return P,H,G,sources,manifest,refs,raw["replay_graph.py"].decode(),raw["household_graph.py"].decode(),sha(native)

def ancestry_and_labels(document):
    persons={};households={};role=defaultdict(set);parents=defaultdict(dict);siblings={};kinds=Counter();facts={}
    for h in document["households"]:
        households[h["id"]]=h
        for p in h["members"]:persons[p["id"]]=(h["site_id"],h["id"],p["age_years"],p["life_stage"])
        for kind,l,r in h["family_edges"]:
            if kind in ("sibling","partner"):l,r=sorted((l,r))
            rid="kin_"+sha(wire([kind,l,r]))[:32]
            facts[rid]=(kind,l,r);kinds[kind]+=1
            a,b=RELATIONS[kind];role[l,r].add(a);role[r,l].add(b)
            if kind=="parent_of":parents[r][l]=rid
            if kind=="sibling":siblings[l,r]=rid
    # Ledger enumerates shortest exact all-hop proofs independently by BFS.
    # All tied path-edge sets are retained before picking the stable minimum.
    ancestry=defaultdict(set)
    for kid in persons:
        work=deque([(kid,(),(kid,))])
        while work:
            child,path,seen=work.popleft()
            for parent,eid in parents[child].items():
                edge=path+(eid,)
                need(parent not in seen,"source lineage acyclic")
                ancestry[parent,kid].add(tuple(sorted(edge)))
                work.append((parent,edge,seen+(parent,)))
    by_ancestor={}
    for pair,variants in ancestry.items():
        sizes={len(data) for data in variants}
        need(len(sizes)==1,"no ambiguous depth in actual roster")
        by_ancestor[pair]=(next(iter(sizes)),min(variants))
    sibling_support={}
    projection=defaultdict(dict)
    def add(a,b,x,y,rule,bits):
        bits=tuple(sorted(set(bits)))
        for i,j,label in ((a,b,x),(b,a,y)):
            cur=projection[i,j]
            k=label,rule
            cur[k]=min(bits,cur.get(k,bits))
    for a,b in combinations(sorted(persons),2):
        same_parent=set(parents[a])&set(parents[b])
        if same_parent:
            bits=min(tuple(sorted((parents[a][p],parents[b][p]))) for p in same_parent)
            add(a,b,"sibling_via_recorded_shared_parent","sibling_via_recorded_shared_parent","shared_parent",bits)
            sibling_support[a,b]="shared_parent",bits
        if (a,b) in siblings:sibling_support[a,b]="authored_sibling",(siblings[a,b],)
    for (grand,kid),(d,bits) in by_ancestor.items():
        if d==2:add(grand,kid,"grandchild_via_recorded_parents","grandparent_via_recorded_parents","two_parent_edges",bits)
        elif d>=3:add(grand,kid,"descendant_via_recorded_parents","ancestor_via_recorded_parents","parent_chain_3_or_more",bits)
    for child in persons:
        for parent,edge in parents[child].items():
            for other in persons:
                info=sibling_support.get(tuple(sorted((parent,other))))
                if info and other!=child and (other,child) not in by_ancestor and (child,other) not in by_ancestor:
                    kind,bits=info
                    add(child,other,"sibling_of_recorded_parent","child_of_recorded_sibling","parent_and_"+kind,bits+(edge,))
    for first,second in combinations(sorted(persons),2):
        if ((first,second) in siblings or (first,second) in by_ancestor or (second,first) in by_ancestor or
            set(parents[first])&set(parents[second])):continue
        for a,a_edge in parents[first].items():
            for b,b_edge in parents[second].items():
                candidate=sibling_support.get(tuple(sorted((a,b))))
                if candidate:
                    rule,refs=candidate
                    add(first,second,"cousin_via_sibling_parents","cousin_via_sibling_parents","two_parents_and_"+rule,refs+(a_edge,b_edge))
    output={pair:tuple((r,k,bits) for (r,k),bits in sorted(items.items())) for pair,items in projection.items()}
    return persons,households,{k:tuple(sorted(v)) for k,v in role.items()},facts,kinds,output,by_ancestor

def graph_read(G,g,who,other,site):
    n=G.Scope("fixture_lr125_independent_peer",who,site,17,100)
    return G.read_relationship(g,n,G.PairQuery(n,who,other))

def review_canonical(G,g,H,sources,author):
    raw=decode(sources["canon/roster.v1.json"])
    people,houses,facts,edges,kinds,derived,paths=ancestry_and_labels(raw)
    tick("matched_roster_households_exactly",len(people)==159 and len(houses)==40 and len(g._people)==159)
    tick("authored_edges_never_derived_or_extra",len(edges)==185 and len(g._edges)==185 and
         edges=={k:(e.kind,e.left,e.right) for k,e in g._edges.items()} and groups_count(facts)==(358,370))
    tick("households_not_presence",sum(p[2]<18 for p in people.values())==75 and len(g._footing)==18 and
         len({v.home for v in g._footing.values()})==9 and len({v.bed for v in g._footing.values()})==18 and
         sum(people[i][2]<18 for i in g._footing)==0 and g.provenance==G.SOURCE_CLASS)
    tick("independent_minimal_rule_witness_sets_not_biological_inference",derived==
         {ij:tuple((n.role,n.rule,n.supporting_edges) for n in bits) for ij,bits in g._projections.items()})
    tick("canonical_fingerprint_exact_same_preimage",g.fingerprint==author["canonical_graph_fingerprint"])
    blank=G.PairRead("not_disclosed");positive_count=0;blocked=Counter()
    local_footings={}
    signs=Counter(x[0] for rs in derived.values() for x in rs)
    tick("derived_label_counts_never_mutate_authored_graph",signs=={"sibling_via_recorded_shared_parent":90,
        "grandchild_via_recorded_parents":16,"grandparent_via_recorded_parents":16,
        "sibling_of_recorded_parent":6,"child_of_recorded_sibling":6} and not any("cousin" in k for k in signs))
    canon=H.compile_catalog(sources)
    for a,b in product(people,repeat=2):
        ar=people[a];br=people[b];want_e=facts.get((a,b),());want_p=tuple(sorted({n[0] for n in derived.get((a,b),())}))
        read=graph_read(G,g,a,b,ar[0])
        rec=read.as_record()
        tick("effect_flags_all_false",all(x is False for x in rec["effects"].values()))
        if a==b or ar[:2]!=br[:2] or not (want_e or want_p):
            tick("byte_uniform_pair_privacy_blank",read==blank and rec==blank.as_record())
            blocked["self" if a==b else "cross_site" if ar[0]!=br[0] else "cross_household" if ar[1]!=br[1] else "local_unrelated"]+=1
        else:
            positive_count+=1
            tick("all_directed_canonical_positive_results_are_bounded_first_person",read.actor==a and read.other==b and
                 read.explicit_roles_of_other==want_e and read.explicit_roles_of_actor==facts.get((b,a),()) and
                 read.projected_lineage_roles==want_p and read.projected_lineage_roles_of_actor==
                 tuple(sorted({n[0] for n in derived.get((b,a),())})) and read.provenance==G.SOURCE_CLASS and
                 rec["linked_source_policies"]==[PUBLIC_H,PUBLIC_P])
    for a,(site,h,age,stage) in people.items():
        n=G.Scope("fixture_lr125_independent_peer",a,site,17,100)
        own=G.classify_local_home(g,n)
        tick("home_reference_owner_only_and_never_rights",all(x is False for x in own["effects"].values()))
        if a in g._footing:
            f=canon.stock_homes[a];r=canon.residents[a]
            tick("only_verified_legacy_bed_and_room_assignment",own["own_reference"]==
                 {"assignment_is_not_title_or_permission":True,"bed":f.bed,"home":r.roster_home,"room_index":f.room_index})
            local_footings[a]=own["own_reference"]
        else:tick("all_unmounted_people_lack_home_rights",own["own_reference"] is None)
        foreign_site=next(v for v in ("bogiston","sarband","chashmasor") if v!=site)
        tick("same_identity_wrong_site_private_slot_blank",G.classify_local_home(g,replace(n,site=foreign_site))["own_reference"] is None)
    p023={}
    for alias in ("p023_n01","p023_n02","p023_n03"):
        site,_,_,_=people[alias]
        n=G.Scope("fixture_lr125_independent_peer",alias,site,17,100)
        tick("p023_real_source_kin_not_home_fixture",canon.residents[alias].roster_home=="bog_infill_03" and
             G.classify_local_home(g,n)["own_reference"] is None and
             G.inspect_detached_draft(g,n,b'{}')["status"]=="no_current_exact_stock_actor_for_draft")
        p023[alias]={"catalog_household_known":True,"stock_home_reference":False}
    guardian_lateral=[]
    for (a,b),r in derived.items():
        if any(x[0]=="child_of_recorded_sibling" for x in r):
            tick("collateral_projection_not_restarting_guardianship",facts[a,b]==("ward",) and facts[b,a]==("guardian",))
            guardian_lateral.append([a,b])
    return {"people":len(people),"households":len(houses),"stock_profiles":len(local_footings),"stock_homes":9,
            "authored_edge_count":len(edges),"authored_edge_kind":dict(kinds),"explicit_directed_records":groups_count(facts),
            "derived_directed_notes_count":sum(map(len,derived.values())),"derived_role_counts":dict(signs),
            "recomputed_parent_paths":len(paths),"canonical_pair_queries":len(people)**2,
            "private_blank_by_context":dict(blocked),"matching_own_or_partner_kin_observations":positive_count,
            "p023_original_facts_held_without_footing":p023,"lateral_with_separate_guardianship":len(guardian_lateral),
            "never_infers_existing_cousins_or_legal_rights":True}

def groups_count(m):
    return (len(m),sum(map(len,m.values())))

def fictional_probes(G):
    P=lambda a,h,s,age:G.Person("sim125_peer_"+a,"sim125_peer_"+h,s,age,G._stage(age))
    site="bogiston"
    cases=Counter();age_sample=(0,5,6,11,12,17,18,19,23,24,29,30,36,64,65,120)
    for x,y in product(age_sample,repeat=2):
        for kind in RELATIONS:
            good=(min(x,y)>=18 if kind=="partner" else
                  True if kind=="sibling" else
                  x>=18 and x-y>=12 if kind=="parent_of" else
                  x>=18 and x-y>=24 if kind=="grandparent_of" else
                  x>=18 and y<18)
            a,b=P("older","homea",site,x),P("other","homeb",site,y)
            try:g=G.compile_new_fiction((a,b),(G.Edge(kind,a.actor,b.actor),))
            except G.Refused:
                tick("independent_age_boundary_thresholds_exact",not good);cases[kind+"_refused"]+=1
                continue
            tick("independent_age_boundary_thresholds_exact",good);cases[kind+"_admitted"]+=1
            tick("new_fiction_no_bed_writers_or_exact_graph_claim",not g._footing and g.provenance==G.DESIGN_CLASS)
            n=G.Scope("fixture_lr125_audit_peer",a.actor,site,10,10)
            base=G.PairQuery(n,a.actor,b.actor)
            tick("new_fiction_defaults_cross_household_to_blank",G.read_relationship(g,n,base)==G.PairRead("not_disclosed"))
            consent=G.BilateralFictionDisclosure(n,a.actor,b.actor,True,True)
            q=replace(base,disclosure=consent)
            pair=G.read_relationship(g,n,q).as_record()
            a0,b0=RELATIONS[kind]
            tick("reciprocal_role_orientation_even_across_two_new_homes",pair["explicit_roles_of_other"]==[a0] and
                 pair["explicit_roles_of_actor"]==[b0] and pair["source_roster_ref"] is None and pair["linked_source_policies"]==[] and
                 not any(pair["effects"].values()))
    a,b,c,d,e,f=[P(n,h,site,age) for n,h,age in (("ancestor","one",84),("branch_a","one",65),("branch_b","two",62),
       ("mid_a","one",48),("mid_b","two",42),("desc","three",23))]
    ids=lambda x,y:G.Edge("parent_of",x.actor,y.actor)
    paths=(ids(a,b),ids(a,c),ids(b,d),ids(c,e),ids(d,f),ids(e,f))
    fixture=G.compile_new_fiction((a,b,c,d,e,f),paths)
    disclosures=[]
    for first,last,wanted in ((a,f,"descendant_via_recorded_parents"),(f,a,"ancestor_via_recorded_parents")):
        n=G.Scope("fixture_lr125_audit_peer",first.actor,site,10,12)
        y=G.BilateralFictionDisclosure(n,first.actor,last.actor,True,True)
        q=G.PairQuery(n,first.actor,last.actor,y)
        v=G.read_relationship(fixture,n,q)
        tick("two_equal_length_parent_paths_choose_one_stable_witness",v.explicit_roles_of_other==() and
             v.projected_lineage_roles==(wanted,) and not any(v.as_record()["effects"].values()))
        disclosures.append(v.as_record())
        for altered in (replace(y,scope=replace(n)),replace(y,actor_agrees=1),replace(y,other_agrees=False),
                        replace(y,actor=last.actor),replace(y,other=first.actor),object.__new__(G.BilateralFictionDisclosure)):
            tick("typed_disclosure_scope_bound_reciprocal_privacy",G.read_relationship(fixture,n,replace(q,disclosure=altered))==G.PairRead("not_disclosed"))
        stale=replace(n)
        tick("identical_old_scope_value_fails_current_object_bound_query",G.read_relationship(fixture,stale,q)==G.PairRead("not_disclosed"))
    for rev in (paths[::-1],paths[3:]+paths[:3],tuple(sorted(paths,key=lambda x:x.right))):
        tick("source_parent_path_support_is_stable_under_permutation",G.compile_new_fiction((f,e,d,c,b,a),rev).fingerprint==fixture.fingerprint)
    # One branch would then provide a contradictory shorter generational
    # distance (and a third parent); challenge independently with a clean graph.
    shorter=(ids(a,b),ids(b,d),ids(d,f),ids(a,c),ids(c,f))
    try:G.compile_new_fiction((a,b,c,d,e,f),shorter)
    except G.Refused as ex:
        tick("different_valid_age_parent_path_lengths_fail_closed","incompatible generation lengths" in str(ex))
    else:raise ValueError("ambiguous generations")
    # Guardian and co-residence cannot generate a descendant chain.
    child=P("minor","one",site,17);child2=P("minor_two","one",site,16)
    guild=G.compile_new_fiction((a,child,child2),(G.Edge("guardian_of",a.actor,child.actor),G.Edge("guardian_of",a.actor,child2.actor)))
    tick("shared_guardian_never_yields_parent_sibling_or_cousin_projection",not guild._projections and
         graph_read(G,guild,child.actor,child2.actor,site)==G.PairRead("not_disclosed"))
    return {"age_threshold_tests":sum(cases.values()),"age_outcomes":dict(cases),"same_depth_routed_ancestor_from_separate_fiction":disclosures,
            "incompatible_generation_depths_refused":True,"shared_guardian_not_lineage":True,"no_real_person_or_location":True}

def draft_probes(G,g):
    # All tested bytes are generated here. Read no actual game save from
    # filesystem or user account. Draft collision flags cannot acquire agency.
    detailed=Counter();positive=[];hold=G.inspect_detached_draft
    for actor,foot in g._footing.items():
        scope=G.Scope("fixture_lr125_independent_draft",actor,foot.site,9,10)
        siblingrefs=sorted(p.actor for p in g._people.values() if p.household==foot.household)
        old={"format":G.DRAFT_FORMAT,"version":1,"stock_commit":G.STOCK,"roster_commit":G.ROSTER,"roster_sha256":G.ROSTER_SHA,
             "viewer":actor,"resident_refs":siblingrefs}
        e=sorted(k for k,v in g._edges.items() if actor in (v.left,v.right))
        new=old|{"version":2,"explicit_edge_refs":e,"graph_fingerprint":g.fingerprint}
        m=min(e);endpoints=tuple(vars(e0) if hasattr(e0,"__dict__") else [e0.left,e0.right] for e0 in [g._edges[m]])[0]
        keep=sorted(e for e in endpoints)
        # A filtered export may reference just the two participants and one
        # exact incident source edge; it never opens records on restore.
        for tag,v in (("private_v1",old),("private_v2",new),("explicit_two_selected_current_participants",new|{"resident_refs":keep,"explicit_edge_refs":[m]}),
            ("explicit_empty_edge_list_no_authority",new|{"explicit_edge_refs":[]})):
            r=hold(g,scope,wire(v))
            tick("inert_versions_accept_own_exact_references_only",r["status"]=="compatible_detached_references_only" and
                r["wire_version"]==v["version"] and r["wrote_or_imported_nothing"] is True and not any(r["effects"].values()))
            detailed[tag]+=1
        faults=(
          ("v1_cannot_adopt_fingerprint",old|{"graph_fingerprint":g.fingerprint}),
          ("v1_cannot_adopt_edges",old|{"explicit_edge_refs":[]}),
          ("v2_missing_explicit_edges",{k:v for k,v in new.items() if k!="explicit_edge_refs"}),
          ("v2_missing_graph_fingerprint",{k:v for k,v in new.items() if k!="graph_fingerprint"}),
          ("floating_version",new|{"version":2.0}),
          ("bool_occupancy_field",new|{"parked_in_own_home":True}),
          ("bad_scope_owner_key",new|{"visible_car_key":"sim125_fake"}),
          ("current_viewer_not_serialized",new|{"resident_refs":[v for v in siblingrefs if v!=actor]}),
          ("ephemeral_clock_not_detached_revision",new|{"epoch":scope.epoch,"frame":scope.frame}),
          ("incident_edge_wrong_other_omitted",new|{"resident_refs":[actor],"explicit_edge_refs":[m]}),
          ("duplicate_but_sorted_edge_refs",new|{"explicit_edge_refs":sorted([m,m])}),
          ("cross_scene_structure",new|{"scene":{"actors":[],"permissions":{}}})
        )
        for label,data in faults:
            q=hold(g,scope,wire(data))
            tick("malformed_version_alias_scope_and_target_hold",q["status"]=="hold_invalid_or_stale_detached_draft" and
                 not any(q["effects"].values()))
            detailed[label]+=1
        for label,data in (("native_magic_not_a_save_sample",b"OROMWORLD2\0fixture"),("empty",b""),("not_bounded",b" "*4097),("not_bytes",text_or_b(old)),
                           ("mutable_bytearray",bytearray(wire(new))),("memoryview",memoryview(wire(new)))):
            q=hold(g,scope,data)
            tick("native_or_unbounded_shape_rejected_before_decoder",q["status"]=="not_a_bounded_detached_draft_native_format_not_supported")
            detailed[label]+=1
        for data in (b"\xff", b'{"version":2,"version":2}',b'{"version":1e309}',b"["+b"["*1100+b"]"*1101):
            q=hold(g,scope,data)
            tick("invalid_encoding_numeric_duplicate_or_deep_draft_never_accepted",q["status"]=="hold_invalid_or_stale_detached_draft")
        other_site=next(x for x in ("sarband","bogiston","chashmasor") if x!=foot.site)
        q=hold(g,replace(scope,site=other_site),wire(new))
        tick("unbound_site_rejects_even_real_canonical_fixture_bytes",q["status"]=="no_current_exact_stock_actor_for_draft")
        # The format deliberately binds the current caller, not a valid runtime
        # epoch lease; a fresh fictional Scope in same site accepts same refs.
        q=hold(g,replace(scope,epoch=scope.epoch+1,frame=scope.frame+4),wire(new))
        tick("valid_detached_references_are_not_runtime_scope_replay_authority",
             q["status"]=="compatible_detached_references_only" and q["wrote_or_imported_nothing"] and
             not q["effects"]["may_restore_native_save"])
        if not positive:positive.extend([hold(g,scope,wire(old)),hold(g,scope,wire(new))])
    r="p023_n01";n=G.Scope("fixture_lr125_independent_peer",r,"bogiston",17,100)
    tick("no_p023_save_based_birth_or_placement_activation",hold(g,n,b'OROMWORLD2\0')["status"]=="no_current_exact_stock_actor_for_draft")
    return {"exact_stock_viewers":len(g._footing),"wire_version_positive_shapes":positive,"case_counts":dict(detailed),
            "no_file_io_or_state_change_from_inspector":True,"native_or_actual_saves_opened":0,
            "wire_reference_compatibility_never_proves_a_runtime_lease":True}

def text_or_b(v):
    return wire(v).decode("ascii")

def trust_boundaries(G,g,module_src,replay_src):
    tree=ast.parse(replay_src)
    fun=next(x for x in tree.body if isinstance(x,ast.FunctionDef) and x.name=="check_remote")
    conditional=next(v for v in ast.walk(fun) if isinstance(v,ast.IfExp) and isinstance(v.orelse,ast.Constant) and v.orelse.value=="blob")
    validators=[v.args[1] for v in ast.walk(fun) if isinstance(v,ast.Call) and isinstance(v.func,ast.Name) and
                v.func.id=="ck" and v.args and isinstance(v.args[0],ast.Constant) and v.args[0].value=="exact_public_Git_blob_sha_and_size"]
    tick("archived_replay_selects_legacy_blob_key_inside_subscript_and_checks_all_three",len(validators)==1 and
         isinstance(validators[0],ast.BoolOp) and isinstance(validators[0].op,ast.And) and len(validators[0].values)==3 and
         any(isinstance(s,ast.Subscript) and s.slice is conditional for s in ast.walk(validators[0])) and
         isinstance(conditional.body,ast.Constant) and conditional.body.value=="git_blob" and
         isinstance(conditional.test,ast.Compare) and conditional.test.left.value=="git_blob" and
         "sha(b)" in ast.unparse(validators[0]) and "len(b)" in ast.unparse(validators[0]))
    # This is a static defense review, not a forged caller or a live attempt.
    # Legitimate construction is immutable. The constructor and scope IDs
    # are fixture trust assumptions rather than independently authenticated.
    mt=ast.parse(module_src)
    graph_type=next(v for v in mt.body if isinstance(v,ast.ClassDef) and v.name=="Graph")
    ctor=next(v for v in graph_type.body if isinstance(v,ast.FunctionDef) and v.name=="__init__")
    guard=ast.unparse(ctor.body[0])
    _fields=ast.unparse(ctor.body[1])
    tick("source_object_authenticity_reliant_on_trusted_in_process_graph_factory",
         "construction is _ROSTER_MARKER" in guard and "provenance == SOURCE_CLASS" in guard and
         "fp" in [a.arg for a in ctor.args.args] and '("identity", construction)' in _fields.replace("'",'"') and
         "_footing" in _fields and "compile_grounded" not in ast.unparse(ctor))
    tick("published_pure_scope_predicate_rejects_untyped_values",not G._graph(None) and not G._graph(object()))
    try:setattr(g,"fingerprint","different")
    except AttributeError:tick("legitimate_graph_fingerprint_immutable",True)
    else:raise ValueError("normal graph not immutable")
    for blocked in (g._people,g._footing,g._edges,g._projections):
        tick("basis_identities_are_readonly_mappings",type(blocked) is types.MappingProxyType)
    check=next(k for k in mt.body if isinstance(k,ast.FunctionDef) and k.name=="_local")
    src=ast.unparse(check)
    tick("reported_scope_is_not_world_or_presence_authority",all(s not in src for s in (
        "Engine","is_instance_valid","SceneTree","get_ticks","get_tree","world_save")) and "person.site == scope.site" in src)
    return {"archive_checker_dual_metadata_schema_verified":"The legacy blob versus git_blob conditional is inside the row subscript, not a bypass: both metadata shapes check length, SHA-256 and Git object ID. Independent loop rereads all 13 pinned public inputs.",
       "graph_seal_limit":"Constructor/type/marker qualify a caller-supplied detached object; graph input and scope must remain trusted exact in-process producer observations or be validated independently at a future adapter. Private Python conventions and all-false outputs are not object authenticity.",
       "probed_native_privacy_or_modification":False,"only_defensive_source_checks_no_forged_permissions_or_native_treatment":True}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("shared","candidate","stock-git","stock-dir","roster-dir"):
        p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args();need(sys.flags.isolated and sys.dont_write_bytecode,"read-only portable standard/optimized modes")
    for k in ("shared","candidate","stock_git","stock_dir","roster_dir"):
        setattr(a,k,getattr(a,k).absolute())
    P,H,G,sources,author,rows,replay_src,graph_src,native_hash=load(a)
    g=G.compile_grounded(sources)
    authored=review_canonical(G,g,H,sources,author)
    altered=dict(sources);r=sources["canon/roster.v1.json"]
    altered["canon/roster.v1.json"]=r[:-1]+(b"Q" if r[-1:]!=b"Q" else b"S")
    try:G.compile_grounded(altered)
    except H.SourceRefused:tick("same_length_roster_pin_drift_refused_before_graph_model",True)
    else:raise ValueError("mutated roster accepted")
    lineage=fictional_probes(G)
    drafts=draft_probes(G,g)
    boundaries=trust_boundaries(G,g,graph_src,replay_src)
    read(a.candidate/"freeze-manifest.json",AUTHOR);read(a.candidate/"source-replay.json",REPLAY)
    read(a.shared/"orom-lr125-village-scenario-verifier/freeze-manifest.json",VILLAGE_BASE)
    out={"schema":"orom.lr125.household-graph-exact-source-independent-peer/1",
         "result":"ACCEPT_EXACT_GROUNDED_AND_MARKED_FICTION_PORTABLE_CONTRACT__HOLD_GENERAL_CALLER_TRUST_CUSTODY_AND_ANY_SAVE_NATIVE",
         "owner":OWNER,"owner_blob":OWNER_BLOB,"stock":STOCK,"tree":TREE,"roster":ROSTER,"household":PUBLIC_H,"presence":PUBLIC_P,
         "pins":{"author_manifest":AUTHOR,"author_replay":REPLAY,"author_graph":GRAPH,"author_replay_script":SCRIPT,
                 "baseline_lane6_untouched":VILLAGE_BASE,"author_named_assertions":26413,"native_save_script_hash_static_only":native_hash},
         "exact_independent_prior_public_readbacks":rows,"canonical_source_rebuild":authored,
         "bounded_independent_new_fiction":lineage,"typed_inert_draft_matrix":drafts,"defensive_notes":boundaries,
         "counts":dict(sorted(C.items())),"total_independent_assertions":sum(C.values()),
         "native_world_save_device_APK_stock_or_cost_changed":False}
    print(json.dumps(out,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (ValueError,TypeError,AttributeError,IndexError,KeyError,OSError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr);raise SystemExit(2)
