#!/usr/bin/env python3
"""Independent, exact and offline-only review of LR102 composition evidence."""
from argparse import ArgumentParser
from hashlib import sha1, sha256
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory, mkdtemp
import ast
import copy
import importlib
import json
import os
import re
import shutil
import sys

PUBLIC_BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
BASE_TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
INPUT_LOCK_SHA = "822ee3af38763f88159407dbd760596b1e5e14d0a65109f01ebadeb0d9455ea8"
BASE_BLOBS = {"game/audio_manager.gd":["dd4d5818acb9606e478d8d800875dbcfe74048bb",13208],"game/dialogue.gd":["da6eda51185401c3a3f58f456108900048f5a51c",4131],"game/lan_session.gd":["dbe83464b08577d99fc98d26fded8a4f2b3e10b2",47267],"game/living_world.gd":["f1c8d8c3286ec67547f752052eb885f13cd38689",22882],"game/main.gd":["19cb08a8cc8efce90be8ea46e725f059da5745bc",46651],"game/main.tscn":["4676d2643b5b667f8dfc82d6882ecb3563c3f86c",163],"game/phone_ui.gd":["fa3423762ce782b3a55e061c2128dc4af4512600",49519],"game/player.gd":["2d4d9fcf1b2c8595a1089927ac04b037b624cadd",12101],"game/rural_layout.gd":["9365c7a890a4db64a0b497e1300f4cdf64c15c48",21327],"game/settings_panel.gd":["4c429e1159c4fa4edba2de728e49bb8263415224",9563],"game/settlement.gd":["003078c16e148d8c7c7b2734e6f79cf93f2d4276",30759],"game/touch_controls.gd":["5c6ca5d191e9beb952beb38660edcbf90ff2a78e",17203],"game/village_layout.gd":["51d23fb132b98c6f70a0fb399bcb321d4ed03a45",1747],"game/village_residents.gd":["ea66f577fcf5b2c1a9b21f68c43986a7bd81bbe6",33856],"game/world_save.gd":["18066e9479863defd7d6a8700a25ba9ec8f45153",19026],"project.godot":["c90ac9d53b1f0496f0be56d97e7eeec7ee993338",826]}
SOURCES = {
 "village":("69432eaea5f79a9b4d0a1de514861b37e6639320","6cf39e81232239a21e9c9e301780dec82e7aa3a3",
            "orom-lr102-village-candidate/village-start-v1","orom-lr102-village-peer","village-start-v1",14),
 "lan":("8ed819de6afc63da540a7e416cab421b20fa8bd9","829f5415b416c34a9a2f9b8ed1e8e868cadfe4c8",
        "orom-lr102-lan-candidate/lan-lobby-v2","orom-lr102-lan-peer","lan-lobby-v2",11),
 "menu":("326613e95d31ff640d1da04733f39d4c8b8e65f9","d6e1fbebe31386c5029f97522fe0500583fa695e",
         "orom-lr102-menu-candidate-v3","orom-lr102-menu-bridge-peer","startup-menu-v3",12),
 "dialogue":("780b96dd8d5342334182140685a2074ed3650bc8","2af86d9e5a747a902aaf7ab1daf38b79893ca69f",
             "orom-lr102-audio-candidate/dialogue-context-v2","orom-lr102-dialogue-peer","dialogue-context-v2",15),
}
PARENT="dc94cc705bf6d5be3736befb2b067abc5175affa"
PREFIX="docs/evidence/lr053-rural-assets/asset-pack/lr102/"

def need(cond, what):
    if not cond:
        raise RuntimeError(what)

def digest(body):
    return sha256(body).hexdigest()

def blob(body):
    return sha1(f"blob {len(body)}\0".encode()+body).hexdigest()

def read(path):
    need(path.is_file() and not path.is_symlink(),"nonregular input: "+str(path))
    return path.read_bytes()

def files(folder):
    return {str(p.relative_to(folder)) for p in folder.rglob("*") if p.is_file()}

def source(bundle,group,rel):
    return read(bundle/group/rel).decode("utf-8")

def body(text, name):
    match=re.search(r"^(?:static )?func "+re.escape(name)+r"\(.*?(?=^func |^static func |\Z)",text,flags=re.M|re.S)
    need(match is not None,"missing expected preimage witness: "+name)
    return match[0]

