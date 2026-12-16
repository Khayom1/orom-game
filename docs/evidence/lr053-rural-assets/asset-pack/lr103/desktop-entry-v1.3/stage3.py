#!/usr/bin/env python3
"""Stage only the exact LR103 source-only explicit desktop entry and accepted v2.1 receiver."""
import argparse
import fcntl
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
SCHEMA="orom.lr103.exact-managed-desktop-source/1"
LOCK="4b05f45b09b49235cb5d509ba11a32f97a7cf7e636c016c2e35480ee8437c4f6"
FOUNDATION_TOOL="e8723f4f3c7f4cea54f714c94451765074f89156dd11ec66c9dd53cd13876f8d"
PARENT_TREE="dda628bacba165064d0129dd28c5d85759608018"
PARENT_MANIFEST="26f98e96bda734ca8ae62212b99eec498ebada07333c7b1c4393cc4d4788b2e1"
PARENT_RECEIPT="9f5a4b0241a175b6e019080f9ddb7769946172008f89ca2b6117b43db8d9a31b"
RECEIVER_TREE="95f163d6c68bf97b0e996ccec8276dd2d822ee1e"
RECEIVER_CORE="c647c1e239116b63c1727530a7b3317d2ac1276de6df5a6f15b5e24e51464f75"
MANAGED_SCENE="game/lr103_desktop/desktop_entry.tscn"
ACTIVE="orom-managed-desktop-source"
RETIRED="retired-orom-managed-desktop-source"
HOLDS={
  "native_exclusive_lease":"No engine was started, nor is a physical private fixture/process lock or Godot lease conveyed by this source stage.",
  "native_playable_new":"Only the guarded New source path is included; actual viewport routing/relative coordinates, physics lane placement, frame drain and foreground/window lifecycle remain unrun.",
    "native_prevalidated_continue":"Terminal HOLD in this first explicit shell: no Continue proof is consumed and no request minted. A separately reviewed exact native fixture/lease/epoch/nonce/project/grant binding and actual stock restore are future work.",
  "historical_missing_optional_arms":"Exact historical source does not carry assets/characters/player_arms.glb; original fallback path remains, optional hydration and rendered review are separate.",
  "managed_checkpoint_and_sidecar_writes":"Remain disabled; never call the existing writer-admission definition. Actual stock/default mode is untouched and is not a safe route for a private managed fixture.",
  "resident_continuity":"No Continue method or resident artifact is admitted in the first desktop shell. Legacy relationship/household continuity requires dedicated future review.",
  "desktop_host_scope_only":"No LAN, voice/A35 performance or handset layout tested; no Android, native engine, CI, APK or release.",
}

class Stop(ValueError):
    pass

def need(x,msg):
    if not x:
        raise Stop(msg)

def sha(x):
    return hashlib.sha256(x).hexdigest()

def helper(home):
    path=Path(os.path.abspath(home))
    need(Path(home).resolve(strict=True)==path,"assembly helper may not be an aliased directory")
    f=path/"assemble.py"
    need(f.is_file() and not f.is_symlink() and sha(f.read_bytes())==FOUNDATION_TOOL,"wrong exact source helper pin")
    spec=importlib.util.spec_from_file_location("lr103_stage3_foundation",f)
    m=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m

def lock(a):
    raw,_=a.read_beneath(HERE,"entry.lock.json",50000)
    need(sha(raw)==LOCK,"wrong stage3 exact lock")
    x=json.loads(raw)
    need(x["schema"]=="orom.lr103.desktop-author-inputs/1" and x["parent_tree"]==PARENT_TREE
         and x["receiver"]["project_tree_on_parent"]==RECEIVER_TREE and
         x["receiver"]["source_only_accepted"] is True and x["receiver"]["native_accepted"] is False,
         "no exact independently accepted receiver source")
    return x

def read_parent(a,home):
    root=a.realdir(home)
    need(set(os.listdir(root))=={"project",a.MANIFEST,a.RECEIPT},"wrong physical arbiter stage root")
    inventory,mode=a.read_beneath(root,a.MANIFEST,500000)
    old_receipt,rmode=a.read_beneath(root,a.RECEIPT,40000)
    need(mode==rmode==0o644 and sha(inventory)==PARENT_MANIFEST and sha(old_receipt)==PARENT_RECEIPT,
         "parent must be the exact physically reviewed arbiter stage")
    mf=json.loads(inventory)
    proof=json.loads(old_receipt)
    need(mf["tree"]==proof["candidate_tree"]==PARENT_TREE and proof["startup_receiver_included"] is False and
         proof["managed_writer_admitted"] is False and proof["runtime_integration"] is False and len(mf["files"])==829,
         "unexpected parent stock/managed state")
    here=a.realdir(root/"project")
    seen,dirs=a.listing(here)
    need(seen==set(mf["files"]) and dirs==a.dirs_for(seen),"arbiter stage contents do not match locked receipt")
    files={}
    for n,v in mf["files"].items():
        body,mode=a.read_beneath(here,n,v["bytes"])
        need(mode==int(v["mode"][-3:],8) and len(body)==v["bytes"] and sha(body)==v["sha256"]
             and a.git_hash("blob",body)==v["git_blob"],"arbiter actual preimage changed: "+n)
        files[n]=(v["mode"],body)
    need(a.tree_id({n:(m,a.git_hash("blob",b)) for n,(m,b) in files.items()})==PARENT_TREE,"parent Git tree rehash mismatch")
    return files,proof

