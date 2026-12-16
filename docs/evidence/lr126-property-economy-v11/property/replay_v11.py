#!/usr/bin/env python3
"""Verify exact older property/peer and fixture-bound closed v1.1 read."""
import argparse
from collections import Counter
from copy import copy
from dataclasses import replace
import hashlib
import json
from pathlib import Path
import runpy
import subprocess
import sys

HERE=Path(__file__).resolve().parent
SRC="orom-lr126-household-property-claims"
PEER="orom-lr126-household-property-claims-peer"
M="6ba83cdc573e45e085e586d1467f36d9de1ecc1872ffc4f9520dcf83b14e65f9"
R="2d27f6e2d9fe92909ea7fc7d78e8d3495faec23b5708b483731e99f7bf708c8c"
B="6b915c1ee2f36ab4347cd20fe5fac653cb6fc42aa05f8732a244804f69554d1a"
PM="e843f3f6ea82f878af0fbf80dc6b317e0cc53df3586a398961acab1edec5f8d4"
PR="8b9719bacb96f5308436afb46e2ec6a4f8f534c21e03a55d117efb5b634744e5"
PC="212018a3abb930f3d2d85588768ae27534e9bcf5b186cc729d462ebf3c7e2703"
N=Counter()


def ck(k,v):
    if not v:
        raise RuntimeError(k)
    N[k]+=1


def sha(b):
    return hashlib.sha256(b).hexdigest()


def read(p,h):
    b=p.read_bytes()
    ck("exact_named_old_author_or_peer_named_source",p.resolve()==p and p.is_file() and sha(b)==h)
    return b


def reviewed(root,git,stock,roster):
    author=root/SRC; peer=root/PEER
    m=json.loads(read(author/"freeze-manifest.json",M))
    m2=json.loads(read(peer/"freeze-manifest.json",PM))
    for d,c in ((author,m),(peer,m2)):
        for p,v in c["files"].items():
            ck("exact_preceding_seals_file_sizes",len(read(d/p,v["sha256"]))==v["bytes"])
    ar=read(author/"source-replay.json",R)
    pr=read(peer/"independent-replay.json",PR)
    read(author/"property_claims.py",B)
    read(peer/"review_property.py",PC)
    mode="-IOB" if sys.flags.optimize else "-IB"
    opts=["--shared",str(root),"--stock-git",str(git),"--stock-dir",str(stock),"--roster-dir",str(roster)]
    for executable,expected,prefix in ((author/"replay_property.py",ar,[]),
                                      (peer/"review_property.py",pr,["--author",str(author)])):
        run=subprocess.run([sys.executable,mode,str(executable),*prefix,*opts],cwd=executable.parent,
                           capture_output=True,check=True,timeout=90).stdout
        ck("untouched_old_author_and_independent_peer_replays_exact",run==expected)
    r=json.loads(pr)
    ck("exact_peer_confirmed_all_three_before_contrasts",r["controls"]==155 and
       r["synthetic"]["presence_existence_contrast"]==[
          [n,"own_access_observation_only","not_disclosed"] for n in ("present","not_present","unknown")] and
       r["real_ownership_tenancy_or_authentication_proved"] is False)
    loader=runpy.run_path(str(author/"replay_property.py"),run_name="_exact_old_property_inputs")
    old,G,graph,wire=loader["verify_inputs"](root,git,stock,roster)
    ck("loaded_previous_property_and_linked_stock_graph_exact",sha(Path(old.__file__).read_bytes())==B and
       graph.fingerprint=="a7b6a0413a93f7208392a57b32f1fe41143cf2c8490173da97fc6a923940f6be")
    sys.path.insert(0,str(HERE))
    import property_claims_v11 as A
    return old,G,graph,wire,A