def order(text, *parts):
    index=-1
    for p in parts:
        index=text.find(p,index+1)
        need(index!=-1,"missing/reordered source witness "+p)

def inputs(package,directory,shared):
    raw=read(package/"upstream.lock.json")
    need(digest(raw)==INPUT_LOCK_SHA,"input lock changed")
    p=json.loads(raw)
    group=p["components"]
    need(set(group)==set(SOURCES)|{"base"} and
         p["receipt_cut"]=="d8eed3e95dd37abbb869b0a371568a380a96ec4b","unexpected upstream cut")
    need(group["base"]["commit"]==PUBLIC_BASE and group["base"]["tree"]==BASE_TREE,
         "selected base not exact public #90")
    need({k:[v["git_blob"],v["bytes"]] for k,v in group["base"]["files"].items()}==BASE_BLOBS,
         "base manifest diverges from independently fetched sixteen exact public Git OIDs/lengths")
    receipts={}
    for name, component in group.items():
        expected=component["files"]
        need(files(directory/name)==set(expected),"input tree files differ: "+name)
        source_count=0; peer_count=0; total=0
        for rel,pin in expected.items():
            data=read(directory/name/rel)
            need([digest(data),blob(data),len(data)]==[pin["sha256"],pin["git_blob"],pin["bytes"]],
                 "input bytes mismatch "+name+"/"+rel)
            total+=len(data)
            if name=="base":
                continue
            c,t,d,peer,prefix,count=SOURCES[name]
            need((component["commit"],component["tree"],component["parent"],component["prefix"],len(expected))
                 ==(c,t,PARENT,PREFIX+prefix+"/",count),"selected remote-cut identity differs: "+name)
            is_peer=Path(rel).name.startswith("independent")
            independent=shared/(peer if is_peer else d)/rel
            need(read(independent)==data,"local immutable peer/author preimage is different "+str(independent))
            source_count+=not is_peer
            peer_count+=is_peer
        receipts[name]={"commit":component["commit"],"tree":component["tree"],"files":len(expected),"bytes":total,
                        "independent_author_bytes":source_count,"independent_peer_bytes":peer_count}
    return receipts

