#!/usr/bin/env python3
"""Preflight controls. Standard library only, detached scratch and synthetic receipts only."""
import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
import preflight as p
from model import Rehearsal, Refused, FALSE_PREIMAGE, START_VETO

COUNT={"source":0,"transactions":0,"model":0}
def check(ok,label,group):
    if not ok:
        raise RuntimeError(f"{group}: {label}")
    COUNT[group]+=1

def refuse(f,args,why,group,**kwargs):
    try:
        f(*args,**kwargs)
    except (Refused,OSError) as e:
        check(not why or why in str(e),str(e),group)
    else:
        check(False,"unexpectedly accepted "+why,group)

def run(action,bundle,*args, program=None):
    return subprocess.run([sys.executable,"-IB",str(program or HERE/"preflight.py"),action,
                           "--bundle",str(bundle),*map(str,args)],
                          capture_output=True,check=False,timeout=20)

@contextmanager
def temp():
    with tempfile.TemporaryDirectory(prefix="orom-compose.",dir="/tmp") as leaf:
        yield Path(leaf)

def test_source(bundle,old):
    pre,trace,held,expected=p.outputs(bundle)
    data=p.lock()
    check(p.sha((HERE/"upstream.lock.json").read_bytes())==p.LOCK_HASH,"exact independent lock", "source")
    check(sum(len(x["files"]) for x in data["components"].values())==68,"68 exact component members","source")
    check(sum(y["bytes"] for x in data["components"].values() for y in x["files"].values())==907415,
          "full exact source corpus size","source")
    check(len(pre["relational_preimages"])==31 and all(v["candidate_lines"] for v in pre["relational_preimages"].values()),
          "every cross-lane semantic witness has exact raw context","source")
    check(len(trace["scenario_traces"])==4 and sum(map(len,trace["scenario_traces"].values()))==47,
          "four closed deterministic cross-lane scenarios (47 events)", "source")
    check(len(held["holds"])==8 and all(x["status"]=="HOLD" for x in held["holds"].values()),"eight held authority axes","source")
    for k in ("native","active_runtime","gameplay_permitted"):
        check(pre[k] is False,"incorrect upward claim "+k,"source")
    for k in ("engine_started","connects_network","writes_player_saves","plays_audio","gameplay_permitted"):
        check(trace[k] is False,"source fixture claims side effect "+k,"source")
    for action,rc in (("inspect",0),("demo",0),("integration",2)):
        result=run(action,bundle)
        check(result.returncode==rc and result.stderr==b"",f"CLI {action} fails across exact package","source")
        body=json.loads(result.stdout)
        check(body["seal_sha256"]==p.sha(expected["seal.json"]),"deterministic seal from "+action,"source")
        check(body["holds"]["integration_ready"] is False,"gate must remain held for "+action,"source")
    with temp() as t:
        b=t/"bundle"
        shutil.copytree(bundle,b)
        held_moved=b/"dialogue-hold"
        (b/"dialogue").rename(held_moved)
        check(run("stage",b,"--scratch",t/"impossible","--opt-in-source-rehearsal").returncode==1,
              "missing component fails whole stage before any output","source")
        check(set(os.listdir(t))=={"bundle"},"partial input did not stage anything","source")
        held_moved.rename(b/"dialogue")
        for group,path in (("village","game/village_start_adapter.gd"),("dialogue","dialogue_host_bridge.gd"),
                           ("menu","game/lr099_startup/startup_flow.gd"),("lan","game/lr099/lan_group_session.gd"),
                           ("base","game/world_save.gd")):
            n=b/group/path
            original=n.read_bytes()
            n.write_bytes(b"X"+original[1:])
            r=run("demo",b)
            check(r.returncode==1 and (group+"/"+path).encode() in r.stderr,
                  "single wrong byte refuses "+group,"source")
            if group in old:
                n.write_bytes(old[group].read_bytes())
                check(run("demo",b).returncode==1,"genuine earlier component mix rejected "+group,"source")
            n.write_bytes(original)
        injected=b/"lan"/"v1"
        injected.mkdir()
        check(run("inspect",b).returncode==1,"extra directory not silently tolerated","source")
        injected.rmdir()
        member=b/"menu"/"source-receipt.json"
        imported=t/"same.bin"; imported.write_bytes(member.read_bytes())
        same=member.read_bytes()
        member.unlink(); member.symlink_to(imported)
        check(run("inspect",b).returncode==1,"symlink refuses even when exact bytes","source")
        member.unlink(); os.link(imported,member)
        check(run("inspect",b).returncode==1,"hardlink refuses even when exact bytes","source")
        member.unlink(); member.write_bytes(same)
        check(run("inspect",b).returncode==0,"all mutations restored exact paused bundle","source")
        surrogate=t/"copied-program";surrogate.mkdir()
        for name in ("preflight.py","model.py","upstream.lock.json"):
            shutil.copyfile(HERE/name,surrogate/name)
        lock=surrogate/"upstream.lock.json"
        lock.write_bytes(lock.read_bytes()+b" ")
        check(run("inspect",b,program=surrogate/"preflight.py").returncode==1,
              "forged portable lock cannot approve itself","source")
        shutil.copyfile(HERE/"upstream.lock.json",lock)
        program=surrogate/"model.py"
        program.write_bytes(program.read_bytes()+b" ")
        check(run("inspect",b,program=surrogate/"preflight.py").returncode==1,
              "altered rehearsal model cannot certify its own evidence","source")