def controls(old,G,graph,wire,A):
    draft=A.prepare_draft_test_fixture()
    other=A.prepare_draft_test_fixture()
    archive=A.prepare_archive_test_fixture(graph,wire)
    replay_archive=A.prepare_archive_test_fixture(graph,wire)
    blank={"schema":A.SCHEMA,"status":"not_disclosed","source_class":None,"effects":dict(old.EFFECTS)}
    before=[];after=[]
    existing=draft.cases["joint"].asset; missing="sim126_missing_property"
    old_exact=old.bind_exact_historical(graph,wire)
    # Recreate the v1 distinction without relying only on the peer report.
    # It is synthetic existence/classification, never real personal data.
    for presence in ("present","not_present","unknown"):
        q=old.Scope("fixture_lr126_spoof_demo","sim126_no_claim","sarband",4,28)
        a=old.AccessObservation(q,existing,q.viewer,presence)
        z=old.AccessObservation(q,missing,q.viewer,presence)
        hit=old.classify_draft(draft.subject,q,existing,a)
        miss=old.classify_draft(draft.subject,q,missing,z)
        ck("exact_old_unauthenticated_private_existence_side_branch",
           hit["status"]=="own_access_observation_only" and miss["status"]=="not_disclosed")
        r=A.classify_draft(draft.subject,q,existing,a)
        s=A.classify_draft(draft.subject,q,missing,z)
        ck("no_permit_uniform_blank_holds_all_three_presence_labels",r==s==blank)
        before.append([presence,hit["status"],miss["status"]])
        after.append([presence,r["status"],s["status"]])
    s=G.Scope("fixture_lr125_archive_viewer","navruz","sarband",4,90)
    ck("old_bare_spoof_can_select_archive_own_outcome_new_bare_spoof_cannot",
       old.historical_car_category(old_exact,s,"family_01_car")["status"]=="historical_own_personal_reference_only" and
       old.historical_home(s,old_exact)["own_legacy_house_reference"]=="home_01" and
       A.historical_home(s,archive.subject)==A.historical_car_category(archive.subject,s,"family_01_car")==
       A.historical_car_category(archive.subject,s,missing)==blank)
    for name,row in draft.cases.items():
        r=A.classify_draft(draft.subject,row.scope,row.asset,row.observation,reader=draft.reader,permit=row.permit)
        if name in ("tenant_before","tenant_end"):
            ck("authorized_read_is_not_a_tenure_extension",r==blank)
        else:
            expected=old.classify_draft(draft.subject,row.scope,row.asset,row.observation)
            exact=r.get("schema")==A.SCHEMA and r["viewer_binding"]=="exact_predeclared_fixture_only"
            remainder={k:v for k,v in r.items() if k not in ("schema","viewer_binding","host_viewer_authenticated")}
            ck("predeclared_authorized_own_title_tenure_observation_and_public_fiction_preserved",
               exact and remainder=={k:v for k,v in expected.items() if k!="schema"} and r["host_viewer_authenticated"] is False and
               all(v is False for v in r["effects"].values()))
        possibilities=(missing,existing if row.asset!=existing else draft.cases["personal"].asset,"stock_home",True)
        for asset in possibilities:
            ck("a_valid_fixture_ticket_cannot_be_reused_to_probe_different_assets",
               A.classify_draft(draft.subject,row.scope,asset,row.observation,reader=draft.reader,permit=row.permit)==blank)
        ck("equal_value_scope_clone_not_grant",
           A.classify_draft(draft.subject,replace(row.scope),row.asset,row.observation,reader=draft.reader,permit=row.permit)==blank)
        ck("omitted_book_cloned_permit_or_wrong_book_can_never_use_registered_fixture",
           A.classify_draft(draft.subject,row.scope,row.asset,row.observation,permit=row.permit)==blank and
           A.classify_draft(draft.subject,row.scope,row.asset,row.observation,reader=draft.reader,permit=copy(row.permit))==blank and
           A.classify_draft(draft.subject,row.scope,row.asset,row.observation,reader=other.reader,permit=row.permit)==blank)
    for name,asset in (("personal","sim126_personal_item"),("joint","sim126_two_holder_home"),("tenant","sim126_two_holder_home")):
        d=draft.cases[name]
        q=replace(d.scope)
        claim=old.AccessObservation(q,asset,q.viewer,"present")
        ck("guessed_exact_own_title_or_tenant_bare_view_and_coherent_presence_never_eligible",
           A.classify_draft(draft.subject,q,asset,claim)==blank)
    c=draft.cases["personal_present"]
    for o in (None,replace(c.observation),replace(c.observation,current_fact="unknown"),
              old.AccessObservation(c.scope,c.asset,c.scope.viewer,"present")):
        ck("observation_exact_identity_not_coherent_caller_assertion",
           A.classify_draft(draft.subject,c.scope,c.asset,o,reader=draft.reader,permit=c.permit)==blank)
    old_view=c.scope.viewer
    try:
        object.__setattr__(c.scope,"viewer","sim126_holder_b")
        ck("original_scope_identity_with_changed_values_holds",
           A.classify_draft(draft.subject,c.scope,c.asset,c.observation,reader=draft.reader,permit=c.permit)==blank)
    finally:
        object.__setattr__(c.scope,"viewer",old_view)
    try:
        object.__setattr__(c.observation,"current_fact","unknown")
        ck("original_observation_identity_with_changed_values_holds",
           A.classify_draft(draft.subject,c.scope,c.asset,c.observation,reader=draft.reader,permit=c.permit)==blank)
    finally:
        object.__setattr__(c.observation,"current_fact","present")

    for label,c in archive.cases.items():
        if c.asset is None:
            view=A.historical_home(c.scope,archive.subject,reader=archive.reader,permit=c.permit)
            expected=old.historical_home(c.scope,archive.subject)
            ck("trusted_archive_own_home_reference_matches_older_model_without_rights",
               {k:v for k,v in expected.items() if k!="schema"}==
               {k:v for k,v in view.items() if k not in ("schema","viewer_binding","host_viewer_authenticated")})
            ck("since_scope_only_fixture_no_guessed_archive_owner_or_family_room",
               view["host_viewer_authenticated"] is False and not any(view["effects"].values()) and
               (view["own_legacy_house_reference"] is None if label=="p023_home_held" else view["own_legacy_house_reference"]=="home_01"))
            ck("home_capability_not_car_capability",
               A.historical_car_category(archive.subject,c.scope,"family_01_car",reader=archive.reader,permit=c.permit)==blank)
        else:
            view=A.historical_car_category(archive.subject,c.scope,c.asset,reader=archive.reader,permit=c.permit)
            expected=old.historical_car_category(archive.subject,c.scope,c.asset)
            ck("trusted_archive_own_historic_fact_or_shared_reference_no_current_ownership",
               {k:v for k,v in expected.items() if k!="schema"}==
               {k:v for k,v in view.items() if k not in ("schema","viewer_binding","host_viewer_authenticated")} and
               view["host_viewer_authenticated"] is False and not any(view["effects"].values()))
            for asset in tuple(x for x in ("family_01_car","family_03_car","bogiston_pickup","beach",missing) if x!=c.asset):
                ck("trusted_one_archive_asset_cannot_probe_other_historical_existence",
                   A.historical_car_category(archive.subject,c.scope,asset,reader=archive.reader,permit=c.permit)==blank)
            ck("car_capability_not_home_capability",A.historical_home(c.scope,archive.subject,reader=archive.reader,permit=c.permit)==blank)
    d=replay_archive.cases["navruz_historic"]
    ck("cannot_register_new_reader_against_existing_archive_subject_and_reuse_ticket",
       replay_archive.subject is not archive.subject and
       A.historical_car_category(archive.subject,d.scope,d.asset,reader=replay_archive.reader,permit=d.permit)==blank)
    j=other.cases["joint"]
    ck("other_fresh_draft_reader_cannot_rebind_original_draft_subject",
       other.subject is not draft.subject and A.classify_draft(draft.subject,j.scope,j.asset,reader=other.reader,permit=j.permit)==blank)
    ck("different_or_untyped_reader_subject_no_disclosure",
       A.historical_home(s,old_exact,reader=object.__new__(A.Reader),permit=A.Permit())==blank and
       A.classify_draft(object(),object(),existing,reader=draft.reader,permit=A.Permit())==blank)
    # Fail before even calling old asset or archive lookups. This is a trusted
    # test shim, not an exposed capability issuer or production backend.
    names=("classify_draft","historical_home","historical_car_category")
    originals=[getattr(old,k) for k in names];at=[]
    def forbidden(*args,**kw):
        at.append(True)
        raise RuntimeError("private table inspected before permission")
    for k in names:
        setattr(old,k,forbidden)
    try:
        ck("untrusted_wrong_capability_does_not_even_query_legacy_tables",
           A.classify_draft(draft.subject,d.scope,existing)==blank and
           A.historical_home(d.scope,archive.subject)==blank and
           A.historical_car_category(archive.subject,d.scope,missing,reader=draft.reader,permit=d.permit)==blank and not at)
    finally:
        for k,v in zip(names,originals,strict=True):
            setattr(old,k,v)
    r=draft.cases["tenant"]
    output=A.classify_draft(draft.subject,r.scope,r.asset,r.observation,reader=draft.reader,permit=r.permit)
    output["effects"]["may_enter"]=True
    ck("returned_display_mutation_cannot_write_title_or_access_back",
       A.classify_draft(draft.subject,r.scope,r.asset,r.observation,reader=draft.reader,permit=r.permit)["effects"]["may_enter"] is False)
    return {"exact_v1_synthetic_presence_existence_contrast":before,"v11_uniform_blank_no_existence_branch":after,
            "authorized_fixed_draft_cases":len(draft.cases),"authorized_fixed_archive_cases":len(archive.cases),
            "raw_guessed_own_or_archive_viewer_is_not_authority":True,"no_host_authentication":True}


def main():
    p=argparse.ArgumentParser()
    for k in ("shared","stock-git","stock-dir","roster-dir"):
        p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args()
    ck("isolated_read_only_python_mode",sys.flags.isolated and sys.dont_write_bytecode)
    old,G,graph,wire,A=reviewed(a.shared.absolute(),a.stock_git.absolute(),a.stock_dir.absolute(),a.roster_dir.absolute())
    r=controls(old,G,graph,wire,A)
    print(json.dumps({"schema":"orom.lr126.property-closed-fixture-view-source-replay/1.1",
      "status":"PASS_UNIFORM_BLANK_OR_EXACT_PREDECLARED_FIXTURE_ONLY__HOST_AND_NATIVE_HELD",
      "old_author_manifest":M,"old_author_receipt":R,"old_independent_receipt":PR,
      "previous_author_controls":1444,"previous_independent_controls":155,"new_author_checks":sum(N.values()),
      "checks":dict(sorted(N.items())),"reference":r,"no_real_viewer_authentication_or_ownership_or_tenancy":True,
      "no_saves_native_ui_or_shared_integration":True,
      "worker":{"model":"GPT-6.3 Astra","effort":"Persistent","configuration_only":True}},
      sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
