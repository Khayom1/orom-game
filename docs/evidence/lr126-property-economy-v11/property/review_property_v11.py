#!/usr/bin/env python3
"""Independent exact LR-126 property v1.1 read contract; trusted fixtures only."""
import argparse
from copy import copy,deepcopy
from dataclasses import replace
from hashlib import sha256
import json
from pathlib import Path
import runpy
import sys

A="f1303195df6c693c1fcf88ab0bb1af7d7cd33ecc18c52fe2778b2566c048ccd0"
SRC="a8d097be9a33db0b995b753b244d76076c296214b4cd9f93ee9a345847d3484e"
R="8cb6e6f9906a39ecaa5b0c56549a310f6998e3a354d5ee55b5c31cc9dae3387f"
O="6ba83cdc573e45e085e586d1467f36d9de1ecc1872ffc4f9520dcf83b14e65f9"
P="e843f3f6ea82f878af0fbf80dc6b317e0cc53df3586a398961acab1edec5f8d4"
OR="2d27f6e2d9fe92909ea7fc7d78e8d3495faec23b5708b483731e99f7bf708c8c"
PR="8b9719bacb96f5308436afb46e2ec6a4f8f534c21e03a55d117efb5b634744e5"
CHECK=[]

def c(name,value):
    if not value:raise ValueError(name)
    CHECK.append(name)

def h(b):
    return sha256(b).hexdigest()

def freeze(d,expected,name,receipt,has_sums):
    mf=(d/"freeze-manifest.json").read_bytes()
    if h(mf)!=expected:raise ValueError("manifest")
    files=json.loads(mf)["files"];extras={"freeze-manifest.json"}
    if has_sums:
        extras.add("SHA256SUMS")
        sums={b:a for a,b in (l.split() for l in (d/"SHA256SUMS").read_text().splitlines())}
        if sums!={k:v["sha256"] for k,v in files.items()}|{"freeze-manifest.json":expected}:raise ValueError("checksums")
    if {p.name for p in d.iterdir()}!=set(files)|extras:raise ValueError("exact seal inventory")
    for k,r in files.items():
        p=d/k;raw=p.read_bytes()
        if p.is_symlink() or (len(raw),h(raw))!=(r["bytes"],r["sha256"]):raise ValueError("seal file")
    if files[name]["sha256"]!=receipt:raise ValueError("seal receipt")
    return json.loads((d/name).read_bytes())

def read_card(a,hand,name,*,scope=None,asset=None,reader=None,permit=None,observation=None):
    d=hand.cases[name]
    return a.classify_draft(hand.subject,d.scope if scope is None else scope,d.asset if asset is None else asset,
               d.observation if observation is None else observation,
               reader=hand.reader if reader is None else reader,permit=d.permit if permit is None else permit)

