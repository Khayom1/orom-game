#!/usr/bin/env python3
"""Derive a separate exact LR-103 input-arbiter source tree; hold runtime and every managed writer."""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import fcntl

sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
FOUNDATION_CODE="e8723f4f3c7f4cea54f714c94451765074f89156dd11ec66c9dd53cd13876f8d"
FOUNDATION_TREE="3e6c0f04835de982ab9ac30e17a6382577307de9"
FOUNDATION_MANIFEST="609df9036056dfd000a596d49edb268b2ed08cdc22b7510976ddd7eabdc852d6"
FOUNDATION_RECEIPT="7dd1f7ccdb8f2dc670914869c6528051b291ee1debff0c49a835e7b51571db72"
LOCK_HASH="8aafe427626cbf0cfcdddec575ee1dffb8dacec777e0021e8d94f6b2c93183dd"
ARBITER="275b2df76fc5875f0e5bba9d1c5024011918ff3a"
PATCH="6ec2f9855318461fd76a61e4b5da0c3c6cec6eb871b10e2a57f76acb4d8493d4"
POLICY="game/lr102_startup_input_gate.gd"
TARGET=("game/main.gd","game/product_world.gd")
ACTIVE="orom-input-arbiter-source"
RETIRED="retired-orom-input-arbiter-source"
SCHEMA="orom.lr103.input-arbiter-assembly/1"

class Held(ValueError): pass

def need(x,msg):
    if not x:
        raise Held(msg)

def sha(b):
    return hashlib.sha256(b).hexdigest()

def foundation(directory):
    p=Path(os.path.abspath(directory))
    need(Path(directory).resolve(strict=True)==p,"foundation source tools may not alias")
    module=p/"assemble.py"
    need(not module.is_symlink() and module.is_file() and sha(module.read_bytes())==FOUNDATION_CODE,
         "wrong exact foundation assembler source")
    spec=importlib.util.spec_from_file_location("lr103_foundation",module)
    obj=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(obj)
    return obj

def lock(a):
    b,_=a.read_beneath(HERE,"arbiter.lock.json",100000)
    need(sha(b)==LOCK_HASH,"arbiter lock does not match the accepted pin")
    v=json.loads(b)
    need(v["schema"]=="orom.lr103.arbiter-inputs/1" and v["arbiter"]["commit"]==ARBITER and
         v["foundation_tree"]==FOUNDATION_TREE and v["foundation_manifest_sha256"]==FOUNDATION_MANIFEST,
         "wrong arbiter/source foundation pairing")
    return v

def sections(patch):
    need(sha(patch)==PATCH,"not exact source-reviewed two-file arbiter patch")
    text=patch.splitlines(keepends=True)
    marks=[i for i,t in enumerate(text) if t.startswith(b"--- a/")]
    need(len(marks)==len(TARGET) and marks[0]==0,"wrong arbiter patch file inventory")
    out={}
    for name,start,end in zip(TARGET,marks,marks[1:]+[len(text)]):
        want=[f"--- a/{name}\n".encode(),f"+++ b/{name}\n".encode()]
        need(text[start:start+2]==want,"non-allowlisted arbiter target "+name)
        out[name]=text[start+2:end]
    return out

def overlay_exact(a,old,commands):
    old=old.splitlines(keepends=True)
    i=0;at=0;count=0;out=[]
    while i<len(commands):
        h=a.HUNK.fullmatch(commands[i])
        need(h is not None,"unknown arbiter hunk, refusing fuzzy application")
        off,new=int(h[1])-1,int(h[3])-1
        expect_old,expect_new=int(h[2] or 1),int(h[4] or 1)
        need(at<=off<=len(old) and new>=0,"arbiter hunk order invalid")
        out.extend(old[at:off]); at=off
        need(len(out)==new,"arbiter exact hunk output offset mismatch")
        num_old=num_new=0
        i+=1
        while i<len(commands) and not commands[i].startswith(b"@@ "):
            symbol=commands[i][:1]
            body=commands[i][1:]
            need(symbol in (b"+",b"-",b" "),"unsupported arbiter patch body record")
            if symbol!=b"+":
                need(at<len(old) and old[at]==body,"arbiter preimage changed, do not force apply")
                at+=1;num_old+=1
            if symbol!=b"-":
                out.append(body);num_new+=1
            i+=1
        need((num_old,num_new)==(expect_old,expect_new),"arbiter hunk line counts invalid")
        count+=1
    need(count>0,"empty arbiter changeset")
    out.extend(old[at:])
    return b"".join(out),count

