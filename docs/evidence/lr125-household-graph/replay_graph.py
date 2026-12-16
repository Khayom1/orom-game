#!/usr/bin/env python3
"""Reproduce exact LR125 household/kinship source checks without any save or engine."""
import argparse
from collections import Counter,defaultdict
from dataclasses import replace
from hashlib import sha1,sha256
from itertools import combinations,permutations
import json
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OLD="orom-lr118-household-public-j2"
PRES="orom-lr118-household-presence-public-j2"
ENV={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
     "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"",
     "GIT_TERMINAL_PROMPT":"0"}
HOUSE_PREFIX="docs/evidence/lr118-household-source/"
PRES_PREFIX="docs/evidence/lr118-household-presence-source-review/"
COUNTS=Counter()


def ck(k,v):
    if not v:
        raise RuntimeError(k)
    COUNTS[k]+=1


def sha(b):
    return sha256(b).hexdigest()


def oid(kind,b):
    return sha1((kind+" "+str(len(b))+"\0").encode()+b).hexdigest()


def read(p):
    ck("concrete_readonly_public_preimage",p==p.resolve() and p.is_file() and p.stat().st_size<100000)
    return p.read_bytes()


def check_remote(rows,dir,prefix):
    out={}
    for r in rows:
        name=r["file"] if "file" in r else r["path"].removeprefix(prefix)
        b=read(dir/name)
        ck("exact_public_Git_blob_sha_and_size",sha(b)==r["sha256"] and len(b)==r["bytes"] and
           oid("blob",b)==r["git_blob" if "git_blob" in r else "blob"])
        out[name]=b
    return out