def review(a,old,G,g,raw):
    draft=a.prepare_draft_test_fixture(); sibling=a.prepare_draft_test_fixture()
    archive=a.prepare_archive_test_fixture(g,raw); sibling_archive=a.prepare_archive_test_fixture(g,raw)
    blank={"schema":a.SCHEMA,"status":"not_disclosed","source_class":None,"effects":dict(old.EFFECTS)}
    joint=draft.cases["joint"].asset; missing="sim126_distinct_missing"
    old_contrast=[]
    for label in ("present","unknown","not_present"):
        q=old.Scope("fixture_lr126_peer_probe","sim126_no_claim","sarband",4,31)
        actual=old.AccessObservation(q,joint,q.viewer,label); absent=old.AccessObservation(q,missing,q.viewer,label)
        old_views=(old.classify_draft(draft.subject,q,joint,actual),old.classify_draft(draft.subject,q,missing,absent))
        new_views=(a.classify_draft(draft.subject,q,joint,actual),a.classify_draft(draft.subject,q,missing,absent))
        c("old nonholder distinction then equal new blank "+label,
          [r["status"] for r in old_views]==["own_access_observation_only","not_disclosed"] and
          new_views==(blank,blank) and old_views[0]["viewer_title_claim"] is None)
        old_contrast.append([label,old_views[0]["status"],old_views[1]["status"]])
    card=archive.cases["bahrom_historic"]
    old_self=replace(card.scope,name="fixture_lr125_peer_archival")
    c("earlier caller-supplied archival viewer key can select only inert category; bare new query blank",
      old.historical_car_category(archive.subject,old_self,card.asset)["status"]=="historical_own_personal_reference_only" and
      a.historical_car_category(archive.subject,old_self,card.asset)==blank and
      a.historical_car_category(archive.subject,old_self,missing)==blank and
      a.historical_home(old_self,archive.subject)==blank)
    c("bounded fixed cookbook: twelve draft and six archive cards, distinct reader and fresh subjects",
      len(draft.cases)==len(sibling.cases)==12 and len(archive.cases)==len(sibling_archive.cases)==6 and
      draft.subject is not sibling.subject and archive.subject is not sibling_archive.subject and
      draft.reader is not sibling.reader and len({r.permit for r in draft.cases.values()})==12 and
      len({r.permit for r in archive.cases.values()})==6)
    d=draft.cases["personal_unknown"]; sibling_d=sibling.cases["personal_unknown"]
    for mode in (copy,deepcopy):
        for tag,cloned in (("scope",mode(d.scope)),("observation",mode(d.observation)),("permit",mode(d.permit))):
            c("cloning fixture carrier data doesn't issue rights "+mode.__name__+tag,
              read_card(a,draft,"personal_unknown",**{tag:cloned})==blank)
        try:mode(draft.reader)
        except (AttributeError,TypeError):
            clone_held=True
        else:clone_held=False
        c("ordinary reader clone unsupported before read "+mode.__name__,clone_held)
    fake=a.Permit()
    class OtherPermit(a.Permit):
        pass
    c("fresh opaque and subclass permit don't mint fixture rights",
      read_card(a,draft,"personal_unknown",permit=fake)==blank and
      read_card(a,draft,"personal_unknown",permit=OtherPermit())==blank)
    c("sibling reader or sibling card never crosses subjects",
      a.classify_draft(draft.subject,sibling_d.scope,sibling_d.asset,sibling_d.observation,reader=sibling.reader,permit=sibling_d.permit)==blank and
      a.classify_draft(sibling.subject,d.scope,d.asset,d.observation,reader=draft.reader,permit=d.permit)==blank)
    c("new sibling full independently predeclared card restricted to same synthetic semantics",
      read_card(a,sibling,"personal_unknown")==read_card(a,draft,"personal_unknown"))
    try:a.Reader(object(),draft.subject,{})
    except ValueError:forgery_held=True
    else:forgery_held=False
    c("public constructor without trusted fixture setup cannot create Reader",forgery_held)
    for mutation in (lambda:replace(d.scope,tick=d.scope.tick+1),lambda:replace(d.scope,epoch=d.scope.epoch+1),
                     lambda:replace(d.scope,viewer="sim126_holder_b"),lambda:replace(d.scope,site="bogiston")):
        c("coherent-looking scope changed without issuance",read_card(a,draft,"personal_unknown",scope=mutation())==blank)

    calls=[]
    original={key:getattr(old,key) for key in ("classify_draft","historical_home","historical_car_category")}
    def spy(name):
        def wrapped(*x,**y):
            calls.append(name)
            return original[name](*x,**y)
        return wrapped
    for k in original:setattr(old,k,spy(k))
    try:
        with_guard=[
           read_card(a,draft,"personal_unknown",asset=missing),
           read_card(a,draft,"personal_unknown",asset=joint),
           read_card(a,draft,"personal_unknown",permit=fake),
           read_card(a,draft,"personal_unknown",reader=sibling.reader),
           read_card(a,draft,"personal_unknown",scope=replace(d.scope)),
           a.classify_draft(sibling.subject,d.scope,d.asset,d.observation,reader=draft.reader,permit=d.permit),
           a.classify_draft(draft.subject,d.scope,d.asset,None,reader=draft.reader,permit=d.permit),
           a.historical_home(card.scope,archive.subject,reader=archive.reader,permit=card.permit),
           a.historical_car_category(archive.subject,card.scope,missing,reader=archive.reader,permit=card.permit),
           a.historical_car_category(archive.subject,card.scope,card.asset,reader=sibling_archive.reader,permit=card.permit),
           a.historical_car_category(sibling_archive.subject,card.scope,card.asset,reader=archive.reader,permit=card.permit),
           a.historical_car_category(archive.subject,card.scope,card.asset)]
        c("all wrong scope subject kind asset reader permit/seal cases return blank before three lookup calls",
          len(with_guard)==12 and all(v==blank for v in with_guard) and calls==[])
        q=d.scope; orig=q.tick
        try:
            object.__setattr__(q,"tick",orig+1)
            c("same scope identity but shifted time value holds before lookup",
              read_card(a,draft,"personal_unknown")==blank and calls==[])
        finally:
            object.__setattr__(q,"tick",orig)
        obs=d.observation; val=obs.current_fact
        try:
            object.__setattr__(obs,"current_fact","present")
            c("same observation identity but changed value holds before lookup",
              read_card(a,draft,"personal_unknown")==blank and calls==[])
        finally:
            object.__setattr__(obs,"current_fact",val)
        c("accepted bound read calls old classification exactly once",read_card(a,draft,"personal_unknown")["observed_presence"]=="unknown" and
          calls==["classify_draft"])
        calls.clear()
        c("before/start/final/end are separate declared cards and only interior permits a tenant label",
          [read_card(a,draft,k).get("viewer_tenure_claim") for k in ("tenant_before","tenant_start","tenant_final_included","tenant_end")]
               ==[None,"tenant","tenant",None] and calls==["classify_draft"]*4)
    finally:
        for name,fn in original.items():setattr(old,name,fn)
    pinned=[]
    for name in ("personal","personal_present","personal_unknown","joint","household","household_unproved_occupancy","public","tenant"):
        record=read_card(a,draft,name)
        d=draft.cases[name];baseline=old.classify_draft(draft.subject,d.scope,d.asset,d.observation)
        expected=dict(baseline)|{"schema":a.SCHEMA,"host_viewer_authenticated":False,"viewer_binding":"exact_predeclared_fixture_only"}
        c("positive matching predeclared class does not alter old data semantics "+name,
          record==expected and all(x is False for x in record["effects"].values()))
        pinned.append([name,record["asset_class"],record["viewer_tenure_claim"]])
    readback=a.historical_car_category(archive.subject,card.scope,card.asset,reader=archive.reader,permit=card.permit)
    c("exact archived recipient positive remains historical only",
      readback["status"]=="historical_own_personal_reference_only" and readback["host_viewer_authenticated"] is False and
      readback["current_owner_or_custody"]=="not_established_here" and all(x is False for x in readback["effects"].values()))
    r=draft.cases["tenant_start"]
    first=read_card(a,draft,"tenant_start")
    c("same immutable fixture permit is repeatable; there is no time/wall-clock or consumption claim",
      first==read_card(a,draft,"tenant_start")==read_card(a,draft,"tenant_start") and
      r.scope.tick==20 and first["host_viewer_authenticated"] is False)
    first["effects"]["may_enter"]=True
    c("fresh blank and valid output copies never alter the authorization view",
      read_card(a,draft,"tenant_start")["effects"]["may_enter"] is False and
      a.classify_draft(draft.subject,r.scope,r.asset)==blank)
    return {"old_presence_branch":old_contrast,"authorized_fixture_categories":pinned,
            "unsolicited_lookup_calls":0,"bounded_setup_sizes":[len(draft.cases),len(archive.cases)],
            "repeatable_bound_fixture_card_not_live_expiry":True,
            "trusted_recipe_not_host_gate":True,"host_viewer_authenticated":False}

