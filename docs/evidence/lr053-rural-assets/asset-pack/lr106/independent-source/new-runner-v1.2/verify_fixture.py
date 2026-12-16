#!/usr/bin/env python3
"""Verify the exact graphical New fixture as source; never grant native launch permission."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys

HERE=Path(__file__).resolve().parent
LOCK="5aebf06b9fe2eca0f978564d991e516452e5624d2dca28177371b5f3738da109"
TREE="0c9a617ddb9370a54f001a933ec18acb758b7b3f"
MANIFEST="ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f"
RECEIPT="0d2631604174fb91b4d379979493746b51475efc08eec4c57c99885df53d3c42"
STAGE_PEER="926f5b28e8179face80740250036c8fc7ade20ef5899fe87f18339f14ab97abc"
RUNNER="qa/desktop_new_fixture.gd"
PREFIX=b"OROM_LR103_DESKTOP_NEW_RESULT "
OUTPUT_MAX=49152
CASE="managed-desktop-new-read-only-v1"
SCHEMA="orom.lr103.managed-desktop-new-observation/1"
REQUIRED=("assets/visual/lighting.hdr","assets/visual/ground_diff.jpg","assets/visual/ground_normal.jpg",
          "assets/visual/ground_rough.jpg","assets/visual/rock/rock.glb")
VARIANTS={"new-close","requested-pause","admitted-pause"}
SAFE=re.compile(r"[A-Za-z0-9_.-]+\Z")
REASON=re.compile(r"[a-z0-9_]{4,90}\Z")

class Refusal(ValueError):
    pass
def need(ok,why):
    if not ok:
        raise Refusal(why)

def sha(x):
    return hashlib.sha256(x).hexdigest()
def git(kind,data):
    return hashlib.sha1(f"{kind} {len(data)}\0".encode()+data).hexdigest()

def unique(items):
    out={}
    for k,v in items:
        need(k not in out,"duplicate JSON property")
        out[k]=v
    return out

def decode(data):
    return json.loads(data,object_pairs_hook=unique,parse_constant=lambda v: (_ for _ in ()).throw(Refusal("non-finite JSON")))

def clean(p):
    items=PurePosixPath(p).parts
    need(items and "/".join(items)==p and len(items)<=32 and len(p)<=240 and
         all(SAFE.fullmatch(i) and i.casefold() not in (".","..",".git",".godot") and not i.endswith(".") for i in items),
         "unsafe locked source path")
    return items

def root(path):
    p=Path(os.path.abspath(path))
    need(Path(path).resolve(strict=True)==p and p.is_dir() and not p.is_symlink(),"source root is absent or aliased")
    return p

def bounded(p,cap,dirfd=None):
    fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK,dir_fd=dirfd)
    try:
        start=os.fstat(fd)
        need(stat.S_ISREG(start.st_mode) and start.st_nlink==1 and 0<=start.st_size<=cap,"not bounded regular unique source")
        with os.fdopen(os.dup(fd),"rb") as h:
            b=h.read(cap+1)
        end=os.fstat(fd)
        need(len(b)==start.st_size and start.st_ino==end.st_ino and start.st_size==end.st_size and
             start.st_mtime_ns==end.st_mtime_ns and start.st_ctime_ns==end.st_ctime_ns,"artifact changed during read")
        return b,stat.S_IMODE(end.st_mode)
    finally:
        os.close(fd)

def underneath(folder,p,cap):
    flags=os.O_NOFOLLOW|os.O_DIRECTORY|os.O_RDONLY
    fd=os.open(folder,flags)
    try:
        names=clean(p)
        for n in names[:-1]:
            t=os.open(n,flags,dir_fd=fd)
            os.close(fd);fd=t
        return bounded(names[-1],cap,dirfd=fd)
    finally:
        os.close(fd)

def inventory(folder):
    files=set();dirs=set()
    def walk(d,prefix):
        for e in os.scandir(d):
            n=prefix+e.name
            clean(n)
            need(len(files)+len(dirs)<2200,"source inventory too large")
            if e.is_dir(follow_symlinks=False):
                dirs.add(n)
                walk(Path(e.path),n+"/")
            elif e.is_file(follow_symlinks=False):
                files.add(n)
            else:
                raise Refusal("nonregular staged source")
    walk(folder,"")
    return files,dirs

def tree_hash(rows):
    h={}
    for name,entry in rows.items():
        p=clean(name)
        tab=h
        for x in p[:-1]:
            if x not in tab:
                tab[x]={}
            need(type(tab[x]) is dict,"source tree path collision")
            tab=tab[x]
        need(p[-1] not in tab and entry["mode"] in ("100644","100755"),"duplicate file or unsupported mode")
        tab[p[-1]]=(entry["mode"],entry["git_blob"])
    def build(t):
        value=bytearray()
        for k,v in sorted(t.items(),key=lambda x:x[0].encode("ascii")+(b"/" if type(x[1]) is dict else b"")):
            mode,oid=("40000",build(v)) if type(v) is dict else v
            value.extend(f"{mode} {k}\0".encode("ascii")+bytes.fromhex(oid))
        return git("tree",bytes(value))
    return build(h)

def locked():
    b,_=underneath(HERE,"fixture.lock.json",50000)
    need(sha(b)==LOCK,"not the exact source fixture lock")
    v=decode(b)
    need(v["schema"]=="orom.lr103.desktop-new-fixture-inputs/1" and v["stage"]["tree"]==TREE
         and v["stage"]["manifest_sha256"]==MANIFEST and v["stage"]["receipt_sha256"]==RECEIPT,
         "wrong specific independently accepted source candidate")
    source,_=underneath(HERE,RUNNER,v["runner"]["bytes"])
    need(len(source)==v["runner"]["bytes"] and sha(source)==v["runner"]["sha256"],"graphical runner source drift")
    return v,source

def verify_source(stage,peer,hydration):
    pin,runner=locked()
    stage=root(stage)
    need(set(os.listdir(stage))=={"project","source-manifest.json","assembly-receipt.json"},"not an exact source-only stage root")
    data,mode=underneath(stage,"source-manifest.json",500000)
    rec,rmode=underneath(stage,"assembly-receipt.json",50000)
    need(mode==rmode==0o644 and sha(data)==MANIFEST and sha(rec)==RECEIPT,"stage receipts differ from independent pin")
    meta=decode(data); receipt=decode(rec)
    need(meta["tree"]==receipt["stage_tree"]==TREE and receipt["project_manifest_sha256"]==MANIFEST
         and receipt["desktop_new_source_path"] is True and receipt["desktop_continue_terminal_hold"] is True
         and receipt["engine_executed"] is False and receipt["managed_writer_admitted"] is False
         and receipt["default_entry_changed"] is False,"wrong exact New-only source proof mode")
    project=root(stage/"project");manifest=meta["files"]
    actual,dirs=inventory(project)
    need(actual==set(manifest) and dirs=={str(d) for n in actual for d in PurePosixPath(n).parents if str(d)!="."}
         and len(actual)==835 and RUNNER not in actual,"physical stage incomplete, mutated, or runner improperly installed")
    total=0
    for path,want in manifest.items():
        b,m=underneath(project,path,want["bytes"])
        need(m==int(want["mode"][-3:],8) and len(b)==want["bytes"] and sha(b)==want["sha256"]
             and git("blob",b)==want["git_blob"],"physical stage source mismatch: "+path)
        total+=len(b)
    need(tree_hash(manifest)==TREE and total==23822169,"direct Git-tree reconstruction mismatch")
    bb,_=bounded(peer,50000)
    need(sha(bb)==pin["stage_peer_sha256"],"source peer receipt not exact")
    independent=decode(bb)
    need(independent["physical"]["tree"]==TREE and independent["physical"]["manifest_sha256"]==MANIFEST
         and independent["native"] is False and independent["engine_executed"] is False,
         "independent receipt does not attest exact source-only stage")
    bb,_=bounded(hydration,20000)
    need(sha(bb)==pin["hydration_source_sha256"],"unexpected hydration source review")
    blocked=decode(bb)
    need(blocked["native_ready"] is False and blocked["real_output_bytes_verified"] is False,
         "hydration input is a missing-bytes source receipt only")
    need(all(path not in actual for path in REQUIRED),"missing generated outputs cannot enter the frozen stage")
    need("assets/characters/player_arms.glb" not in actual,"optional historic fallback scope drifted")
    return {"stage_tree":TREE,"source_manifest_sha256":MANIFEST,"project_files":len(actual),
            "project_bytes":total,"runner_sha256":sha(runner),"runner_installed":False,
            "source_peer_accepted":True,"engine_executed":False,"native_accepted":False,
            "required_visuals":{n:"MISSING_EXACT_APPROVED_GENERATED_BYTES" for n in REQUIRED},
            "optional_visual":"assets/characters/player_arms.glb remains separate and unmounted",
            "native_carrier_or_seat_admitted":False,"external_graphical_variant_qualification":"HOLD",
            "future_authority_requires_unchanged_marker_plus_external_mount_and_mutation_trace":True,
            "continue_terminal_HOLD":True,"APK_CI_PR":False}

def transcript(raw):
    need(len(raw)<=OUTPUT_MAX,"observation stdout is not bounded")
    matches=[line[len(PREFIX):] for line in raw.splitlines() if line.startswith(PREFIX)]
    need(len(matches)==1 and len(matches[0])<=8192,"expected one bounded report prefix")
    v=decode(matches[0])
    need(type(v) is dict and set(v)=={"schema","case","scope","status","stage_tree","source_manifest_sha256","details"}
         and v["schema"]==SCHEMA and v["case"]==CASE and v["scope"]=="isolated_desktop_new_only" and
         v["stage_tree"]==TREE and v["source_manifest_sha256"]==MANIFEST and v["status"] in ("refused","observed"),
         "wrong source-bound observation envelope")
    d=v["details"]
    constant={"event_origin":"qa_injected_real_engine_control_dispatch","outer_mutation_monitor_required":True,
              "native_continue_exercised":False,"landed_device_claimed":False,"true_no_mutation_verdict":False}
    allowed=set(constant)|{"reason","sampled_zero_save_files","fixture_marker_bound","required_graphics_bound",
         "initial_save_count","variant","single_actual_menu_confirmed_new","numbered_slot","same_live_ticket_and_slot",
         "read_only_checkpoint_held_and_resident_writers_off","placement_witness","placement_metres","held_event_excluded",
         "input_forward_after_menu_and_frame_guard","actual_keyboard_control_observed","exact_synchronous_menu_event",
         "handler_injection","stale_requested_mount_refused","no_activation_after_pause",
         "synchronous_close_writers_held","owned_close_reached_engine_finalize","desktop_cleanup_completed",
         "owned_close_cleanup_latched_while_live","close_witness_contract","same_player_and_controls_braked"}
    need(type(d) is dict and set(d)<=allowed,"unexpected observation detail or private metadata")
    need(all(k in d and type(d[k]) is type(w) and d[k]==w for k,w in constant.items()),
         "observation overclaims native scope or monitor authority")
    need(type(d.get("reason")) is str and REASON.fullmatch(d["reason"]) and type(d.get("sampled_zero_save_files")) is bool,
         "non-canonical reason or sampled storage status")
    for name,value in d.items():
        if name=="placement_metres":
            need(type(value) is list and len(value)==3 and all(type(q) in (int,float) and abs(q)<1000 and math.isfinite(q) for q in value),
                 "invalid fixture-world placement observation")
        elif name=="numbered_slot":
            need(type(value) is str and value=="01","not the exact fresh selected numbered fixture slot")
        elif name=="variant":
            need(type(value) is str and value in VARIANTS,"unregistered fixture observation variant")
        elif type(value) is str:
            need(REASON.fullmatch(value),"unbounded or leaked literal in fixture detail")
        elif name=="initial_save_count":
            need(type(value) is int and value==0,"nonzero or malformed initial save count")
        else:
            need(type(value) is bool,"unknown fixture detail type")
    if v["status"]=="observed":
        need(d.get("variant") in VARIANTS and d.get("initial_save_count")==0 and
             all(d.get(x) is True for x in ("fixture_marker_bound","required_graphics_bound","sampled_zero_save_files",
                                            "single_actual_menu_confirmed_new")),
             "observed row missing exact fixture/media/inventory proofs")
        if d["variant"]=="requested-pause":
            need(d.get("stale_requested_mount_refused") is True and not (set(d) & {
                 "numbered_slot","same_live_ticket_and_slot","read_only_checkpoint_held_and_resident_writers_off",
                 "placement_witness","placement_metres","held_event_excluded","actual_keyboard_control_observed",
                 "exact_synchronous_menu_event","input_forward_after_menu_and_frame_guard","no_activation_after_pause",
                 "synchronous_close_writers_held","desktop_cleanup_completed","owned_close_reached_engine_finalize",
                 "owned_close_cleanup_latched_while_live","close_witness_contract","same_player_and_controls_braked"}) and
                 d.get("handler_injection")=="requested_pause_then_resume_not_os_lifecycle",
                 "observed stale pause contains invalid phase or fabricated placement")
        else:
            need(d.get("numbered_slot")=="01" and d.get("placement_witness")=="place_once" and
                 all(d.get(k) is True for k in ("same_live_ticket_and_slot","held_event_excluded",
                      "read_only_checkpoint_held_and_resident_writers_off","input_forward_after_menu_and_frame_guard",
                      "actual_keyboard_control_observed","exact_synchronous_menu_event","same_player_and_controls_braked")) and "placement_metres" in d
                 and "stale_requested_mount_refused" not in d,
                 "observed New row lacks actual controls/placement/write-hold witnesses")
            x,y,z=d["placement_metres"]
            need(math.hypot(x+8.75,z-154.0)<=0.152 and abs(y-6.56)<=0.301,
                 "placement is unrelated to the numbered-New village witness")
            if d["variant"]=="new-close":
                need(d.get("desktop_cleanup_completed") is True and d.get("owned_close_reached_engine_finalize") is True and
                     d.get("synchronous_close_writers_held") is True and
                     d.get("owned_close_cleanup_latched_while_live") is True and
                     d.get("close_witness_contract")=="live_notice_gate_before_quit" and
                     "no_activation_after_pause" not in d and
                     d.get("handler_injection")=="wm_close_notification_not_os_window_event","observed close lacks same-owner finalization")
            else:
                need(d.get("no_activation_after_pause") is True and
                     not (set(d)&{"synchronous_close_writers_held","desktop_cleanup_completed","owned_close_reached_engine_finalize",
                                  "owned_close_cleanup_latched_while_live","close_witness_contract"}) and
                     d.get("handler_injection")=="admitted_pause_then_resume_not_os_lifecycle",
                     "observed admitted pause lacks revocation witness")
    return {"envelope_shape_verified":True,"reported_status_only":v["status"],
            "native_accepted":False,"external_carrier_and_mutation_monitor_still_required":True}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("action",choices=("source-check","admission","shape-check"))
    p.add_argument("--stage",type=Path)
    p.add_argument("--stage-peer",type=Path)
    p.add_argument("--hydration-source",type=Path)
    p.add_argument("--transcript",type=Path)
    a=p.parse_args()
    try:
        if a.action=="shape-check":
            need(a.transcript is not None and a.stage is None and a.stage_peer is None and a.hydration_source is None,
                 "shape-check takes only the bounded transcript")
            b,_=bounded(a.transcript,OUTPUT_MAX)
            output=transcript(b)
            output["status"]="HOLD_TRANSCRIPT_IS_NOT_NATIVE_EVIDENCE"
            rc=2
        else:
            need(a.stage is not None and a.stage_peer is not None and a.hydration_source is not None and a.transcript is None,
                 "source action requires exact stage and both frozen source receipts")
            output=verify_source(a.stage,a.stage_peer,a.hydration_source)
            output["status"]="SOURCE_ONLY_FIXTURE_ACCEPTANCE_HELD" if a.action=="source-check" else "HOLD_NO_VISUALS_NO_SEAT_NO_NATIVE"
            rc=0 if a.action=="source-check" else 2
        print(json.dumps(output,sort_keys=True,indent=2))
        return rc
    except (OSError,ValueError,KeyError,TypeError,RecursionError) as e:
        print("REFUSED:",e,file=sys.stderr)
        return 1

if __name__=="__main__":
    raise SystemExit(main())