def dependencies(root,gitdir,stock,roster):
    receipt=json.loads(read(ROOT/"public-provenance.json"))
    owner=receipt["owner"];hist=receipt["history"]
    ck("exact_LR125_owner_cut_metadata",owner["commit"]=="9108b5c0b56a49be9161e50a3b7c43d59baf3a71" and
       owner["git_blob"]=="269a52aa96b71bce4f921a20123344a445683d71" and
       owner["sha256"]=="5a542968ad0c00bc13f9ee8d123f241d12deee07ed86025ea3dbb4c81b1080b7" and
       owner["lane1"].startswith("- 1. Complete household and kinship graph"))
    ck("public_history_kin_is_redundant_not_a_new_kin_canon",hist["commit"]=="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e" and
       hist["sha256"]=="ae1630b9ce5eac3689b035768ca48771f3a92a51a8de8b2ca230a51ed200f336" and
       hist["scope"]=="fictional_histories_not_runtime" and hist["households"]==hist["kin_reference_already_canonical"]==40)
    h=receipt["household"]
    p=receipt["presence"]
    ck("exact_previous_evidence_only_publications",h["commit"]=="e6355c9b7af4655e157673998813c2cb4e576f87" and
       h["all_paths_in_evidence_prefix"] and len(h["rows"])==8 and
       p["commit"]=="a98288ddf09af33bc90f9863b4724e63cbc0ffea" and
       len(p["paths"])==8 and all(x.startswith(PRES_PREFIX) for x in p["paths"]))
    hh=check_remote(h["rows"],root/OLD,HOUSE_PREFIX)
    pp=check_remote(p["rows"],root/PRES,PRES_PREFIX)
    old_peer=json.loads(hh["independent-replay.json"])
    pr_peer=json.loads(pp["peer/replay-IB.json"])
    pr_m=json.loads(pp["author/freeze-manifest.json"])
    ck("prior_independent_receipts_no_native_or_physical_authority",old_peer["total"]==2484 and old_peer["runtime_accepted"] is False and
       pr_peer["duty_cases"]==144 and pr_peer["duplicate_or_stale_occupancy_order_cases_held"]==288 and pr_peer["native"] is False and
       pr_peer["author_manifest"]==sha(pp["author/freeze-manifest.json"]) and pr_m["stock_commit"]==STOCK and
       pr_m["stock_tree"]==TREE and pr_m["stock_p023_J3_J4_changes"] is False)
    sys.path[:0]=[str(ROOT),str(root/OLD),str(root/PRES/"author")]
    import household_scope as P
    import pinned_source as pin
    import presence_arbitration as A
    import household_graph as G
    ck("only_published_dependency_module_sources_loaded",
       sha(read(Path(P.__file__)))==sha(hh["household_scope.py"]) and sha(read(Path(pin.__file__)))==sha(hh["pinned_source.py"]) and
       sha(read(Path(A.__file__)))==sha(pp["author/presence_arbitration.py"]))
    def git(*a):
        return subprocess.run(["/usr/bin/git","-c","protocol.allow=never","--git-dir="+str(gitdir),*a],env=ENV,
                              capture_output=True,check=True,timeout=15).stdout
    b=git("cat-file","commit",STOCK)
    ck("exact_public_stock_commit_and_tree",
       oid("commit",b)==STOCK and b.startswith(("tree "+TREE+"\n").encode()) and oid("tree",git("cat-file","tree",TREE))==TREE)
    raw={}
    for k,(n,s,h1) in pin.LOCKS.items():
        if k.startswith("canon/"):
            b=read(roster/Path(k).name)
        else:
            b=read(stock/k)
            ck("scope_named_stock_source_matches_git_bytes",git("cat-file","blob",STOCK+":"+k)==b and
               git("ls-tree",TREE,"--",k)==("100644 blob "+h1+"\t"+k+"\n").encode())
        ck("all_canonical_source_or_roster_digests",sha(b)==s and len(b)==n and oid("blob",b)==h1)
        raw[k]=b
    save_src=git("cat-file","blob",STOCK+":game/world_save.gd")
    ck("native_header_known_but_not_a_fixture_parser",b'const MAGIC:="OROMWORLD2"' in save_src)
    mode="-IOB" if sys.flags.optimize else "-IB"
    argv=[sys.executable,mode,str((root/"orom-lr118-household-presence-arbitration-v1/replay_presence.py")),
          "--shared",str(root),"--stock-git",str(gitdir),"--stock-dir",str(stock),"--roster-dir",str(roster)]
    env=ENV|{"OROM_EXACT_STOCK_ROOT":str(stock),"OROM_EXACT_ROSTER_ROOT":str(roster)}
    produced=subprocess.run(argv,env=env,check=True,capture_output=True,timeout=60).stdout
    ck("entire_prior_presence_and_both_its_upstream_replays_unchanged",produced==pp["author/source-replay.json"])
    return P,pin,A,G,raw,{"owner_public_readback":owner,"history_public_independent_join":hist,
        "previous_household_commit":h["commit"],"previous_household_files_rechecked":len(hh),
        "previous_presence_commit":p["commit"],"previous_presence_files_rechecked":len(pp),
        "previous_presence_peer_receipt":pr_peer,"previous_household_peer_assertions":old_peer["total"],
        "stock_named_supporting_file_count":len(raw)-3,"stock_save_source_only_sha256":sha(save_src)}


def text(data):
    return json.dumps(data,sort_keys=True,separators=(",",":"),ensure_ascii=True,allow_nan=False).encode("ascii")


def sample_scope(G,actor,site,frame=370,epoch=4):
    return G.Scope("fixture_lr125_qualified_pairs",actor,site,epoch,frame)


def rejected(G,k,f):
    try:
        f()
    except G.Refused:
        ck(k,True)
    else:
        raise RuntimeError(k)