def dependencies(source):
    return {m.decode() for m in re.findall(rb'(?:preload\("|extends "|path=")res://([^"<>\r\n]+)"',source)}

def plan(tools,parent,receiver):
    a=helper(tools)
    pin=lock(a)
    protected,old=read_parent(a,parent)
    merged=protected.copy()
    # Match the full independently accepted source package, not a similarly named directory or an old API file.
    raw=a.exact_files(receiver,pin["receiver"]["files"])
    paths=pin["receiver"]["project_additions"]
    need(len(paths)==2 and sha(raw["game/lr103_solo/solo_receiver.gd"])==RECEIVER_CORE,
         "old or incomplete receiver is held (need exact accepted v2.1)")
    for n in paths:
        need(not a.conflict(n,{k.casefold() for k in merged}),"receiver source collision: "+n)
        merged[n]=("100644",raw[n])
    halfway=a.tree_id({n:(m,a.git_hash("blob",b)) for n,(m,b) in merged.items()})
    need(halfway==RECEIVER_TREE and len(merged)==831,"independently accepted receiver point not reproduced")
    changed={}
    for n,v in pin["entry_additions"].items():
        need(not a.conflict(n,{k.casefold() for k in merged}),"explicit desktop module path collision: "+n)
        b,m=a.read_beneath(HERE,n,v["bytes"])
        need(m==0o644 and len(b)==v["bytes"] and sha(b)==v["sha256"] and a.git_hash("blob",b)==v["git_blob"],
             "desktop entry source differs from fixed lock: "+n)
        merged[n]=("100644",b)
        changed[n]=v
    need(set(n for n in merged if n not in protected)==set(paths)|set(changed) and
         all(merged[n]==protected[n] for n in protected),"desktop stage must be additive only")
    need(MANAGED_SCENE in changed and a.STOCK_SCENE in merged["project.godot"][1] and
         "assets/characters/player_arms.glb" not in merged and
         b'load("res://assets/characters/player_arms.glb")' in merged["game/character_visual.gd"][1],
         "historical stock default or optional fallback scope is not the specified one")
    deps={}
    for n, (_,b) in merged.items():
        if not n.endswith((".gd",".tscn")):
            continue
        options=dependencies(b)
        for target in options:
            need(target in merged,"literal preload/extends missing: "+n+" -> "+target)
        if n in changed or n in paths:
            deps[n]=sorted(options)
    entry=merged["game/lr103_desktop/desktop_entry.gd"][1]
    need(b"SubViewport.new()" in entry and b"SubViewportContainer.new()" not in entry and
         b"_underlying.push_input(event,true)" in entry and b"_receiver.guard_live_read_only_entry()" in entry and
         b"get_tree().physics_frame.connect(_guard_before_tree_frame)" in entry and
         b"get_tree().process_frame.connect(_guard_before_tree_frame)" in entry,
         "desktop event-sink source witnesses missing")
    definitions=0
    for n,(_,b) in merged.items():
        if not n.startswith("game/") or not n.endswith(".gd"):
            continue
        for raw_line in b.splitlines():
            line=raw_line.split(b"#",1)[0].strip()
            if n=="game/world_save.gd" and line.startswith(b"func admit_managed_solo("):
                definitions+=1
            else:
                need(not re.search(rb"\badmit_managed_solo\s*\(",line) and
                     b'"admit_managed_solo"' not in line and b"'admit_managed_solo'" not in line,
                     "literal prohibited managed writer caller: "+n)
    need(definitions==1,"preserved optional writer declaration must remain the only definition")
    tree=a.tree_id({n:(m,a.git_hash("blob",b)) for n,(m,b) in merged.items()})
    fm={n:{"mode":m,"bytes":len(b),"sha256":sha(b),"git_blob":a.git_hash("blob",b)} for n,(m,b) in merged.items()}
    manifest=a.canonical({"schema":SCHEMA,"tree":tree,"files":fm})
    receipt={"schema":SCHEMA,"source_only":True,"engine_executed":False,"native_semantics":False,
             "runtime_integration":False,"read_only_managed":"writer admission excluded, real engine unverified",
             "managed_writer_admitted":False,"desktop_new_source_path":True,"desktop_continue_terminal_hold":True,
             "runtime_ownership_policy":"exact sole current_scene, tracked foreground, critical source readback, and owned weak-tree quit policy restored on failed menu setup and guarded across retained detach cleanup",
             "default_stock_scene":"res://game/main.tscn",
             "explicit_opt_in_desktop_scene":"res://"+MANAGED_SCENE,"default_entry_changed":False,
             "parent_tree":PARENT_TREE,"parent_full_manifest_sha256":PARENT_MANIFEST,"accepted_receiver_tree":halfway,
             "accepted_receiver_core_sha256":RECEIVER_CORE,"receiver_source_origin":pin["receiver"]["source_reference"],
             "input_lock_sha256":LOCK,"stage_tree":tree,"project_files":len(merged),
             "project_bytes":sum(len(v[1]) for v in merged.values()),"project_manifest_sha256":sha(manifest),
             "entry_additions":sorted(changed),"receiver_additions":sorted(paths),"existing_files_changed":[],"entry_literal_closure":deps,
             "optional_missing_for_visuals":["res://assets/characters/player_arms.glb"],
             "holds":{k:{"status":"HOLD","reason":v} for k,v in HOLDS.items()}}
    return a,merged,receipt,{a.MANIFEST:manifest,a.RECEIPT:a.canonical(receipt)}