def test_transaction(bundle):
    exact=p.outputs(bundle)[3]
    with temp() as t:
        for state in ("inspect","demo","integration"):
            run(state,bundle)
        check(not os.listdir(t),"all read commands leave independent scratch empty","transactions")
        check(run("stage",bundle,"--scratch",t).returncode==1 and not os.listdir(t),
              "stage requires explicit rehearsal opt-in","transactions")
        wrong=t/"project.godot"
        wrong.write_text("not a real or playable project")
        check(run("stage",bundle,"--scratch",t,"--opt-in-source-rehearsal").returncode==1 and
              set(os.listdir(t))=={"project.godot"},"guard refuses worktree-like/nonempty scratch","transactions")
        wrong.unlink()
        alias=t.parent/(t.name+"x")
        alias.symlink_to(t)
        try:
            check(run("stage",bundle,"--scratch",alias,"--opt-in-source-rehearsal").returncode==1
                  and not os.listdir(t),"guard refuses scratch alias","transactions")
        finally:
            alias.unlink()
        os.chmod(t,0o755)
        try:
            check(run("stage",bundle,"--scratch",t,"--opt-in-source-rehearsal").returncode==1
                  and not os.listdir(t),"non-private scratch refuses","transactions")
        finally:
            os.chmod(t,0o700)
        old=p.write_exclusive
        calls=[]
        def broken(*args):
            calls.append(args[0].name)
            if len(calls)==2:
                raise OSError("fixture interrupt before rename")
            return old(*args)
        p.write_exclusive=broken
        try:
            refuse(p.transactional,("stage",t,bundle,exact,True),"interrupt","transactions")
        finally:
            p.write_exclusive=old
        check(len(calls)==2 and not os.listdir(t),"mid-stage write failure removes temporary state","transactions")
        old_outputs=p.outputs
        p.outputs=lambda _: (None,None,None,exact|{"mutated":b"x"})
        try:
            refuse(p.transactional,("stage",t,bundle,exact,True),"source changed","transactions")
        finally:
            p.outputs=old_outputs
        check(not os.listdir(t),"source identity replay fails before any publish rename","transactions")
        result=run("stage",bundle,"--scratch",t,"--opt-in-source-rehearsal")
        check(result.returncode==0 and set(os.listdir(t))=={p.ACTIVE},"single atomic source evidence publication","transactions")
        check({x.name:x.read_bytes() for x in (t/p.ACTIVE).iterdir()}==exact,"all staged bytes and only JSON evidence","transactions")
        check(run("verify",bundle,"--scratch",t).returncode==0,"same exact sealed plan verifies","transactions")
        check(run("stage",bundle,"--scratch",t,"--opt-in-source-rehearsal").returncode==1,"refuse overwrite of stage","transactions")
        check(run("rollback",bundle,"--scratch",t).returncode==1,"retirement requires explicit opt-in","transactions")
        (t/p.ACTIVE/"trace.json").write_bytes(b"tampered")
        check(run("verify",bundle,"--scratch",t).returncode==1,"tampered trace cannot verify","transactions")
        check(run("rollback",bundle,"--scratch",t,"--opt-in-source-rehearsal").returncode==1 and
              set(os.listdir(t))=={p.ACTIVE},"tamper trigger no destructive retirement","transactions")
        (t/p.ACTIVE/"trace.json").write_bytes(exact["trace.json"])
        check(run("rollback",bundle,"--scratch",t,"--opt-in-source-rehearsal").returncode==0 and
              set(os.listdir(t))=={p.RETIRED},"complete atomic rollback to inactive, original stage absent","transactions")
        check({x.name:x.read_bytes() for x in (t/p.RETIRED).iterdir()}==exact,
              "retired audit keeps every exact sealed byte","transactions")
        check(run("verify",bundle,"--scratch",t).returncode==1 and
              run("stage",bundle,"--scratch",t,"--opt-in-source-rehearsal").returncode==1,
              "closed scratch cannot be silently re-used","transactions")