def canonical(P,pin,A,G,raw):
    g=G.compile_grounded(raw);catalog=pin.compile_catalog(raw)
    doc=pin.decode_roster(raw["canon/roster.v1.json"])
    people={};house={};src=Counter();ancestor=defaultdict(set);down=defaultdict(set);sibs=[];grand=[]
    for h in doc["households"]:
        house[h["id"]]=set()
        for v in h["members"]:
            people[v["id"]]=v;house[h["id"]].add(v["id"])
        for k,a,b in h["family_edges"]:
            src[k]+=1
            if k=="parent_of":
                ancestor[b].add(a);down[a].add(b)
            elif k=="sibling":sibs.append(tuple(sorted((a,b))))
            elif k=="grandparent_of":grand.append((a,b))
    direct=Counter()
    expected_sib={tuple(sorted((a,b))) for kid in down.values() for a,b in combinations(kid,2)}
    expected_two={(g1,child) for child,parents in ancestor.items() for a in parents for g1 in ancestor.get(a,())}
    expected_lateral={(a,c) for x,y in sibs for a,b in ((x,y),(y,x)) for c in down.get(b,())}
    projections=Counter(n.role for pair,ns in g._projections.items() for n in ns)
    ck("independent_authored_projections_have_exact_counts",
       len(g._people)==159 and len(house)==40 and len(g._edges)==185 and len(g._explicit)==358 and
       sum(len(v) for v in g._explicit.values())==370 and len(expected_sib)==45 and len(expected_two)==16 and len(expected_lateral)==6 and
       projections=={"sibling_via_recorded_shared_parent":90,"grandchild_via_recorded_parents":16,
                     "grandparent_via_recorded_parents":16,"sibling_of_recorded_parent":6,"child_of_recorded_sibling":6})
    ck("partners_never_promoted_to_marriage_license_title_or_kin_inference",
       src["partner"]==26 and not any("spouse" in r for rs in g._explicit.values() for r in rs))
    for (a,b),roles in sorted(catalog.directed_roles.items()):
        p=catalog.residents[a]
        q=sample_scope(G,a,p.site)
        ans=G.read_relationship(g,q,G.PairQuery(q,a,b))
        reverse=catalog.directed_roles[(b,a)]
        old=P.decide(catalog,P.Request("recognize",a,b))
        ck("all_original_explicit_roles_both_directions_and_actor_pair_wire",
           ans.actor==a and ans.other==b and ans.explicit_roles_of_other==roles==old.roles_of_other and
           ans.explicit_roles_of_actor==reverse and ans.provenance==G.SOURCE_CLASS and ans.graph_fingerprint==g.fingerprint and
           ans.as_record()["linked_source_policies"]==[G.HOUSEHOLD_POLICY,G.PRESENCE_POLICY] and
           not any(ans.as_record()["effects"].values()))
        direct.update(roles)
    for a,b in expected_sib:
        ck("all_shared_parent_edges_projected_with_reciprocity",
           any(n.role=="sibling_via_recorded_shared_parent" for n in g._projections[(a,b)]) and
           any(n.role=="sibling_via_recorded_shared_parent" for n in g._projections[(b,a)]))
    for a,b in expected_two:
        ck("two_parent_chain_is_distinct_from_written_grandparent",
           any(n.role=="grandchild_via_recorded_parents" for n in g._projections[(a,b)]) and
           any(n.role=="grandparent_via_recorded_parents" for n in g._projections[(b,a)]) and
           (a,b) not in grand)
    for a,b in expected_lateral:
        ck("aunt_uncle_neutral_collateral_term_and_inverse_not_extra_fact",
           any(n.role=="child_of_recorded_sibling" for n in g._projections[(a,b)]) and
           any(n.role=="sibling_of_recorded_parent" for n in g._projections[(b,a)]) and
           g._explicit[(a,b)]==("ward",) and g._explicit[(b,a)]==("guardian",))

    for a,u in sorted(g._people.items()):
        scope=sample_scope(G,a,u.site)
        h=G.classify_local_home(g,scope)
        f=catalog.stock_homes.get(a)
        if f is not None:
            ck("all_18_only_own_exact_stock_home_and_private_bed_reference",
               h["status"]=="own_stock_assignment_reference_only" and
               h["own_reference"]=={"home":catalog.residents[a].roster_home,"bed":f.bed,"room_index":f.room_index,
                                    "assignment_is_not_title_or_permission":True})
        else:
            ck("141_roster_only_never_receive_assignment",h["own_reference"] is None)
        ck("all_scoped_home_results_non_actionable",not any(h["effects"].values()))
        blank=G.read_relationship(g,scope,G.PairQuery(scope,a,"not_a_roster_identity"))
        ck("unknown_target_no_identity_echo",blank.status=="not_disclosed" and blank.actor is None and blank.other is None)
        for b,v in g._people.items():
            if u.household==v.household:
                continue
            bit=G.BilateralFictionDisclosure(scope,a,b,True,True)
            seen=G.read_relationship(g,scope,G.PairQuery(scope,a,b,bit))
            ck("cross_household_and_nonlocal_lookups_indistinguishable_from_unknown",seen==blank)
    for a in P.P023:
        c=g._people[a];scope=sample_scope(G,a,c.site)
        ck("p023_roster_facts_unchanged_no_physical_admission",a not in g._footing and G.classify_local_home(g,scope)["own_reference"] is None)
    p=sample_scope(G,"p023_n02","bogiston")
    old=G.read_relationship(g,p,G.PairQuery(p,"p023_n02","p023_n01"))
    ck("p023_exact_grandparent_guardian_retained_not_new_inferred_parent_or_bed",
       old.explicit_roles_of_other==("grandparent","guardian") and old.projected_lineage_roles==())
    a="navruz";b="mehrona";q=sample_scope(G,a,"sarband")
    expected=G.read_relationship(g,q,G.PairQuery(q,a,b))
    ck("source_partner_label_only",expected.explicit_roles_of_other==("partner",))
    for ask in (G.PairQuery(q,b,a),G.PairQuery(replace(q),a,b),G.PairQuery(q,a,a),G.PairQuery(q,a,b.upper()),
                object.__new__(G.PairQuery),G.PairQuery(q,a,b,G.BilateralFictionDisclosure(q,a,b,True,True))):
        ck("scoped_third_person_alias_stale_scope_or_unused_consent_non_disclosure",G.read_relationship(g,q,ask).status=="not_disclosed")
    for view in (replace(q,epoch=True),replace(q,frame=-1),replace(q,site="bogiston"),object.__new__(G.Scope)):
        ck("bad_or_nonlocal_scope_has_no_private_home_or_pair",G.classify_local_home(g,view)["own_reference"] is None and
           G.read_relationship(g,view,G.PairQuery(view,a,b)).status=="not_disclosed")
    m=P.Moment("fixture_lr125_held_example",4,370,"sarband")
    # Independently keep the prior occupancy authority separate: a known
    # partner does not turn the same current work sample into a home body.
    actor_p=A.Presence(m,a,"work",role_window=A.RoleWindow(369,371))
    intent=A.Intent(m,a,P.Frame(m),True,False,True,b)
    answer=A.resolve(catalog,m,A.Snapshot(m,False,(actor_p,),(intent,)))
    ck("presence_work_absence_no_household_action_even_with_exact_partner",
       answer.decisions[0].pattern=="none" and answer.decisions[0].reason=="typed_role_absent_from_home_fixture" and
       not any(answer.as_record()["effects"].values()))
    return g,{"roster_people":len(g._people),"roster_households":len(house),"authored_edge_rows":len(g._edges),
              "ordered_explicit_pairs":len(g._explicit),"explicit_directed_roles":dict(direct),
              "authored_roles":dict(src),"path_derived_indications_not_source_edges":dict(projections),
              "directed_projected_identifications":sum(projections.values()),"public_stock_residents":len(g._footing),
              "public_stock_homes":len({f.home for f in g._footing.values()}),"real_identities":0}