def transact(operation,target,inputs,a,project,meta,opt):
    s=a.scratch(target)
    parent=a.realdir(inputs[1])
    need(s not in [parent,parent.parent],"stage3 must use fresh scratch, not retire parent evidence")
    fd=os.open(s,os.O_RDONLY|os.O_NOFOLLOW|os.O_DIRECTORY)
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        names=set(os.listdir(fd))
        if operation=="stage":
            need(opt and not names,"only opt-in empty isolated scratch may stage desktop sources")
            tmp=Path(tempfile.mkdtemp(prefix="desktop-src-new-",dir=s))
            try:
                for n,(mode,data) in project.items():
                    a.write_file(tmp/"project"/n,data,int(mode[-3:],8))
                for n,b in meta.items():
                    a.write_file(tmp/n,b)
                a.stage_check(tmp,project,meta)
                need(plan(*inputs)[3]==meta,"source preimages changed before publication")
                need(set(os.listdir(fd))=={tmp.name},"unexpected scratch state")
                os.rename(tmp.name,ACTIVE,src_dir_fd=fd,dst_dir_fd=fd)
                os.fsync(fd)
            finally:
                if tmp.exists():
                    shutil.rmtree(tmp)
            return "EXACT_SEPARATE_DESKTOP_SOURCE_STAGED"
        need(names=={ACTIVE},"active exact stage3 source required")
        a.stage_check(s/ACTIVE,project,meta)
        if operation=="verify":
            need(not opt,"cannot opt-in mutation for stage3 readback")
            return "DESKTOP_SOURCE_TREE_BYTES_VERIFIED_ONLY"
        need(operation=="retire" and opt,"retire needs explicit exact opt-in")
        os.rename(ACTIVE,RETIRED,src_dir_fd=fd,dst_dir_fd=fd)
        os.fsync(fd)
        return "DESKTOP_SOURCE_RETIRED_PARENT_UNCHANGED"
    finally:
        os.close(fd)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("operation",choices=("plan","integration","stage","verify","retire"))
    for n in ("foundation-tools","parent-root","receiver"):
        p.add_argument("--"+n,type=Path,required=True)
    p.add_argument("--scratch",type=Path)
    p.add_argument("--opt-in-source-stage",action="store_true")
    x=p.parse_args()
    parts=(x.foundation_tools,x.parent_root,x.receiver)
    try:
        a,project,receipt,meta=plan(*parts)
        if x.operation in ("plan","integration"):
            need(x.scratch is None and not x.opt_in_source_stage,"read action cannot mutate")
            result="HOLD_NO_NATIVE_STARTUP" if x.operation=="integration" else "SOURCE_ONLY_EXPLICIT_DESKTOP_PLAN"
        else:
            need(x.scratch is not None,"dedicated private scratch required")
            result=transact(x.operation,x.scratch,parts,a,project,meta,x.opt_in_source_stage)
        sys.stdout.buffer.write(a.canonical({"status":result,"receipt":receipt}))
        return 2 if x.operation=="integration" else 0
    except (ValueError,OSError,KeyError,TypeError,subprocess.SubprocessError) as e:
        print("REFUSED:",e,file=sys.stderr)
        return 1

if __name__=="__main__":
    raise SystemExit(main())