def boundary(package,bundle):
    runtime=source(bundle,"base","game/main.gd")
    project=source(bundle,"base","project.godot")
    need('run/main_scene="res://game/main.tscn"' in project and "world_save.setup(self)" in runtime,
         "stock boot ownership witness missing")
    ws=source(bundle,"base","game/world_save.gd")
    order(body(ws,"setup"),"enabled=not game.inspection","_load_checkpoint()")
    need("game.player.enabled=true" in body(ws,"_abort_restore") and
         "game.player.enabled=true" in body(ws,"_finish_restore") and "save_now()" in body(ws,"_notification"),
         "source must preserve native setup/persist/input HOLD")
    village=source(bundle,"village","game/village_start_adapter.gd")
    lock=body(village,"lock_resident_sidecar_before_attach")
    need(all(k in lock for k in ("actor.is_inside_tree()","actor.is_node_ready()","actor.get_parent() != null",
         '"res://game/living_world.gd"','"res://game/village_residents.gd"')) and
         lock.count('actor.set("save_enabled", false)')==2,"both exact resident nodes need preattach locks")
    order(body(village,"start_from_locked_boot"),"has_checkpoint_only_resident_storage(game)",
          '_slot_status(checkpoint, save_mode)','Engine.is_in_physics_frame()','space.intersect_shape',
          '_slot_status(checkpoint, save_mode) != "empty"',"has_checkpoint_only_resident_storage(game)",
          "_placed = true","player.global_position = at")
    legacy=body(village,"_slot_status")
    need("LEGACY_LIFE_MEMORY" in legacy and "LEGACY_VILLAGE_MEMORY" in legacy and
         '"create_distinct_new_slot"' in body(village,"_checkpoint_name"),"source legacy/numbered slot boundary")
    menu=source(bundle,"menu","game/lr099_startup/startup_flow.gd")
    solo=body(menu,"present_launch")
    need("lan_" not in solo and 'return _effect("scene_handoff"' in solo and "ticket!=launch_ticket" in solo,
         "unexpected menu world-entry scope")
    order(body(menu,"present_lan"),"ticket!=lan_ticket","_bound_snapshot(raw)","epoch<membership_epoch",
          "not _same_start_cohort","room_generation = gen")
    need("_begin_launch" not in body(menu,"present_lan") and "ready_sent_revision" in menu and
         "changed_during_start" in menu,"frozen menu Ready/session fence")
    lan=source(bundle,"lan","game/lr099/lan_group_session.gd")
    need('snapshot["gameplay_permitted"] = false' in body(lan,"lobby_view") and
         'waiting_for_source_start_votes' in body(lan,"group_start") and
         'source_start_validated_gameplay_held' in body(lan,"_group_start_commit"),"LAN lobby evidence scope changed")
    caption=source(bundle,"dialogue","dialogue_host_bridge.gd")
    need("_selector.propose(" in body(caption,"prepare") and "_selector.commit(" in body(caption,"accept_offer")
         and "_selector.cancel(" in body(caption,"invalidate") and "AudioStreamPlayer" not in caption,
         "caption-only staging contract")
    need("_serial += 1" in source(bundle,"dialogue","dialogue_context_native.gd"),"native adapter serial pin")
    discovered=body(menu,"present_discovered")
    need("scan_ticket!=discovery_ticket" in discovered and "discovery_ticket = 0" in discovered,
         "terminal discovery attempt control")
    preflight_tree=ast.parse(read(package/"preflight.py"))
    model_tree=ast.parse(read(package/"model.py"))
    allowed={"argparse","fcntl","hashlib","json","os","pathlib","re","shutil","stat","sys","tempfile","dataclasses","model"}
    for tree in (preflight_tree,model_tree):
        for node in ast.walk(tree):
            if isinstance(node,ast.Import):
                need(all(n.name in allowed for n in node.names),"unexpected live runtime executable dependency")
            elif isinstance(node,ast.ImportFrom):
                need(node.module in allowed,"unexpected live runtime module")
    return ["stock setup/restore/exit acknowledged as native blockers",
            "both resident sidecars and legacy default protected; numbered New and selected Continue distinct",
            "menu and LAN v2 local route/epoch semantics and no world handoff",
            "local-only contextual caption prepare/reserve/commit/cancel; no audio",
            "no composited active engine dependency"]

def cli(package,bundle,verb,*args,expected=0):
    out=run([sys.executable,"-IB",str(package/"preflight.py"),verb,"--bundle",str(bundle),*map(str,args)],
            capture_output=True)
    need(out.returncode==expected,f"unexpected code for {verb}: {out.returncode}, {out.stderr.decode()}")
    return json.loads(out.stdout) if out.stdout else None

def independent_receipt(staged):
    need(files(staged)=={"preimages.json","trace.json","holds.json","seal.json"},"staging wrong output surface")
    seal=json.loads(read(staged/"seal.json"))
    need(seal["engine_started"] is False and seal["runtime_artifact"] is False,"staged seal claims activation")
    need({file:{"bytes":len(read(staged/file)),"sha256":digest(read(staged/file))}
          for file in files(staged)-{"seal.json"}}==seal["files"],"independent atomic readback digest mismatch")
    hold=json.loads(read(staged/"holds.json"))
    need(hold["integration_ready"] is False and hold["production_ready"] is False and
         all(v["status"]=="HOLD" for v in hold["holds"].values()) and len(hold["holds"])>=8,
         "missing integration/source limitations")
    trace=json.loads(read(staged/"trace.json"))
    need(not any(trace[k] for k in ("engine_started","gameplay_permitted","writes_player_saves","connects_network","plays_audio")),
         "trace overclaims actual activity")
    positive_outputs=[e for rows in trace["scenario_traces"].values() for e in rows if e.get("output")]
    need(positive_outputs and all(x["output"]=="caption" and x["playback"] is False for x in positive_outputs),
         "trace actual output must be caption-only fixture")
    pre=json.loads(read(staged/"preimages.json"))
    need(pre["base"]==PUBLIC_BASE and pre["lock_sha256"]==INPUT_LOCK_SHA and pre["stock_files_untouched"] is True
         and pre["active_runtime"] is False and pre["native"] is False and
         set(pre["component_refs"])==set(SOURCES)|{"base"},"preimage/report scope changed")
    return {"seal_sha256":digest(read(staged/"seal.json")),"held":sorted(hold["holds"]),
            "scenarios":sorted(trace["scenario_traces"]),"witnesses":len(pre["relational_preimages"])}