def derive(tools,foundation_root,git,primary,guards,arbiter_root):
    a=foundation(tools)
    pin=lock(a)
    stage,old,meta=a.plan(git,primary,guards)
    need(old["candidate_tree"]==FOUNDATION_TREE and sha(meta[a.MANIFEST])==FOUNDATION_MANIFEST and
         sha(meta[a.RECEIPT])==FOUNDATION_RECEIPT,"unexpected computed parent source candidate")
    a.stage_check(foundation_root,stage,meta)
    raw=a.exact_files(arbiter_root,pin["arbiter"]["files"])
    patch=sections(raw["handoff/startup-input-held.patch"])
    reviewed=json.loads(raw["preimages.json"])
    report=json.loads(raw["handoff/source-receipt.json"])
    need(reviewed["commit"]==a.BASE and reviewed["tree"]==a.STOCK_TREE and
         reviewed["mutate_only"]==list(TARGET) and reviewed["add_component_only"]==POLICY and
         report["source_only"] is True and report["world_save_modified"] is False and
         report["engine_executed"] is False and report["integration_verified"] is False,
         "arbiter authority does not allow this source-only transform")
    stock=a.baseline(git)
    rebind={}
    same=[]
    for path,(length,blob,digest) in reviewed["sources"].items():
        body=stock[path][1]
        need([len(body),a.git_hash("blob",body),sha(body)]==[length,blob,digest],"wrong arbiter #90 comparator "+path)
        if stage[path][1]==body:
            same.append(path)
        else:
            need(path==a.REPLACED and path not in patch and sha(stage[path][1])==a.GUARDED_CP and digest==a.STOCK_CP,
                 "unapproved arbiter context preimage drift: "+path)
            guard=stage[path][1]
            witnesses=('func prepare_managed_start','func managed_startup_status','func holds_managed_solo_input',
                        'func start_managed_continue','_boot_phase = Boot.HELD','_boot_phase = Boot.RESTORED')
            need(all(s.encode() in guard for s in witnesses),"guard derivative missing exact input-arbiter compatibility evidence")
            rebind={"path":path,"type":"approved non-target dependency context rebind only",
                    "original_git_blob":blob,"original_sha256":digest,"combined_sha256":sha(guard),
                    "guard_commit":old["source_refs"]["checkpoint"]["commit"],"writer_admitted":False,
                    "write_overlap":False,"witnesses":list(witnesses)}
    need(len(same)==8 and all(k in same for k in TARGET) and bool(rebind),
         "missing expected comparator and explicit dependency rebind")
    need(not a.conflict(POLICY,{k.casefold() for k in stage}),"arbiter additive path already exists")
    combined=stage.copy()
    delta={}
    for path in TARGET:
        mode,original=stage[path]
        body,n=overlay_exact(a,original,patch[path])
        combined[path]=(mode,body)
        delta[path]={"op":"EXACT_PATCH","before":sha(original),"after":sha(body),"hunks":n}
    combined[POLICY]=("100644",raw[POLICY])
    delta[POLICY]={"op":"ADD","sha256":sha(raw[POLICY])}
    need(set(combined)-set(stage)=={POLICY} and
         {n for n in stage if stage[n]!=combined[n]}==set(TARGET) and combined[a.REPLACED]==stage[a.REPLACED]
         and combined["project.godot"]==stage["project.godot"] and a.STOCK_SCENE in combined["project.godot"][1],
         "changed fallback entry, checkpoint, or non-overlap scope")
    main=combined["game/main.gd"][1]
    prod=combined["game/product_world.gd"][1]
    for w in (b"func prepare_startup_input",b"func admit_startup_input",b"func _startup_read_only",
              b'world_save.get("enabled")==false',b'life.get("save_enabled")==false',
              b'village.get("save_enabled")==false'):
        need(w in main,"arbiter read-only guard witness missing: "+w.decode())
    need(b"class ManagedOfflineStatus extends Node" in prod,"memory-only managed LAN marker absent")
    definitions=0
    for path,(mode,body) in combined.items():
        if path.startswith("game/") and path.endswith(".gd"):
            for raw in body.splitlines():
                line=raw.split(b"#",1)[0].strip()
                if path==a.REPLACED and line.startswith(b"func admit_managed_solo("):
                    definitions+=1
                    continue
                need(not re.search(rb"\badmit_managed_solo\s*\(",line) and
                     b'"admit_managed_solo"' not in line and b"'admit_managed_solo'" not in line,
                     "literal managed writer reference by "+path)
    need(definitions==1,"exact preserved optional checkpoint writer helper definition differs")
    cid=a.tree_id({n:(mode,a.git_hash("blob",b)) for n,(mode,b) in combined.items()})
    suffix={"schema":SCHEMA,"source_only":True,"runtime_integration":False,"native":False,
            "stock_default_scene":"res://game/main.tscn","default_main_changed":False,
            "stock_legacy_path_intact_by_source_review":True,"startup_receiver_included":False,
            "managed_writer_admitted":False,"managed_writer_held":True,
            "checkpoint_writer_held":True,"living_world_sidecar_writer_held":True,"village_resident_sidecar_writer_held":True,
            "writer_hold_scope":"future managed branch only; no real writer/lease/stock legacy execution observed",
            "writer_scan_scope":"Preserved exact optional definition; rejected direct invocation/quoted references in checked game GDScript. No runtime reachability claim.",
            "writer_interlock":"admit_managed_solo would change the exact held/restored checkpoint status and may enable disk IO; cannot follow or precede input admission; never call it here",
            "native_engine_opened":False,"APK_CI_PR":False,"foundation_tree":FOUNDATION_TREE,
            "foundation_exact_manifest_sha256":FOUNDATION_MANIFEST,"candidate_tree":cid,
            "project_files":len(combined),"project_bytes":sum(len(x[1]) for x in combined.values()),
            "arbiter_input":{k:v for k,v in pin["arbiter"].items() if k!="files"},
            "exact_context_matches":sorted(same),"approved_non_target_context_rebind":rebind,
            "changes_since_foundation":delta,
            "holds":old["outstanding"]|{"main_productworld_input_arbiter":{"status":"HOLD","reason":"exact reviewed source applied; activation/receiver/native tests held"},
                                       "combined_receiver": {"status":"HOLD","reason":"no startup dispatcher admitted or attached; actual managed placement/restore must be proven"},
                                       "read_only_managed_input": {"status":"HOLD","reason":"do not become a save writer after input admission; separate durable writer and resident migration review required"}}}
    hashes={n:{"mode":mode,"git_blob":a.git_hash("blob",b),"sha256":sha(b),"bytes":len(b)}
            for n,(mode,b) in combined.items()}
    inventory=a.canonical({"schema":SCHEMA,"tree":cid,"files":hashes})
    suffix["project_manifest_sha256"]=sha(inventory)
    return a,combined,suffix,{a.MANIFEST:inventory,a.RECEIPT:a.canonical(suffix)}