def scenarios(G):
    w=lambda alias:"sim125_"+alias
    def person(a,h,age,site="sarband"):
        return G.Person(w(a),w(h),site,age,G._stage(age))
    a,b,c,d,e,f=(w(x) for x in ("ancestor","older_branch","younger_branch","left_cousin","right_cousin","guardian"))
    people=(person("ancestor","older_home",70),person("older_branch","older_home",46),person("younger_branch","younger_home",43),
            person("left_cousin","older_home",17),person("right_cousin","younger_home",15),person("guardian","younger_home",32))
    E=G.Edge
    edges=(E("parent_of",a,b),E("parent_of",a,c),E("parent_of",b,d),E("parent_of",c,e),E("guardian_of",f,e))
    g=G.compile_new_fiction(people,edges)
    ck("permuting_either_synthetic_input_order_never_changes_stable_graph",
       all(G.compile_new_fiction(combo,tuple(reversed(edges))).fingerprint==g.fingerprint
           for combo in (people[::-1],people[1:]+people[:1],people)))
    view=sample_scope(G,d,"sarband")
    plain=G.read_relationship(g,view,G.PairQuery(view,d,e))
    permit=G.BilateralFictionDisclosure(view,d,e,True,True)
    yes=G.read_relationship(g,view,G.PairQuery(view,d,e,permit))
    ck("new_fiction_cross_household_cousins_only_from_explicit_separate_consent",
       plain.status=="not_disclosed" and yes.provenance==G.DESIGN_CLASS and yes.explicit_roles_of_other==() and
       yes.explicit_roles_of_actor==() and yes.projected_lineage_roles==("cousin_via_sibling_parents",) and
       yes.projected_lineage_roles_of_actor==("cousin_via_sibling_parents",) and not any(yes.as_record()["effects"].values()))
    for token in (replace(permit,actor_agrees=False),replace(permit,other_agrees=1),replace(permit,scope=replace(view)),
                  replace(permit,other=b),object.__new__(G.BilateralFictionDisclosure)):
        ck("invalid_bilateral_current_fiction_consent_cannot_disclose",G.read_relationship(g,view,G.PairQuery(view,d,e,token))==plain)
    fview=sample_scope(G,f,"sarband")
    fpair=G.read_relationship(g,fview,G.PairQuery(fview,f,e))
    ck("guardianship_has_no_parental_lineage_or_home_inference",fpair.explicit_roles_of_other==("ward",) and
       not fpair.projected_lineage_roles and G.classify_local_home(g,fview)["own_reference"] is None)
    ck("new_fiction_cannot_emit_old_roster_or_existing_policy_authority",
       yes.as_record()["source_roster_ref"] is None and yes.as_record()["linked_source_policies"]==[] and not g._footing)
    for altered in ((replace(people[0],actor="navruz"),)+people[1:],(replace(people[0],age=True),)+people[1:],
                    (replace(people[0],stage="child"),)+people[1:],(replace(people[0],household=b),)+people[1:],
                    (replace(people[0],site="bogiston"),)+people[1:],(object.__new__(G.Person),)+people[1:],people+people[:1]):
        rejected(G,"synthetic_alias_duplicate_age_stage_geography_or_missing_slots",lambda:G.compile_new_fiction(altered,edges))
    for alteration in ((E("parent_of",d,b),), (E("parent_of",d,a),),
                       (E("partner",d,e),),(E("spouse",b,c),),(E("sibling",a,a),),
                       (E("sibling",a,"navruz"),),(E("grandparent_of",f,e),),
                       (E("guardian_of",d,e),),(E("guardian_of",b,a),),(E("parent_of",c,d),E("parent_of",f,d)),
                       (E("sibling",a,b),),(E("partner",b,c),),
                       (E("partner",b,f),E("partner",b,c)),(E("sibling",b,c),E("sibling",c,b)),
                       (edges[0],),(object.__new__(E),),(E("parent_of",a,d),),(E("grandparent_of",a,b),)):
        rejected(G,"invalid_reciprocal_aged_source_edges_and_lineage_cycles",lambda:G.compile_new_fiction(people,edges+alteration))
    newpeople=tuple(replace(x,site="bogiston") if x.household==w("younger_home") else x for x in people)
    broader=G.compile_new_fiction(newpeople,edges)
    ck("bilateral_fixture_evidence_does_not_allow_nonlocal_outreach",G.read_relationship(broader,view,G.PairQuery(view,d,e,permit))==plain)
    return {"scenario_namespace":G.DESIGN_CLASS,"actor_namespace_prefix":"sim125_","scenario_graph_fingerprint":g.fingerprint,
            "private_default_status":plain.status,"fiction_only_consented_cousin_projection":yes.as_record()}