def main():
    p=argparse.ArgumentParser()
    for n in ("author","shared","stock-git","stock-dir","roster-dir"):p.add_argument("--"+n,type=Path,required=True)
    o=p.parse_args();prior=o.shared/"orom-lr126-household-property-claims";peer=o.shared/"orom-lr126-household-property-claims-peer"
    curr=freeze(o.author,A,"source-replay.json",R,True)
    old=freeze(prior,O,"source-replay.json",OR,True)
    earlier=freeze(peer,P,"independent-replay.json",PR,False)
    c("all three lineage seals exact and independently recreated found contrast",
      h((o.author/"property_claims_v11.py").read_bytes())==SRC and
      curr["new_author_checks"]==162 and old["assertions"]==1444 and earlier["controls"]==155)
    loader=runpy.run_path(str(prior/"replay_property.py"),run_name="source_fixture_inputs")
    baseline,G,graph,wire=loader["verify_inputs"](o.shared,o.stock_git,o.stock_dir,o.roster_dir)
    sys.path.insert(0,str(o.author))
    import property_claims_v11 as adapter
    out=review(adapter,baseline,G,graph,wire)
    freeze(o.author,A,"source-replay.json",R,True);freeze(prior,O,"source-replay.json",OR,True)
    freeze(peer,P,"independent-replay.json",PR,False)
    c("all seals exact after independent review",True)
    print(json.dumps(dict(schema="orom.lr126.property-closed-fixture-peer/1.1",
        result="EXACT_PREDECLARED_READ_BOUNDARY_PASS__HOST_AUTH_AND_NATIVE_HOLD",author=A,source=SRC,author_receipt=R,
        original_author=O,original_peer=P,peer_count=len(CHECK),checks=CHECK,observations=out,
        mounted_or_real_auth_or_native_or_ci=False,real_property_or_save_read=False),
        indent=2,sort_keys=True))
if __name__=="__main__":main()