def transitions(package,bundle):
    positive=cli(package,bundle,"inspect")
    need(positive["status"]=="EXACT_SOURCE_PREFLIGHT_ONLY","scope of source receipt")
    no_runtime=cli(package,bundle,"integration",expected=2)
    need(no_runtime["status"]=="HOLD_NO_RUNTIME_INTEGRATION","runtime gate absent")
    with TemporaryDirectory(prefix="orom-compose.",dir="/tmp") as scratch:
        root=Path(scratch)
        flags=("--scratch",scratch)
        opt=(*flags,"--opt-in-source-rehearsal")
        cli(package,bundle,"stage",*flags,expected=1)
        need(list(root.iterdir())==[],"non-opt-in wrote something")
        stage=cli(package,bundle,"stage",*opt)
        active=root/"preflight-evidence"
        verify=cli(package,bundle,"verify",*flags)
        proof=independent_receipt(active)
        need(stage["seal_sha256"]==verify["seal_sha256"]==positive["seal_sha256"]==proof["seal_sha256"],
             "exact readback or inspection mismatch")
        cli(package,bundle,"stage",*opt,expected=1)
        hp=active/"holds.json"
        original=read(hp)
        try:
            hp.write_bytes(original+b"\n")
            cli(package,bundle,"verify",*flags,expected=1)
            cli(package,bundle,"rollback",*opt,expected=1)
            need(active.is_dir() and not (root/"retired-preflight-evidence").exists(),"invalid bundle was retired")
        finally:
            hp.write_bytes(original)
        cli(package,bundle,"rollback",*flags,expected=1)
        retired=cli(package,bundle,"rollback",*opt)
        need(retired["status"]=="EVIDENCE_RETIRED_NO_ACTIVATION" and
             list(root.iterdir())==[root/"retired-preflight-evidence"],"retirement not atomic")
        need(independent_receipt(root/"retired-preflight-evidence")==proof,"retirement rewrote evidence")
        cli(package,bundle,"verify",*flags,expected=1)
        cli(package,bundle,"stage",*opt,expected=1)
    return proof

def path_and_failure_checks(package,bundle):
    sys.path.insert(0,str(package))
    pre=importlib.import_module("preflight")
    need(Path(pre.__file__).resolve()==(package/"preflight.py").resolve(),"incorrect preflight imported")
    nothing=[]
    with TemporaryDirectory(prefix="orom-compose.",dir="/tmp") as scratch, TemporaryDirectory(prefix="orom-peer-inputs.",dir="/tmp") as clone:
        bclone=Path(clone)/"inputs"
        shutil.copytree(bundle,bclone)
        trap = Path(clone)/"unchanged.json"
        trap.write_text("unrelated\n")
        src=bclone/"base/game/main.gd"
        data=read(src)
        src.unlink(); src.symlink_to(trap)
        cli(package,bclone,"stage","--scratch",scratch,"--opt-in-source-rehearsal",expected=1)
        need(not list(Path(scratch).iterdir()) and trap.read_text()=="unrelated\n","symlink caused side effect")
        src.unlink(); src.write_bytes(data)
        alias=Path(clone)/"hard-link-to-main"
        os.link(src,alias)
        cli(package,bclone,"inspect",expected=1)
        alias.unlink()
        need(read(src)==data,"hard-link check mutated source")
        bad=bclone/"village"/"unknown"
        bad.mkdir()
        cli(package,bclone,"inspect",expected=1)
        bad.rmdir()
        expected=pre.outputs(bclone)[3]
        force_calls=[]
        original_write=pre.write_exclusive
        def write_corrupt(path,body):
            force_calls.append(str(path.name))
            if len(force_calls)==2:
                raise OSError("isolated injected stage write failure")
            original_write(path,body)
        pre.write_exclusive=write_corrupt
        try:
            try:
                pre.transactional("stage",Path(scratch),bclone,expected,True)
            except OSError:
                nothing.append("failed second stage write left scratch unmodified")
            else:
                raise RuntimeError("stage accepted injected partial write")
            need(len(force_calls)==2 and list(Path(scratch).iterdir())==[],"partial scratch survived failed stage")
        finally:
            pre.write_exclusive=original_write
        def write_and_drift(path,body):
            original_write(path,body)
            src.write_bytes(data+b"\n")
        pre.write_exclusive=write_and_drift
        try:
            try:
                pre.transactional("stage",Path(scratch),bclone,expected,True)
            except pre.Refused:
                nothing.append("source changed before publication refused; temporary output removed")
            else:
                raise RuntimeError("mutated source reached atomic publish")
            need(list(Path(scratch).iterdir())==[],"drift left scratch content")
        finally:
            pre.write_exclusive=original_write
            src.write_bytes(data)
    return ["symlink no-follow", "hardlink refused", "extra leaf directory refused", *nothing]