def transact(action,path,ingredients,a,tree,meta,opt):
    root=a.scratch(path)
    # The already-staged parent is inputs only, even if supplied under a different spelling.
    need(root not in (a.realdir(ingredients[1]),a.realdir(ingredients[1]).parent),"separate disposable target is required")
    fd=os.open(root,os.O_DIRECTORY|os.O_NOFOLLOW|os.O_RDONLY)
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        existing=set(os.listdir(fd))
        if action=="stage":
            need(opt and not existing,"explicit source-only opt-in and clean dedicated second scratch required")
            temp=Path(tempfile.mkdtemp(prefix="arbiter-new-",dir=root))
            try:
                for n,(m,b) in tree.items():
                    a.write_file(temp/"project"/n,b,int(m[-3:],8))
                for n,b in meta.items():
                    a.write_file(temp/n,b)
                a.stage_check(temp,tree,meta)
                need(derive(*ingredients)[3]==meta,"second stage inputs changed before publication")
                need(set(os.listdir(fd))=={temp.name},"scratch was modified externally")
                os.rename(temp.name,ACTIVE,src_dir_fd=fd,dst_dir_fd=fd)
                os.fsync(fd)
            finally:
                if temp.exists():
                    shutil.rmtree(temp)
            return "SEPARATE_EXACT_READ_ONLY_MANAGED_SOURCE_STAGED"
        need(existing=={ACTIVE},"no exact arbiter candidate to verify or retire")
        a.stage_check(root/ACTIVE,tree,meta)
        if action=="verify":
            need(not opt,"no write opt-in for verify")
            return "EXACT_ARBITER_SOURCE_AND_FOUNDATION_VERIFIED"
        need(action=="retire" and opt,"exact retirement requires explicit opt-in")
        os.rename(ACTIVE,RETIRED,src_dir_fd=fd,dst_dir_fd=fd)
        os.fsync(fd)
        return "ARBITER_SOURCE_RETIRED_FOUNDATION_UNCHANGED"
    finally:
        os.close(fd)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("action",choices=("plan","integration","stage","verify","retire"))
    for s in ("foundation-tools","foundation-root","stock-git","primary","guards","arbiter"):
        p.add_argument("--"+s,type=Path,required=True)
    p.add_argument("--scratch",type=Path)
    p.add_argument("--opt-in-source-assembly",action="store_true")
    x=p.parse_args()
    ingredients=(x.foundation_tools,x.foundation_root,x.stock_git,x.primary,x.guards,x.arbiter)
    try:
        a,tree,rec,meta=derive(*ingredients)
        if x.action in ("plan","integration"):
            need(x.scratch is None and not x.opt_in_source_assembly,"read operation does not accept mutation options")
            result="HOLD_NO_NATIVE_INTEGRATION" if x.action=="integration" else "EXACT_SEPARATE_ARBITER_SOURCE_PLAN"
        else:
            need(x.scratch is not None,"dedicated scratch required")
            result=transact(x.action,x.scratch,ingredients,a,tree,meta,x.opt_in_source_assembly)
        sys.stdout.buffer.write(a.canonical({"status":result,"receipt":rec}))
        return 2 if x.action=="integration" else 0
    except (ValueError,OSError,KeyError,TypeError,subprocess.SubprocessError) as e:
        print("REFUSED:",e,file=sys.stderr)
        return 1

if __name__=="__main__":
    raise SystemExit(main())