def test_model():
    for key in p.holds():
        b=Rehearsal()
        b.solo_prepare(2,"new_game","OROM-world-v2-slot-01.save",p.slot())
        refuse(b.solo_admit,(2,"OROM-world-v2-slot-01.save",p.slot()),"before attach","model",**(p.holds()|{key:False}))
        check(b.phase=="solo_prepared" and not b.enabled,"discard malformed pre-attach footprint","model")
    for bad in ("OROM-world-v2.save","OROM-world-v2-slot-09.save","/tmp/OROM-world-v2-slot-02.save",
                "orom-world-v2-slot-01.save","OROM-world-v2-slot-01.save.tmp","OROM-world-v2-slot-01.save/"):
        refuse(Rehearsal().solo_prepare,(4,"new_game",bad,p.slot()),"verified empty numbered","model")
    b=Rehearsal()
    b.solo_prepare(4,"new_game","OROM-world-v2-slot-05.save",p.slot())
    for bad in ("OROM-world-v2-slot-06.save","user://OROM-world-v2-slot-05.save",None,5):
        refuse(b.solo_admit,(4,bad,p.slot()),"different canonical slot","model",**p.holds())
    for wrong in ("b"*64,1,FALSE_PREIMAGE):
        refuse(b.solo_admit,(4,"OROM-world-v2-slot-05.save",p.slot(reservation=wrong)),
               "reservation","model",**p.holds())
    check(b.phase=="solo_prepared" and not b.enabled,"byte-identical rebounds do not consume original reservation",
          "model")
    b.solo_admit(4,"OROM-world-v2-slot-05.save",p.slot(),**p.holds())
    check(b.phase=="held_new" and b.save_lease[2]=="OROM-world-v2-slot-05.save","only exact canonical and reservation enter held fixture","model")
    for wrong in (FALSE_PREIMAGE,1,"not-a-nonce"):
        refuse(Rehearsal().solo_prepare,(4,"new_game","OROM-world-v2-slot-01.save",p.slot(reservation=wrong)),
               "unique reservation","model")
    for key in ("exclusive","verified","baseline_only"):
        refuse(Rehearsal().solo_prepare,(4,"new_game","OROM-world-v2-slot-01.save",p.slot()|{key:1}),
               "proof","model")
    for reason in START_VETO:
        b=Rehearsal();b.open_lan(1);b.lobby(1,p.lan(1));b.start_intent(1,2)
        refuse(b.lobby,(1,p.lan(1,reason=reason,start=3)),"exact dispatched","model")
        b.lobby(1,p.lan(1,reason=reason,start=2))
        check(b.start_ticket==0 and b.room[-1]=="lobby","right veto is retryable "+reason,"model")
    g=Rehearsal();g.open_lan(4);g.lobby(4,p.lan(4,host=False))
    for malformed in (p.lan(5,host=False),p.lan(4,"started","",host=False),
                      p.lan(4,"start_held","source_start_validated_gameplay_held",revision=5,host=False),
                      p.lan(4,"start_pending","waiting_for_source_start_votes",revision=6,host=False),
                      p.lan(4,"start_pending","waiting_for_source_start_votes",revision=5,host=False)|{"epoch":3},
                      p.lan(4,"lobby","",host=False)|{"gameplay_permitted":1}):
        refuse(g.lobby,(4,malformed),"","model")
        check(g.room[-1]=="lobby" and not g.enabled and not g.save_lease,"falsified snapshot cannot advance guest","model")
    g.lobby(4,p.lan(4,"start_pending","waiting_for_source_start_votes",revision=5,host=False))
    guest_held=p.lan(4,"start_held","source_start_validated_gameplay_held",revision=5,host=False)
    g.lobby(4,guest_held)
    check(g.room[-1]=="start_held" and not g.enabled and not g.save_lease,"actual source success no world authority","model")
    refuse(g.lobby,(4,guest_held),"previous exact preparation","model")
    g.shutdown("fixture_close")
    refuse(g.lobby,(4,guest_held),"wrong route","model")
    b=Rehearsal();b.open_lan(7);b.lobby(7,p.lan(7,host=False,ready=False))
    req=dict(generation=1,room_id="0123456789abcdef",epoch=2,revision=4,local_peer_id=2,ready=True)
    b.ready_intent(7,req,8)
    for related in (req|{"epoch":3},req|{"ready":1},req|{"revision":5},req|{"room_id":"1123456789abcdef"}):
        refuse(b.ready_failed,(7,related,8,"exact_attempt_timed_out"),"stale","model")
    b.ready_failed(7,req,8,"exact_attempt_timed_out")
    check(b.pending_ready is None and not b.room[4][1][2],"timeout is not Ready acknowledgement","model")
    refuse(b.ready_intent,(7,req,8),"stale local dispatch","model")
    b.ready_intent(7,req,9)
    refuse(b.ready_failed,(7,req,8,"adapter_dispatch_failed"),"stale","model")
    check(b.pending_ready[0]==9,"same tuple retry keeps new local nonce from old failure","model")
    b.ready_failed(7,req,9,"adapter_dispatch_failed")
    check(b.pending_ready is None,"exact new retry may receive matching failure","model")
    t=Rehearsal();t.open_lan(13);t.lobby(13,p.lan(13));t.start_intent(13,14)
    t.lobby(13,p.lan(13,reason="source_start_deferred",start=14))
    refuse(t.start_intent,(13,14),"current local host","model")
    t.start_intent(13,15)
    refuse(t.lobby,(13,p.lan(13,reason="source_start_deferred",start=14)),"exact dispatched","model")
    t.lobby(13,p.lan(13,revision=5,ready=False))
    check(t.start_ticket==0,"same-epoch roster Ready change retires old Start","model")
    t.lobby(13,p.lan(13,revision=6,ready=True))
    refuse(t.lobby,(13,p.lan(13,"start_pending","waiting_for_source_start_votes",revision=7,start=15)),
           "exact bridge start attempt","model")
    t.start_intent(13,16)
    t.lobby(13,p.lan(13,"start_pending","waiting_for_source_start_votes",revision=7,start=16))
    check(t.room[-1]=="start_pending","new monotonic exact host Start may prepare after cohort recovery","model")
    s=Rehearsal()
    s.solo_prepare(20,"continue_game","OROM-world-v2.save",p.slot("stock_valid","2"*64,False))
    refuse(s.solo_admit,(20,"OROM-world-v2.save",p.slot("stock_valid","2"*64,True)),"resident/lease preimage","model",**p.holds())
    refuse(s.solo_admit,(20,"OROM-world-v2.save",p.slot("stock_valid","2"*64,False)|{"exclusive":1}),"resident/lease preimage","model",**p.holds())
    refuse(s.solo_admit,(20,"OROM-world-v2-slot-01.save",p.slot("stock_valid","2"*64,False)),"different canonical slot","model",**p.holds())
    s.solo_admit(20,"OROM-world-v2.save",p.slot("stock_valid","2"*64,False),**p.holds())
    s.finish_continue(20,"stock_restored","2"*64)
    s.caption_prepare(21,True,"p0",True)
    s.caption_commit(21,True,"p0",True,True)
    refuse(s.caption_prepare,(21,True,"p0",True),"locally attested","model")

def main():
    cli=argparse.ArgumentParser()
    cli.add_argument("--bundle",type=Path,required=True)
    for name in ("menu","lan","dialogue"):
        cli.add_argument("--old-"+name,type=Path)
    a=cli.parse_args()
    old={n:getattr(a,"old_"+n) for n in ("menu","lan","dialogue") if getattr(a,"old_"+n)}
    test_source(a.bundle,old)
    test_transaction(a.bundle)
    test_model()
    print(json.dumps({"checks":COUNT,"total":sum(COUNT.values()),"inputs":68,"model_traces":4,
                       "native":False,"integration_ready":False,"godot_started":False},sort_keys=True,indent=2))

if __name__=="__main__":
    main()