def model_controls(package):
    from inspect import signature
    if str(package) not in sys.path:
        sys.path.insert(0,str(package))
    pre=importlib.import_module("preflight")
    out=[]
    def bad(m,label,f,*a,**kw):
        old=copy.deepcopy(m.__dict__)
        try:
            f(*a,**kw)
        except pre.Refused:
            need(m.__dict__==old,"refusal mutated model: "+label)
            out.append(label)
        else:
            raise RuntimeError("model accepted "+label)
    m=pre.Rehearsal()
    m.open_lan(101)
    m.lobby(101,pre.lan(101,host=False,ready=False))
    req={"generation":1,"room_id":"0123456789abcdef","epoch":2,"revision":4,"local_peer_id":2,"ready":True}
    m.ready_intent(101,req,1001)
    m.ready_failed(101,req,1001,"adapter_dispatch_failed")
    bad(m,"same-key failed Ready serial cannot be reissued",m.ready_intent,101,req,1001)
    m.ready_intent(101,req,1002)
    bad(m,"stale retry failure cannot clear still-live identical dispatch",m.ready_failed,101,req,1001,"exact_attempt_timed_out")
    changed=pre.lan(101,host=False,ready=False,revision=5,epoch=3)
    changed["peers"].append({"peer_id":7,"name":"Раис","ready":False})
    m.lobby(101,changed)
    bad(m,"stale epoch Ready cannot be dispatched",m.ready_intent,101,req,1003)
    now=req|{"epoch":3,"revision":5}
    m.ready_intent(101,now,1003)
    bad(m,"old epoch failure cannot clear rebased Ready",m.ready_failed,101,req,1002,"exact_attempt_timed_out")
    m.ready_failed(101,now,1003,"exact_attempt_timed_out")
    need(m.pending_ready is None and m.enabled==set() and m.save_lease is None,"guest modeled device/storage side effect")

    t=pre.Rehearsal()
    t.open_lan(202)
    t.lobby(202,pre.lan(202))
    t.start_intent(202,2001)
    t.lobby(202,pre.lan(202,reason="source_start_deferred",start=2001))
    bad(t,"reissued start slot is denied",t.start_intent,202,2001)
    t.start_intent(202,2002)
    bad(t,"old veto cannot clear fresh host start",t.lobby,202,pre.lan(202,reason="source_start_deferred",start=2001))
    t.lobby(202,pre.lan(202,revision=5,ready=False))
    t.lobby(202,pre.lan(202,revision=6,ready=True))
    bad(t,"same epoch readiness change invalidates prior host start",t.lobby,202,
        pre.lan(202,phase="start_pending",reason="waiting_for_source_start_votes",revision=7,start=2002))
    t.start_intent(202,2003)
    good=pre.lan(202,phase="start_pending",reason="waiting_for_source_start_votes",revision=7,start=2003)
    bad(t,"untrusted route cannot import start prep",t.lobby,203,good)
    bad(t,"old v1 receipt never admits game",t.lobby,202,dict(good,phase="started"))
    t.lobby(202,good)
    finish=dict(good,phase="start_held",reason="source_start_validated_gameplay_held")
    bad(t,"true gameplay never admitted",t.lobby,202,dict(finish,gameplay_permitted=True))
    t.lobby(202,finish)
    need(t.enabled==set() and t.save_lease is None and t.room[-1]=="start_held","host held produced gameplay")

    m=pre.Rehearsal()
    old=pre.slot("stock_valid","c"*64,True)
    bad(m,"legacy default remains protected for New",m.solo_prepare,301,"new_game","OROM-world-v2.save",pre.slot())
    bad(m,"legacy resident sidecar maintains default Continue hold",m.solo_prepare,301,"continue_game","OROM-world-v2.save",old)
    slot_name="OROM-world-v2-slot-04.save"
    m.solo_prepare(301,"new_game",slot_name,pre.slot())
    ready=pre.holds()
    admit_fields=list(signature(m.solo_admit).parameters)
    def args(current,slot=slot_name):
        if admit_fields[1:3]==["current_slot","current_receipt"]:
            return (301,slot,current)
        if admit_fields[1:3]==["current_receipt","current_slot"]:
            return (301,current,slot)
        return (301,current)
    got_exact_slot=len(args(pre.slot()))==3
    need(got_exact_slot,"there is no explicit independent canonical current-slot argument")
    bad(m,"byte-identical wrong numbered slot is not exact preimage",m.solo_admit,
        *args(pre.slot(),"OROM-world-v2-slot-05.save"),**ready)
    bad(m,"same bytes and slot, different exact reservation",m.solo_admit,
        *args(pre.slot(reservation="d"*64)),**ready)
    bad(m,"canonically different path cannot alias the selected basename",m.solo_admit,
        *args(pre.slot(),"./"+slot_name),**ready)
    bad(m,"typed boot ticket must not be an aliased Boolean",m.solo_admit,
        True,slot_name,pre.slot(),**ready)
    bad(m,"changed resident sidecar proof cannot admit same digest",m.solo_admit,*args(pre.slot()|{"legacy_residents":False}),**ready)
    bad(m,"Boolean-aliased changed lease cannot admit",m.solo_admit,*args(pre.slot()|{"exclusive":1}),**ready)
    for k in ready:
        bad(m,"missing held gate: "+k,m.solo_admit,*args(pre.slot()),**(ready|{k:False}))
    m.solo_admit(*args(pre.slot()),**ready)
    m.finish_new(301,"wait_ground")
    need(not m.enabled,"wait ground armed input")
    m.finish_new(301,"place_once")
    bad(m,"second placement cannot enter again",m.finish_new,301,"place_once")
    need(m.enabled=={"fixture_input"} and m.sidecars_locked==("living_world","village_residents"),
         "one-shot result asserted real disk/input or released sidecars")
    m.caption_prepare(302,True,"p0",True)
    bad(m,"wrong audience cannot commit pending offer",m.caption_commit,302,True,"p1",True,True)
    bad(m,"unreserved presenter cannot commit pending offer",m.caption_commit,302,True,"p0",True,False)
    m.caption_commit(302,True,"p0",True,True)
    bad(m,"retired caption ticket cannot produce another subtitle",m.caption_prepare,302,True,"p0",True)
    m.caption_prepare(303,True,"p0",True)
    m.shutdown("menu_detach")
    bad(m,"stale caption flush after shutdown",m.caption_commit,303,True,"p0",True,True)
    c=pre.Rehearsal()
    selected="OROM-world-v2-slot-06.save"
    data=pre.slot("stock_valid","e"*64,False,"f"*64)
    bad(c,"zero reservation is not attestation",c.solo_prepare,401,"continue_game",selected,
        dict(data,reservation="0"*64))
    c.solo_prepare(401,"continue_game",selected,data)
    bad(c,"Continue may not verify another canonical slot even when bytes match",c.solo_admit,
        401,"OROM-world-v2.save",data,**ready)
    bad(c,"Continue sidecar and actual reservation must match",c.solo_admit,
        401,selected,dict(data,reservation="b"*64),**ready)
    c.solo_admit(401,selected,data,**ready)
    bad(c,"verified Continue still may not run New placement",c.finish_new,401,"place_once")
    c.finish_continue(401,"stock_restored","e"*64)
    need(c.enabled=={"fixture_input"} and c.evidence[-1]["spawn_adapter_called"] is False,
         "Continue must be held stock-only, without village spawn or save authoring")
    return {"distinct_refused_without_state_change":len(out),"covers":["Ready same-revision retry vs newer serial",
            "exact LAN route and phase, epoch and Start readiness rebase","legacy default and six held local gates",
            "one-shot New and same-target caption after reservation"],"negative_controls":out,
            "modeled_current_path_recheck":got_exact_slot}

