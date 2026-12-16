#!/usr/bin/env python3
"""Independent LR-102 dialogue source review. Never starts engine or loads voice assets."""
import argparse
from collections import Counter
import hashlib
from itertools import product
import json
import os
from pathlib import Path
import re
import subprocess
import sys

BASE_COMMIT="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
RATES=("light","dry","fog","rain","wind","approach")
REVIEW_ALLOWLIST={
    "README.md","audit_baseline.py","check_native_contract.gd","contextual_dialogue.py",
    "corpus.tg.json","dialogue_context_native.gd","dialogue_host_bridge.gd","generate_native_trace.py",
    "native-trace.json","source-evidence.json","source-lock.json","source-parser-receipt.json","test_contextual_dialogue.py",
}
WET=400
CLOCK_LIMIT=9000000000
LEGACY_LICENSE="https://creativecommons.org/licenses/by-nc/4.0/"


def need(ok, name):
    if not ok:
        raise ValueError(name)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git(raw):
    return hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()


def state(**kw):
    row=dict(intent="talk",actor="farzona",to="player",audience="p0",site="lake",place="shore",
             minute=940,rain=0,wind=120,fog=0,approaching=False,mood="calm",activity="view",
             actor_state="ready",to_state="ready",distance_mm=800,audience_mm=1100,
             same_space=True,line_clear=True,observer_clear=True,shelter_open=False,
             hazard="none",event_id=0,event_age_ms=0,turn=0)
    row.update(kw)
    return row


def check_silent(row,wanted=None):
    need(row.get("ok") is False and row.get("action")=="silence"
         and (wanted is None or row["reason"]==wanted),f"expected {wanted or 'silence'}: {row}")
    need("text" not in row and "voice_path" not in row,"denial carried media")


def give(d,frame,t):
    q=d.propose(frame,t,authority=True)
    need(q.get("ok") and q.get("action")=="offer" and "text" not in q and "voice_path" not in q,
         f"offer wrong: {q}")
    r=d.commit(q["token"],frame,t+1,authority=True,ready=True)
    need(r.get("ok") and r.get("action")=="subtitle",f"subtitle wrong: {r}")
    need(r["voice_available"] is False and r["voice_path"]=="" and r["voice_seconds"]==0,
         "unexpected voice entitlement")
    need(r["speaker_id"]==frame["actor"] and not set("{}").intersection(r["text"]),"unproved speaker or template")
    return r


