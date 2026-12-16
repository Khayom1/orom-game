#!/usr/bin/env python3
"""Exact-input, render-free LR-102 handoff inspector and atomic evidence stager."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
MODEL_PATH=Path(__file__).resolve().with_name("model.py")
if MODEL_PATH.is_symlink() or hashlib.sha256(MODEL_PATH.read_bytes()).hexdigest()!="3b9aff5204e26ca8b332d5d3443abed8d40010a342d8c4c5de61ea2baf73bede":
    raise SystemExit("REFUSED: compositor model source pin changed")
from model import Rehearsal, Refused, need, FALSE_PREIMAGE

HERE=Path(__file__).resolve().parent
LOCK_HASH="822ee3af38763f88159407dbd760596b1e5e14d0a65109f01ebadeb0d9455ea8"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
GROUPS=("base","village","lan","menu","dialogue")
SCHEMA="orom.lr102.render-free-composition/1"
ACTIVE="preflight-evidence"
RETIRED="retired-preflight-evidence"
SAFE=re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]*\Z")
HOLDS={
    "current_private_writer_and_native_lease":"No exact exclusive handover or sole Godot lease. The examined public base is historical.",
    "live_Main_and_native_receiver":"No deployed menu, scene swap, placement, callback queue, or playable integration verified.",
    "stock_WorldCheckpoint_setup_and_restore":"Stock setup overwrites enabled and attempts restore. Stock restore finish/abort can enable player directly. Managed wiring must explicitly gate these paths before scheduling save/load or input.",
    "managed_resident_relationships":"Legacy global resident sidecars stay untouched and disabled before both actor attachments. Stock checkpoint lacks LivingWorld relationship floats; migration and slot-scoped persistence are not implemented by this harness.",
    "LAN_transport_bridge":"Keep original local route/scan/start/Ready-epoch identities across callbacks, terminal dispatch errors, ACK rate limiting, timeout, and shutdown. Native or multi-device conduction is not verified.",
    "LAN_gameplay_and_voice":"Only the separate v2 acknowledged lobby barrier is evidenced. No world, player, voice, chat or seat activation.",
    "dialogue_presentation":"Selector/bridge are source-only caption handoffs. Actual local host authority, site/LOS refresh, target presenter, audio/voice/listening and licensing acceptance are not evidenced.",
    "APK_A35_CI_release":"No build, package, CI, PR, release, device or physical acceptance is authorized or established.",
}

def sha(x):
    return hashlib.sha256(x).hexdigest()

def blob(x):
    return hashlib.sha1(f"blob {len(x)}\0".encode()+x).hexdigest()

def canonical(x):
    return (json.dumps(x,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+"\n").encode()

def named(rel):
    parts=PurePosixPath(rel).parts
    need(parts and "/".join(parts)==rel and all(SAFE.fullmatch(p) and
         p.casefold() not in ("git","godot") and not p.endswith(".") for p in parts),"unsafe manifest path")
    return parts

def real_directory(p):
    raw=p
    p=Path(os.path.abspath(p))
    need(raw.resolve(strict=True)==p and p.is_dir() and not p.is_symlink(),"not a real non-aliased directory")
    return p

def bytes_file(p, cap, *, dirfd=None):
    fd=os.open(p,os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK,dir_fd=dirfd)
    try:
        info=os.fstat(fd)
        need(stat.S_ISREG(info.st_mode) and info.st_nlink==1 and 0<=info.st_size<=cap,"not a bounded regular unique file")
        with os.fdopen(os.dup(fd),"rb") as s:
            data=s.read(cap+1)
        after=os.fstat(fd)
        need(len(data)==info.st_size and (info.st_ino,info.st_size,info.st_mtime_ns,info.st_ctime_ns)==
             (after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns),"file changed while reading")
        return data
    finally:
        os.close(fd)

def bytes_beneath(root, rel, cap):
    parts=named(rel)
    flags=os.O_DIRECTORY|os.O_RDONLY|os.O_NOFOLLOW
    current=os.open(root, flags)
    try:
        for component in parts[:-1]:
            sub=os.open(component,flags,dir_fd=current)
            os.close(current)
            current=sub
        return bytes_file(parts[-1],cap,dirfd=current)
    finally:
        os.close(current)

def lock():
    data=bytes_file(HERE/"upstream.lock.json",100000)
    need(sha(data)==LOCK_HASH,"input lock pin changed")
    obj=json.loads(data)
    need(obj["schema"]=="orom.lr102.composition-inputs/1" and obj["components"]["base"]["commit"]==BASE
         and set(GROUPS)==set(obj["components"]),"source lock family mismatch")
    return obj

def inventory(root):
    files=set()
    dirs=set()
    def walk(path, name=""):
        for f in sorted(os.scandir(path),key=lambda v:v.name):
            rel=(name+"/" if name else "")+f.name
            named(rel)
            need(len(files)+len(dirs)<256,"too many input entries")
            if f.is_file(follow_symlinks=False):
                files.add(rel)
            elif f.is_dir(follow_symlinks=False):
                dirs.add(rel)
                walk(Path(f.path),rel)
            else:
                raise Refused("unexpected artifact type "+rel)
    walk(root)
    return files,dirs

def verified_inputs(directory):
    pin=lock()
    root=real_directory(directory)
    need(set(os.listdir(root))==set(GROUPS),"exact five components required; do not mix source trees")
    all_bytes={}
    for group in GROUPS:
        here=real_directory(root/group)
        pins=pin["components"][group]["files"]
        expected_dirs={str(p) for k in pins for p in PurePosixPath(k).parents if str(p)!="."}
        actual,dirs=inventory(here)
        need(actual==set(pins) and dirs==expected_dirs,"component inventory mismatch: "+group)
        raw={}
        for name,p in pins.items():
            named(name)
            data=bytes_beneath(here,name,p["bytes"])
            need(len(data)==p["bytes"] and sha(data)==p["sha256"] and blob(data)==p["git_blob"],
                 "source bytes do not match exact pin: "+group+"/"+name)
            raw[name]=data
        all_bytes[group]=raw
    return pin,all_bytes

WITNESSES=(
    ("stock_direct_scene","base","project.godot",'run/main_scene="res://game/main.tscn"'),
    ("stock_main_setup_call","base","game/main.gd","world_save.setup(self)"),
    ("stock_setup_reenables_disk","base","game/world_save.gd","enabled=not game.inspection and not game.smoke_test and not game.android_test"),
    ("stock_setup_loads_disk","base","game/world_save.gd","_load_checkpoint()"),
    ("stock_abort_reenables_player","base","game/world_save.gd","game.player.enabled=true"),
    ("stock_finish_reenables_player","base","game/world_save.gd","game.player.reset_motion();game.player.enabled=true"),
    ("stock_pause_can_write","base","game/world_save.gd","NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST"),
    ("stock_living_actor_create","base","game/main.gd","life=LivingWorld.new()"),
    ("stock_village_actor_create","base","game/main.gd","village=VillageResidents.new()"),
    ("stock_living_writes_outside_checkpoint","base","game/living_world.gd",'config.save("user://orom-life.cfg")'),
    ("stock_village_writes_outside_checkpoint","base","game/village_residents.gd",'"user://OROM-village.json"'),
    ("village_pre_attach_locks","village","game/village_start_adapter.gd","func lock_resident_sidecar_before_attach("),
    ("village_exact_guard","village","game/village_start_adapter.gd","func start_from_locked_boot("),
    ("village_separate_slot","village","game/village_start_adapter.gd",'"create_distinct_new_slot"'),
    ("village_one_shot_contract","village","handoff/contract.json","player_touch_and_checkpoint_must_be_locked"),
    ("village_relationship_gap","village","handoff/contract.json","LivingWorld per-NPC relationship floats"),
    ("menu_solo_request","menu","game/lr099_startup/startup_menu.gd","signal intent_requested"),
    ("menu_authorized_solo_only","menu","game/lr099_startup/startup_flow.gd",'return _effect("scene_handoff",ticket,{"kind":accepted_kind})'),
    ("menu_scene_signal","menu","game/lr099_startup/startup_menu.gd","signal world_entry_approved"),
    ("menu_timeout_bridge_input","menu","game/lr099_startup/startup_flow.gd","ready_sent_revision"),
    ("menu_scan_bound","menu","game/lr099_startup/startup_menu.gd","func present_discovered_rooms(ticket: int, scan_ticket: int"),
    ("menu_exact_prepared_votes","menu","game/lr099_startup/startup_flow.gd","waiting_for_source_start_votes"),
    ("lan_original_route","lan","game/lr099/lan_group_session.gd","func set_lobby_route_token("),
    ("lan_no_gameplay_even_positive","lan","game/lr099/lan_group_session.gd",'snapshot["gameplay_permitted"] = false'),
    ("lan_held_signal","lan","game/lr099/lan_group_session.gd","signal lobby_start_held"),
    ("lan_explicit_start","lan","game/lr099/lan_group_session.gd","func group_start("),
    ("lan_private_discovery_key","lan","game/lr099/lan_group_session.gd","func group_join_discovered("),
    ("dialogue_local_attach","dialogue","dialogue_host_bridge.gd","func attach_candidate("),
    ("dialogue_prepare_no_present","dialogue","dialogue_host_bridge.gd","func prepare("),
    ("dialogue_commit_after_RES","dialogue","dialogue_host_bridge.gd","func accept_offer("),
    ("dialogue_cancel","dialogue","dialogue_host_bridge.gd","func invalidate("),
)

MAP={
    "new_game":{"destination":"village.start_from_locked_boot", "args":["new","create_distinct_new_slot"],
                "owns":["selected_empty_numbered_slot","exact_canonical_postcheck_slot","same_opaque_slot_reservation","pre_attach_residents","held_input_and_checkpoint"],
                "success":"place_once arms only approved local gameplay; still no managed save until separate migration gate"},
    "continue_game":{"destination":"stock.WorldCheckpoint selected-only validation and restore",
                     "source_mode":"continue_exact_verified_existing", "village_spawn":False,
                     "required_recheck":["exact_canonical_selected_slot","same_opaque_slot_reservation","typed_snapshot_digest","resident_flags"],
                     "success":"own verified stock restore completes; guard stock finish/abort input hooks"},
    "lan_open":{"destination":"existing v2 lobby view only","network_started":False},
    "lan_set_ready":{"destination":"v2.group_set_ready", "required":["original_route","generation","room_id","epoch","revision","local_peer_id","unique_local_dispatch_serial"],
        "no_fabrication":"immediate error is terminal only for original dispatch; rate-limited or lost Ready cannot be deemed ACK"},
    "lan_discover":{"destination":"v2.group_discover","accept_only":["terminal","original_route","original_scan_ticket"]},
    "lan_join_discovered":{"destination":"v2.group_join_discovered","opaque_key_preserved":True},
    "lan_start":{"destination":"v2.group_start","required":["local_start_ticket","same_ordered_cohort","lobby","start_pending","start_held"],
                 "world_entry":False},
    "dialogue":{"destination":"local host prepare -> refreshed parent presenter reservation -> commit subtitle",
                "audio":False,"no_guest_or_lobby":True,"shutdown":"invalidate_offer_before_unbinding"},
}

def preimages(pin, raw):
    witnesses={}
    for role,group,path,text in WITNESSES:
        source=raw[group][path].decode()
        hits=[i+1 for i,line in enumerate(source.splitlines()) if text in line]
        need(hits, "missing interface witness "+role)
        info=pin["components"][group]["files"][path]
        witnesses[role]={"group":group,"path":path,"sha256":info["sha256"],"git_blob":info["git_blob"],
                         "candidate_lines":hits,"marker":text}
    replay=json.loads(raw["lan"]["replay.json"])
    village=json.loads(raw["village"]["handoff/contract.json"])
    menu=json.loads(raw["menu"]["integration/lr099_startup_handoff.json"])
    captions=json.loads(raw["dialogue"]["source-evidence.json"])
    need(replay["group_protocol"]==12 and replay["gameplay_permitted"] is False and
         replay["gameplay_integration_verified"] is False and village["production_ready"] is False and
         village["native"] is False and menu["tested_native"] is False and menu["active_runtime"] is False and
         captions["audio_decoded_or_played"] is False and captions["baseline"]==BASE and menu["base_commit"]==BASE,
         "upstream receipt exceeds source-only authority or uses wrong base")
    data={"schema":SCHEMA,"base":BASE,"lock_sha256":LOCK_HASH,
          "rehearsal_model_sha256":sha(MODEL_PATH.read_bytes()),"native":False,"active_runtime":False,"gameplay_permitted":False,
          "stock_files_untouched":True,"relational_preimages":witnesses,
          "component_refs":{k:{f:v[f] for f in ("commit","tree","parent","prefix")}
                            for k,v in pin["components"].items()},
          "bridge_map":MAP,"artifact_types":["JSON evidence only; not Godot project or runnable boot overlay"]}
    return data

def slot(kind="verified_empty",digest=FALSE_PREIMAGE, legacy=True, reservation="a"*64):
    return dict(exclusive=True,verified=True,baseline_only=True,snapshot=digest,legacy_residents=legacy,
                kind=kind,reservation=reservation)

def holds():
    return dict(player_held=True,touch_held=True,checkpoint_held=True,stock_setup_bypassed=True,
                living_before_attach=True,village_before_attach=True)

def lan(route,phase="lobby",reason="",epoch=2,revision=4,ready=True,host=True,generation=1,start=0):
    a={"route_token":route,"generation":generation,"room_id":"0123456789abcdef","epoch":epoch,"revision":revision,
       "local_peer_id":1 if host else 2,"is_host":host,"host_peer_id":1,"max_players":4,"phase":phase,"reason":reason,
       "peers":[{"peer_id":1,"name":"Мизбон","ready":ready},{"peer_id":2,"name":"Меҳмон","ready":ready}],
       "gameplay_permitted":False}
    if start:
        a["start_ticket"]=start
    return a

def demo():
    runs={}
    def denied(b, f, *a, **kw):
        try:
            f(*a,**kw)
        except Refused as exc:
            b.event("refused",reason=str(exc))
        else:
            raise Refused("demo accidentally permitted a negative control")
    b=Rehearsal()
    denied(b,b.solo_prepare,11,"new_game","OROM-world-v2.save",slot())
    b.solo_prepare(11,"new_game","OROM-world-v2-slot-02.save",slot())
    denied(b,b.solo_admit,11,"OROM-world-v2-slot-03.save",slot(),**holds())
    denied(b,b.solo_admit,11,"OROM-world-v2-slot-02.save",slot(reservation="b"*64),**holds())
    denied(b,b.solo_admit,11,"OROM-world-v2-slot-02.save",slot(),**(holds()|{"stock_setup_bypassed":False}))
    b.solo_admit(11,"OROM-world-v2-slot-02.save",slot(),**holds())
    b.finish_new(11,"wait_ground")
    b.finish_new(11,"place_once")
    denied(b,b.finish_new,11,"place_once")
    b.caption_prepare(12,True,"p0",True)
    denied(b,b.caption_commit,12,False,"p0",True,True)
    b.caption_commit(12,True,"p0",True,True)
    b.caption_prepare(13,True,"p0",True)
    b.shutdown("operator_back")
    denied(b,b.caption_commit,13,True,"p0",True,True)
    runs["stock_protected_numbered_New_then_caption_shutdown"]=b.evidence

    c=Rehearsal()
    proof="1"*64
    denied(c,c.solo_prepare,20,"continue_game","OROM-world-v2.save",slot("stock_valid",proof,True))
    c.solo_prepare(20,"continue_game","OROM-world-v2-slot-03.save",slot("stock_valid",proof,False))
    denied(c,c.solo_admit,20,"OROM-world-v2-slot-03.save",slot("stock_valid","2"*64,False),**holds())
    c.solo_admit(20,"OROM-world-v2-slot-03.save",slot("stock_valid",proof,False),**holds())
    denied(c,c.finish_new,20,"place_once")
    c.finish_continue(20,"stock_restored",proof)
    c.shutdown("stock_continue_fixture_end")
    runs["selected_Continue_no_new_spawn"]=c.evidence

    t=Rehearsal()
    t.open_lan(31)
    t.lobby(31,lan(31))
    t.start_intent(31,32)
    t.lobby(31,lan(31,reason="source_start_precheck_not_wired",start=32))
    t.start_intent(31,33)
    denied(t,t.lobby,31,lan(31,"start_held","source_start_validated_gameplay_held",revision=5,start=33))
    t.lobby(31,lan(31,"start_pending","waiting_for_source_start_votes",revision=5,start=33))
    denied(t,t.lobby,31,lan(31,"start_held","source_start_validated_gameplay_held",revision=5,start=33)|{"gameplay_permitted":True})
    t.lobby(31,lan(31,"start_held","source_start_validated_gameplay_held",revision=5,start=33))
    denied(t,t.caption_prepare,34,True,"p0",True)
    denied(t,t.solo_prepare,34,"new_game","OROM-world-v2-slot-04.save",slot())
    t.lobby(31,lan(31,"offline","closed"))
    t.lobby(31,lan(31,"error","source_start_party_lost"))
    denied(t,t.lobby,31,lan(31,"offline","closed"))
    t.shutdown("route_detach")
    denied(t,t.lobby,31,lan(31))
    runs["source_host_vote_refusal_then_exact_held_never_gameplay"]=t.evidence

    g=Rehearsal()
    g.open_lan(41)
    g.lobby(41,lan(41,ready=False,host=False))
    ready={"generation":1,"room_id":"0123456789abcdef","epoch":2,"revision":4,"local_peer_id":2,"ready":True}
    g.ready_intent(41,ready,42)
    cohort=lan(41,epoch=3,revision=5,ready=False,host=False)
    cohort["peers"].append({"peer_id":3,"name":"Меҳмони нав","ready":False})
    g.lobby(41,cohort)
    denied(g,g.ready_intent,41,ready,43)
    g.ready_intent(41,ready|{"epoch":3,"revision":5},43)
    denied(g,g.ready_failed,41,ready,42,"adapter_dispatch_failed")
    g.ready_failed(41,ready|{"epoch":3,"revision":5},43,"adapter_dispatch_failed")
    g.shutdown("guest_no_user_storage_no_world")
    runs["guest_ready_epoch_rebase_then_correlated_failure"]=g.evidence
    return {"schema":SCHEMA,"scenario_traces":runs,"engine_started":False,"gameplay_permitted":False,
            "writes_player_saves":False,"connects_network":False,"plays_audio":False}

def outputs(bundle):
    pin,raw=verified_inputs(bundle)
    p=preimages(pin,raw)
    d=demo()
    h={"schema":SCHEMA,"integration_ready":False,"production_ready":False,
       "holds":{k:{"status":"HOLD","reason":v} for k,v in HOLDS.items()}}
    b={"preimages.json":canonical(p),"trace.json":canonical(d),"holds.json":canonical(h)}
    seal={"schema":SCHEMA,"lock_sha256":LOCK_HASH,"runtime_artifact":False,"engine_started":False,
          "files":{k:{"bytes":len(v),"sha256":sha(v)} for k,v in b.items()}}
    b["seal.json"]=canonical(seal)
    return p,d,h,b

def scratch_dir(path):
    p=real_directory(path)
    st=p.stat()
    need(p.parent==Path("/tmp") and re.fullmatch(r"orom-compose\.[A-Za-z0-9_]{8,32}",p.name)
         and stat.S_IMODE(st.st_mode)==0o700 and st.st_uid==os.getuid(),
         "scratch must be new, private, and dedicated /tmp/orom-compose.*")
    return p

def exact_staged(root, expected):
    root=real_directory(root)
    files,dirs=inventory(root)
    need(files==set(expected) and not dirs,"staging output inventory differs")
    for k,body in expected.items():
        need(bytes_file(root/k,len(body))==body,"staging output preimage differs: "+k)

def write_exclusive(p,body):
    with open(p,"xb") as f:
        f.write(body)
        f.flush()
        os.fsync(f.fileno())

def transactional(action,path,bundle,expected,opt_in):
    s=scratch_dir(path)
    dirfd=os.open(s,os.O_DIRECTORY|os.O_RDONLY|os.O_NOFOLLOW)
    try:
        fcntl.flock(dirfd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        names=set(os.listdir(dirfd))
        if action=="stage":
            need(opt_in and not names,"explicit opt-in and entirely clean scratch required")
            temp=Path(tempfile.mkdtemp(prefix="receipt-new-",dir=s))
            try:
                for k,v in expected.items():
                    write_exclusive(temp/k,v)
                exact_staged(temp,expected)
                need(outputs(bundle)[3]==expected,"source changed before publication")
                need(set(os.listdir(dirfd))=={temp.name},"unexpected concurrent scratch mutation")
                os.rename(temp.name,ACTIVE,src_dir_fd=dirfd,dst_dir_fd=dirfd)
                os.fsync(dirfd)
            finally:
                if temp.exists():
                    shutil.rmtree(temp)
            return "ATOMIC_EVIDENCE_STAGED_ONLY"
        if action=="verify":
            need(names=={ACTIVE},"active scratch exactly one staged document set")
            exact_staged(s/ACTIVE,expected)
            return "VERIFIED_EVIDENCE_ONLY"
        need(action=="rollback" and opt_in and names=={ACTIVE},"explicit exact active receipt required for retirement")
        exact_staged(s/ACTIVE,expected)
        os.rename(ACTIVE,RETIRED,src_dir_fd=dirfd,dst_dir_fd=dirfd)
        os.fsync(dirfd)
        return "EVIDENCE_RETIRED_NO_ACTIVATION"
    finally:
        os.close(dirfd)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("action",choices=("inspect","demo","integration","stage","verify","rollback"))
    p.add_argument("--bundle",type=Path,required=True)
    p.add_argument("--scratch",type=Path)
    p.add_argument("--opt-in-source-rehearsal",action="store_true")
    a=p.parse_args()
    try:
        pre,trace,h,b=outputs(a.bundle)
        if a.action in ("inspect","demo","integration"):
            need(a.scratch is None and not a.opt_in_source_rehearsal,"read actions do not accept stage parameters")
            info={"status":"EXACT_SOURCE_PREFLIGHT_ONLY","seal_sha256":sha(b["seal.json"]),"preimages":pre,"holds":h}
            if a.action=="demo":
                info["trace"]=trace
            if a.action=="integration":
                info["status"]="HOLD_NO_RUNTIME_INTEGRATION"
            sys.stdout.buffer.write(canonical(info))
            return 2 if a.action=="integration" else 0
        need(a.scratch is not None,"scratch path required")
        returned=transactional(a.action,a.scratch,a.bundle,b,a.opt_in_source_rehearsal)
        sys.stdout.buffer.write(canonical({"status":returned,"seal_sha256":sha(b["seal.json"]),"engine_started":False,
                                          "native_accepted":False,"integration_ready":False,
                                          "gameplay_permitted":False}))
        return 0
    except (Refused,OSError,ValueError,KeyError,TypeError) as exc:
        sys.stderr.write("REFUSED: "+str(exc)+"\n")
        return 1

if __name__=="__main__":
    raise SystemExit(main())