def author_replay(package,bundle,shared):
    old={
        "menu":shared/"orom-lr102-menu-candidate-v2/game/lr099_startup/startup_flow.gd",
        "lan":shared/"orom-lr102-lan-candidate/lan-lobby-v1/game/lr099/lan_group_session.gd",
        "dialogue":shared/"orom-lr102-audio-candidate/dialogue-context-v1/dialogue_host_bridge.gd",
    }
    recorded=json.loads(read(package/"source-replay.json"))
    command=[str(package/"test_preflight.py"),"--bundle",str(bundle)]
    for k,path in old.items():
        data=read(path)
        ref=recorded["refusal_specimens"][{"menu":"menu-v2-flow","lan":"lan-v1-session","dialogue":"dialogue-v1-bridge"}[k]]
        need(ref=={"bytes":len(data),"sha256":digest(data)},"old refusal sample differs: "+k)
        command.extend(["--old-"+k,str(path)])
    normal=run([sys.executable,"-IB",*command],check=True,capture_output=True).stdout
    optimized=run([sys.executable,"-IOB",*command],check=True,capture_output=True).stdout
    need(optimized==normal and json.loads(normal)==recorded["author_control_result"],
         "author replay differs or -O changed execution")
    return {"exact_refusal_specimens":list(old),"normal_equals_optimized":True,
            "reported_checks":json.loads(normal)["total"],"replay_sha256":digest(normal)}