def saves(G,g):
    positive={}
    for a,v in sorted(g._footing.items()):
        q=sample_scope(G,a,v.site)
        fellow=sorted(w.actor for w in g._people.values() if w.household==v.household)
        src=sorted(e for e,row in g._edges.items() if a in (row.left,row.right))
        b={"format":G.DRAFT_FORMAT,"version":1,"stock_commit":G.STOCK,"roster_commit":G.ROSTER,
           "roster_sha256":G.ROSTER_SHA,"viewer":a,"resident_refs":fellow}
        paths=((1,b),(2,b|{"version":2,"graph_fingerprint":g.fingerprint,"explicit_edge_refs":src}))
        for version,d in paths:
            result=G.inspect_detached_draft(g,q,text(d))
            ck("both_versioned_readonly_draft_reference_schemas_all_stock_actors",result["status"]=="compatible_detached_references_only" and
               result["wire_version"]==version and result["wrote_or_imported_nothing"] and not any(result["effects"].values()))
            positive[str(version)]=result
            invalid=(d|{"viewer":a.upper()},d|{"version":True},d|{"version":3},d|{"roster_commit":"0"*40},
                     d|{"roster_sha256":"f"*64},d|{"stock_commit":G.HOUSEHOLD_POLICY},
                     d|{"resident_refs":sorted(set(fellow)|{"p023_n01"})},d|{"resident_refs":fellow+[a]},
                     d|{"bed_id":v.bed},d|{"door_permission":True},d|{"current_room":v.room_index})
            for bad in invalid:
                ck("reject_wrong_version_stale_identity_private_cross_home_and_permission_injection",
                   G.inspect_detached_draft(g,q,text(bad))["status"]=="hold_invalid_or_stale_detached_draft")
            for bad in (b"OROMWORLD2"+b"\0"*72,b"x"*4097,bytearray(text(d))):
                ck("no_native_save_path_or_unbounded_or_mutable_wire",
                   G.inspect_detached_draft(g,q,bad)["status"]=="not_a_bounded_detached_draft_native_format_not_supported")
            for bad in (b" "+text(d),b"{}",b"{\"version\":NaN}",b"{\"version\":1,\"version\":1}"):
                ck("noncanonical_duplicate_nonfinite_or_unshaped_draft",
                   G.inspect_detached_draft(g,q,bad)["status"]=="hold_invalid_or_stale_detached_draft")
            if version==2:
                # Reject an exact valid source edge if it joins two other
                # relatives even within the same house.
                passive=next(e for e,row in sorted(g._edges.items()) if row.left in fellow and row.right in fellow and a not in (row.left,row.right))
                edge_faults=[d|{"explicit_edge_refs":[passive]},d|{"explicit_edge_refs":["kin_not_a_source_id"]},
                             d|{"explicit_edge_refs":src+src[:1]},d|{"graph_fingerprint":"1"*64}]
                for bad in edge_faults:
                    ck("no_third_person_or_derived_edge_or_stale_fingerprint_as_source_fact",
                       G.inspect_detached_draft(g,q,text(bad))["status"]=="hold_invalid_or_stale_detached_draft")
    for a in ("p023_n01","p023_n02","p023_n03","bog_family_01_n01"):
        s=sample_scope(G,a,g._people[a].site)
        ck("p023_and_nonstock_person_never_materialize_from_draft",
           G.inspect_detached_draft(g,s,text({"viewer":a}))["status"]=="no_current_exact_stock_actor_for_draft")
    return positive