def independent_sources(root,base,doc):
    lock=json.loads((root/"source-lock.json").read_bytes())
    need(lock["baseline_commit"]==BASE_COMMIT,"nonexact baseline")
    n=0
    for rel,b in lock["checked_files"].items():
        q=base/rel; raw=q.read_bytes()
        need(not q.is_symlink() and len(raw)==b["bytes"] and sha(raw)==b["sha256"] and git(raw)==b["git_blob"],rel)
        n+=1
    orig=json.loads((base/"assets/dialogue/tg.json").read_bytes())
    lake_source=(base/"game/living_world.gd").read_text()
    lake=re.search(r"const PEOPLE := \[([^\n]*)\]",lake_source)[1]
    actors={x:{"name":orig["actors"][x]["name"],"site":"lake","profile":orig["actors"][x]["profile"],
               "job":"","relative":"","family":"","job_tg":""} for x in json.loads("["+lake+"]")}
    houses={}
    for fname, site in (("village_residents.gd","village"),("rural_profiles.gd",None)):
        for line in (base/"game"/fname).read_text().splitlines():
            if not re.match(r'\s*\{"id":"\w+","name":',line):
                continue
            scalar=dict(re.findall(r'"([a-z_]+)":"([^"]+)"',line))
            aid=scalar["id"]
            need(aid not in actors,"duplicate source actor")
            actors[aid]=dict(name=scalar["name"],site=site or scalar["site"],profile=scalar["voice"],
                job=scalar.get("job",""),relative=scalar["relative"],family=scalar["family"],
                job_tg=scalar.get("job_name",""))
            houses[aid]=scalar["home"]
    need(actors==doc["actors"],"actor fact substitution")
    for a,b in ((aid,v["relative"]) for aid,v in actors.items() if v["relative"]):
        need(houses[a]==houses[b] and actors[b]["relative"]==a,"unproved house relation")
    historical=json.loads((base/"assets/audio/speech.json").read_bytes())
    need(historical["license"]==LEGACY_LICENSE and len(historical["clips"])==121,"audio provenance mismatch")
    byname={r["id"]:r["text"] for topic in orig["topics"].values() for r in topic}
    lexical=0
    for r in doc["rules"]:
        if "legacy" not in r:
            continue
        i=r["legacy"]
        need(r["text"]==byname[i],"different lexical item")
        for band,v in doc["legacy_references"]["exact_clip_identifiers"][i].items():
            f=band+"/"+i+".ogg"
            need(v["sha256"]==historical["clips"][f]["sha256"]
                and v["text_sha256"]==historical["clips"][f]["text_sha256"]==sha(r["text"].encode()),f)
            lexical+=1
    return n,actors,lexical


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate",type=Path,required=True)
    p.add_argument("--baseline",type=Path)
    p.add_argument("--parser-dir",type=Path,required=True)
    args=p.parse_args()
    root=args.candidate.resolve(strict=True)
    base=args.baseline.resolve(strict=True) if args.baseline else root.parent/"upstream"
    need({q.name for q in root.iterdir()}==REVIEW_ALLOWLIST,"wrong review file set")
    before={q.name:(len(q.read_bytes()),sha(q.read_bytes())) for q in root.iterdir()}
    source_runs={}
    for opts in ("-IB","-OB"):
        run=subprocess.run([sys.executable,opts,"test_contextual_dialogue.py"],cwd=root,check=True,capture_output=True)
        source_runs[opts]=int(re.search(rb"Ran (\d+) tests",run.stdout+run.stderr)[1])
    for script,args2,result in (
        ("audit_baseline.py",["--baseline",str(base)],"source-evidence.json"),
        ("generate_native_trace.py",[],"native-trace.json"),
    ):
        run=subprocess.run([sys.executable,"-IB",script,*args2],cwd=root,check=True,capture_output=True)
        need(run.stdout==(root/result).read_bytes(),f"exact replay differs: {script}")
    parsed=json.loads((root/"source-parser-receipt.json").read_bytes())
    need(not parsed["godot_typecheck_or_runtime_executed"],"impossible Godot receipt")
    need({f:h[1] for f,h in before.items() if f.endswith(".gd")}==parsed["files"],"parser scope pin")
    ps=subprocess.run([sys.executable,"-B",str(args.parser_dir/"bin/gdparse"),*sorted(parsed["files"])],
                      env=os.environ|{"PYTHONPATH":str(args.parser_dir),"PYTHONDONTWRITEBYTECODE":"1"},
                      cwd=root,capture_output=True,check=True)
    sys.path.insert(0,str(root))
    from contextual_dialogue import Dialogue,default_corpus,SCHEMA
    corpus=default_corpus()
    raw=json.loads((root/"corpus.tg.json").read_bytes())
    native=(root/"dialogue_context_native.gd").read_text()
    bridge=(root/"dialogue_host_bridge.gd").read_text()
    need(re.search(r'const PIN := "([0-9a-f]{64})"',native)[1]==before["corpus.tg.json"][1],
         "native policy corpus pin")
    for source in (native,bridge):
        need(not re.search(r"@rpc|AudioStream|voice_requested|HTTPClient|WebSocket|OS\.execute",source),
             "network/audio/runtime escape in handoff source")
    need('"voice_available":false,"voice_path":""' in native,"native source permits voice")
    pin_count,expected,lexical=independent_sources(root,base,raw)
    weather_counts=Counter()
    for rain,fog,wind,approach in product((0,1,399,400,1000),(0,549,550,1000),(0,729,730,1000),(False,True)):
        f=state(intent="ask_weather",rain=rain,fog=fog,wind=wind,approaching=approach)
        if rain>=WET:
            grade="rain"
        elif fog>=550:
            grade="fog"
        elif wind>=730:
            grade="wind"
        elif approach:
            grade="approach"
        elif rain:
            grade="light"
        else:
            grade="dry"
        row=give(Dialogue(corpus),f,0)
        need(row["id"]=="d102_weather_"+grade,f"weather priority wrong: {f}: {row}")
        need(not (rain>0 and "намеборад" in row["text"]),f"reported dry in precipitation: {f}")
        weather_counts[grade]+=1
    family=0
    for a,v in expected.items():
        if not v["relative"]:
            continue
        mate=v["relative"]
        for min_,rain,tag in ((300,0,"morning"),(660,0,"day"),(1020,0,"evening"),(840,400,"rain")):
            d=Dialogue(corpus)
            x=state(intent="family_open",actor=a,to=mate,site=v["site"],place="home",activity="family_time",
                    minute=min_,rain=rain)
            y=give(d,x,0)
            need(y["speaker"]==v["name"] and y["next_intent"]=="family_answer",str(y))
            end=y["expires_ms"]
            z={**x,"intent":"family_answer","actor":mate,"to":a,"turn":y["token"]}
            check_silent(d.propose(z,end+249,authority=True),"no_live_turn")
            for mismatch in ({**z,"audience":"p1"},{**z,"actor":a,"to":mate},{**z,"turn":y["token"]+700}):
                check_silent(d.propose(mismatch,end+250,authority=True))
            done=give(d,z,end+251)
            need(done["speaker"]==expected[mate]["name"] and done["id"]=="d102_family_"+tag+"_answer",str(done))
            check_silent(d.propose(z,done["expires_ms"]+300,authority=True),"no_live_turn")
            family+=1
    unknown=0
    for kw in (dict(intent="quiet"),dict(intent=" TALK "),dict(intent="занг"),dict(actor="unknown"),
               dict(site="lub"),dict(activity="helicopter"),dict(to="farzona"),dict(audience="p4"),
               dict(event_id=3),dict(rain=True),dict(observer_clear=1),dict(distance_mm=100001)):
        d=Dialogue(corpus)
        check_silent(d.propose(state(**kw),1,authority=True),"invalid_context")
        unknown+=1
    for uid,u in expected.items():
        if not u["job"]:
            check_silent(Dialogue(corpus).propose(state(intent="ask_work",actor=uid,site=u["site"]),1,authority=True),
                         "no_relevant_rule")
            unknown+=1
    d=Dialogue(corpus)
    house=state(intent="family_open",actor="bog_rustam",to="bog_mavluda",site="bogiston",place="home",
                activity="family_time",minute=420)
    q=give(d,house,1000)
    alternate={**house,"actor":"bog_said","to":"bog_zebo"}
    check_silent(d.propose(alternate,20999,authority=True),"ambient_quiet")
    give(d,alternate,21001)
    d=Dialogue(corpus)
    talk=state(intent="ask_work",actor="bog_rustam",site="bogiston")
    x=give(d,talk,1000)
    check_silent(d.propose(talk,36000,authority=True),"repeat_suppressed")
    give(d,talk,36001)

    slots_checked=0
    for a,b in product(("p0","p1","p2","p3"),repeat=2):
        d=Dialogue(corpus)
        first=state(audience=a)
        offer=d.propose(first,1000,authority=True)
        if a!=b:
            z=d.commit(offer["token"],{**first,"audience":b},1001,authority=True,ready=False)
            check_silent(z,"wrong_audience")
        prior=d.commit(offer["token"],first,1002,ready=True,authority=True)
        need(prior["audience"]==a and prior["token"]==offer["token"],"lost rightful offer")
        warning={**first,"audience":b,"intent":"warning","hazard":"stone","event_id":4,"event_age_ms":70}
        if a!=b:
            check_silent(d.propose(warning,1020,authority=True),"speech_busy")
            check_silent(d.cancel(prior["token"],"range_lost",1021,audience=b,authority=True),"stale_cancellation")
            need(d.active["audience"]==a and d.active["token"]==prior["token"],"cross audience state changed")
            correct=d.cancel(prior["token"],"range_lost",1022,audience=a,authority=True)
            need(correct["audience"]==a and correct["token"]==prior["token"],"correct cancel unavailable")
        else:
            earlier=give(d,warning,1020)
            need(earlier["audience"]==a and earlier["replace_token"]==prior["token"]
                 and earlier["replace_audience"]==a,"same audience cannot preempt")
        slots_checked+=1

    saved={"schema":SCHEMA,"records":[]}
    now=Dialogue(corpus)
    work=state(intent="ask_work",actor="bog_rustam",site="bogiston")
    q=now.propose(work,1000,authority=True)
    for t in (0,1000,1350):
        need(not now.load_state(saved,t,authority=True),"backward or live offer restore")
    line=now.commit(q["token"],work,1001,ready=True,authority=True)
    for t in (0,1001,line["expires_ms"]-1):
        need(not now.load_state(saved,t,authority=True),"backward or live caption restore")
    need(now.load_state(saved,line["expires_ms"],authority=True),"non-live monotonic restore refused")
    check_silent(now.propose(work,line["expires_ms"]-1,authority=True),"invalid_context")
    check_silent(now.propose(work,line["expires_ms"],authority=True),"repeat_suppressed")
    d=Dialogue(corpus)
    event=state(intent="warning",hazard="stone",event_id=501,event_age_ms=60)
    issued=give(d,event,3000)
    t=issued["expires_ms"]
    need(d.load_state(saved,t,authority=True),"restoring after incident failed")
    check_silent(d.propose(event,t,authority=True),"incident_already_spoken")
    check_silent(d.propose({**event,"event_id":502},t+10,authority=True),"incident_channel_cooldown")
    d=Dialogue(corpus)
    opened=give(d,house,100)
    need(d.load_state(saved,opened["expires_ms"],authority=True),"restoring after family caption failed")
    check_silent(d.propose(alternate,opened["expires_ms"],authority=True),"ambient_quiet")
    need(Dialogue(corpus).load_state(saved,0,authority=True),"fresh clock zero restore refused")
    after={q.name:(len(q.read_bytes()),sha(q.read_bytes())) for q in root.iterdir()}
    need(before==after,"candidate modified during peer review")
    print(json.dumps({
        "base_commit":BASE_COMMIT,"file_hashes":{k:v[1] for k,v in before.items()},
        "candidate_files":len(before),"candidate_bytes":sum(v[0] for v in before.values()),
        "actor_facts":len(expected),"authored_households":len([x for a,x in expected.items() if a<x["relative"]]),
        "authored_cases_replayed":source_runs,"exact_baseline_blobs":pin_count,
        "candidate_rules":len(raw["rules"]),"exact_old_caption_manifest_rows":lexical,
        "native_trace_prepared_ops":len(json.loads((root/"native-trace.json").read_bytes())["cases"]),
        "weather_threshold_cases":dict(weather_counts),"family_prompt_answers":family,
        "unknown_or_no_relevant_intent_cases":unknown,"ambient_and_semantic_rate_boundaries":4,
        "audience_ordered_slot_cases":slots_checked,
        "same_audience_interruption":True,
        "different_audience_interruption_or_cancel_refused":True,
        "same_instance_restore_rewinds_clock":False,
        "live_offer_and_caption_restore_refused":True,
        "same_instance_restore_preserves_incident_ambient_repeat_gates":True,
        "native_sources_parsed":len(parsed["files"]),
        "source_rating":"PASS",
        "audio_files_opened":0,"native_execution":False,"runtime_integration":False
    },ensure_ascii=False,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