if __name__=="__main__":
    cli_p=ArgumentParser(description=__doc__)
    cli_p.add_argument("package",type=Path)
    cli_p.add_argument("bundle",type=Path)
    cli_p.add_argument("--shared",type=Path,default=Path("/workspace/shared"))
    cfg=cli_p.parse_args()
    f=cfg.package.resolve(); d=cfg.bundle.resolve()
    allow={"README.md","model.py","preflight.py","test_preflight.py","upstream.lock.json","source-replay.json"}
    need(files(f)==allow,"unexpected author deliverable file")
    expected_frozen={
        "README.md":"8d5e02d33ca6f8bf41939adb236a7eb021ff2b59a5c864e40ccddf0b8eec4be0",
        "model.py":"3b9aff5204e26ca8b332d5d3443abed8d40010a342d8c4c5de61ea2baf73bede",
        "preflight.py":"d970f9b6aa6a5863857de4c4848782688716d65a613541e635481bb9ed1dda78",
        "test_preflight.py":"fa8e38405f0dffe21860d7c178c999ac93789a3cc509bf9c20fab817736c995a",
        "upstream.lock.json":INPUT_LOCK_SHA,
        "source-replay.json":"50eeec76360bd3fe7f865770acc060bf70f134794fa9365de28222a96e9fc337"}
    expected_total=90524
    need({k:digest(read(f/k)) for k in allow}==expected_frozen and
         sum(len(read(f/k)) for k in allow)==expected_total,"unfrozen or altered executable source")
    report={"status":"ACCEPT_SOURCE_ONLY","freeze_bytes":expected_total,"schema":"orom.lr102.independent-composition/1","native":False,"audio":False,"live_lan":False,
            "actual_game_files_changed":False,"upstream_integrity":inputs(f,d,cfg.shared),
            "source_boundary":boundary(f,d),"atomic_readback":transitions(f,d),
            "transaction_negatives":path_and_failure_checks(f,d),"synthetic_model":model_controls(f),
            "author_replay":author_replay(f,d,cfg.shared),
            "freeze":{k:{"bytes":len(read(f/k)),"sha256":digest(read(f/k))} for k in sorted(allow)}}
    need(report["atomic_readback"]["seal_sha256"]=="01afff3eeb10014b4324f3a71d882b768cb618088d837acfc1512b13aef114d8",
         "cold receipt identity differs from exact frozen independent cut")
    need({k:digest(read(f/k)) for k in allow}==expected_frozen,"frozen executables changed during audit")
    print(json.dumps(report,ensure_ascii=False,sort_keys=True,indent=2))