def main():
    p=argparse.ArgumentParser()
    p.add_argument("--shared",type=Path,required=True);p.add_argument("--stock-git",type=Path,required=True)
    p.add_argument("--stock-dir",type=Path,required=True);p.add_argument("--roster-dir",type=Path,required=True)
    a=p.parse_args()
    ck("both_portable_isolated_modes_no_bytecode",sys.flags.isolated and sys.dont_write_bytecode)
    P,pin,A,G,raw,source=dependencies(a.shared.absolute(),a.stock_git.absolute(),a.stock_dir.absolute(),a.roster_dir.absolute())
    graph,summary=canonical(P,pin,A,G,raw)
    sim=scenarios(G)
    save=saves(G,graph)
    out={"schema":"orom.lr125.household-graph-portable-source-evidence/1",
         "status":"CANONICAL_FICTIONAL_GRAPH_COMPLETE_FOR_EXACT_ROSTER__NATIVE_AND_FURTHER_FICTION_AUTHORITY_HELD",
         "source":source,"canonical_summary":summary,"canonical_graph_fingerprint":graph.fingerprint,
         "new_fiction_fixture_not_canonical":sim,"detached_wire_versions_not_native_imports":save,"counts":dict(sorted(COUNTS.items())),
         "assertions":sum(COUNTS.values()),"runtime_stock_or_house_or_actual_saves_or_remote_state_changed":False,
         "live_permissions_or_devices_verified":False,
         "worker":{"model":"GPT-6.3 Astra","effort":"Persistent","configuration_only":True}}
    print(json.dumps(out,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))


if __name__=="__main__":
    main()
