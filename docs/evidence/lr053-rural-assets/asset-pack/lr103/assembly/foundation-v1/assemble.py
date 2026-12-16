#!/usr/bin/env python3
"""Reconstruct the exact public OROM source tree and stage only approved LR-103 bytes."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tempfile

HERE=Path(__file__).resolve().parent
SCHEMA="orom.lr103.disposable-source-assembly/1"
LOCK_SHA="1288e58fe021cbed34ccbe787a7df0f5ec7d78d5e6520d8830e33986ca9cd662"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
STOCK_TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
STOCK_COUNT=812
STOCK_BYTES=23566620
AUTHORITY="3698a430fc7f8ff08ac03f7023f3a3198e061742"
REPLACED="game/world_save.gd"
STOCK_CP="4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb"
PATCH_SHA="ed1fa7c4d7521af1e5f2fabdaa4e2f7441b72754c1b464d3e435e2e7eb5996c7"
GUARDED_CP="fd7db59ce3d2b45c205f3bcca39273dfd7d4cabf3ce9c8a74a616dc9b457e7f4"
MANIFEST="source-manifest.json"
RECEIPT="assembly-receipt.json"
ACTIVE="orom-source-candidate"
RETIRED="retired-orom-source-candidate"
HEX=re.compile(r"[0-9a-f]{40}\Z")
SAFE=re.compile(r"[A-Za-z0-9_.-]+\Z")
HUNK=re.compile(rb"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(?: [^\r\n]*)?\n\Z")
STOCK_SCENE=b'run/main_scene="res://game/main.tscn"'
PINNED={
    "base":BASE,
    "village":"69432eaea5f79a9b4d0a1de514861b37e6639320",
    "lan":"8ed819de6afc63da540a7e416cab421b20fa8bd9",
    "menu":"326613e95d31ff640d1da04733f39d4c8b8e65f9",
    "dialogue":"780b96dd8d5342334182140685a2074ed3650bc8",
    "checkpoint":"e9fbe20fbaaa6140c5ec10ceffb35f7961be6ac5",
    "legacy":"b886f1a5ab9139c7d7a5f234e783f33c245a64b9",
}
ADD={
    "village": {n:n for n in ("game/village_identity.gd","game/village_start_adapter.gd","game/village_start_policy.gd")},
    "lan": {n:n for n in ("game/lr099/lan_beacon.gd","game/lr099/lan_group_session.gd","game/lr099/lan_lobby_policy.gd")},
    "menu": {n:n for n in ("game/lr099_startup/startup_flow.gd","game/lr099_startup/startup_menu.gd",
                          "game/lr099_startup/startup_menu.tscn","game/lr099_startup/startup_policy.gd",
                          "game/lr099_startup/startup_settings.gd")},
    "dialogue": {n:"game/lr103_dialogue/"+n for n in ("dialogue_context_native.gd","dialogue_host_bridge.gd","corpus.tg.json")},
    "checkpoint": {"game/managed_checkpoint_policy.gd":"game/managed_checkpoint_policy.gd"},
    "legacy": {"game/legacy_relationships_bridge.gd":"game/lr103_legacy/legacy_relationships_bridge.gd"},
}
HOLDS={
    "main_productworld_input_arbiter":"Excluded. Corrected independently accepted Main/ProductWorld diff and owner-scoped wiring are not supplied by this exact assembly cut.",
    "startup_adapter_bridge":"New/Continue and LAN bridge handshake, authoritative slot/reservation checks, terminal callbacks and real lifecycle not wired.",
    "shared_lease_native":"No verified separate native lease or native execution here; historical public source reconstructed, private state not recovered.",
    "catalog_asset_physical":"Catalog/intake and actual resource/site collision/LOD and forecourt proofs do not imply integration into this tree.",
    "stable_installation_previous_saves":"No migration, live slot read or write, resident writer admission, or legacy sidecar conversion. Future managed input initially holds checkpoint and both resident writers; do not call admit_managed_solo.",
    "lan_gameplay_voice":"Lobby source optional and disconnected. No real hosting, gameplay, voice or mixed versions.",
    "caption_native":"Bridge and corpus optional and inert. Host/site/LOS/presenter playback not verified.",
    "apk_ci_device_release":"No build, CI, PR, APK, A35 or deployment; owner gates unchanged.",
}

class Refused(ValueError): pass

def need(b,msg):
    if not b:
        raise Refused(msg)

def sha(b):
    return hashlib.sha256(b).hexdigest()

def git_hash(kind,b):
    return hashlib.sha1(f"{kind} {len(b)}\0".encode()+b).hexdigest()

def canonical(v):
    return (json.dumps(v,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+"\n").encode()

def parts(rel):
    p=PurePosixPath(rel).parts
    need(p and len(p)<=32 and "/".join(p)==rel and len(rel)<=240 and
         all(SAFE.fullmatch(x) and x.casefold() not in (".","..",".git",".godot") and not x.endswith(".") for x in p),
         "unsafe path "+str(rel))
    return p

def realdir(raw):
    p=Path(os.path.abspath(raw))
    need(Path(raw).resolve(strict=True)==p and p.is_dir() and not p.is_symlink(),"directory must be real and non-aliased")
    return p

def regular(fd, cap):
    s=os.fstat(fd)
    need(stat.S_ISREG(s.st_mode) and s.st_nlink==1 and 0<=s.st_size<=cap,"not a bounded, unlinked regular source")
    with os.fdopen(os.dup(fd),"rb") as f:
        data=f.read(cap+1)
    e=os.fstat(fd)
    need(s.st_size==len(data) and (s.st_size,s.st_ino,s.st_mtime_ns,s.st_ctime_ns)==
         (e.st_size,e.st_ino,e.st_mtime_ns,e.st_ctime_ns),"source changed during read")
    return data,stat.S_IMODE(s.st_mode)

def read_beneath(root, rel, cap):
    mode=os.O_NOFOLLOW|os.O_DIRECTORY|os.O_RDONLY
    fd=os.open(root,mode)
    try:
        ps=parts(rel)
        for p in ps[:-1]:
            sub=os.open(p,mode,dir_fd=fd)
            os.close(fd)
            fd=sub
        f=os.open(ps[-1],os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK,dir_fd=fd)
        try:
            return regular(f,cap)
        finally:
            os.close(f)
    finally:
        os.close(fd)

def listing(root,cap=1600):
    files=set()
    folders=set()
    def walk(p, prefix):
        for x in os.scandir(p):
            rel=prefix+x.name
            parts(rel)
            need(len(files)+len(folders)<cap,"inventory exceeds bound")
            if x.is_dir(follow_symlinks=False):
                folders.add(rel)
                walk(Path(x.path),rel+"/")
            elif x.is_file(follow_symlinks=False):
                files.add(rel)
            else:
                raise Refused("nonregular or linked entry "+rel)
    walk(root,"")
    return files,folders

def dirs_for(names):
    return {str(p) for n in names for p in PurePosixPath(n).parents if str(p)!="."}

def exact_files(root,pins):
    root=realdir(root)
    names, dirs=listing(root,256)
    need(set(pins)==names and dirs==dirs_for(names),"component allowlist mismatch: "+root.name)
    checked={}
    for path,want in pins.items():
        data,_=read_beneath(root,path,want["bytes"])
        need(len(data)==want["bytes"] and sha(data)==want["sha256"] and git_hash("blob",data)==want["git_blob"],
             "wrong component file: "+root.name+"/"+path)
        checked[path]=data
    return checked

def lock():
    data,_=read_beneath(HERE,"assembly.lock.json",100000)
    need(sha(data)==LOCK_SHA,"assembly input lock is not the reviewed pin")
    obj=json.loads(data)
    need(obj["schema"]=="orom.lr103.exact-inputs/1" and obj["authority"]["commit"]==AUTHORITY and
         obj["stock_tree"]==STOCK_TREE and {k:v["commit"] for k,v in obj["sources"].items()}==PINNED,
         "wrong LR-103 input family")
    return obj

def git_env():
    env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
    env.update(GIT_CONFIG_NOSYSTEM="1",GIT_CONFIG_GLOBAL=os.devnull,GIT_OPTIONAL_LOCKS="0",
               GIT_NO_LAZY_FETCH="1",GIT_NO_REPLACE_OBJECTS="1",GIT_TERMINAL_PROMPT="0",LC_ALL="C")
    return env

def git_call(root,*args):
    return subprocess.run(["git","--git-dir="+str(root),*args],env=git_env(),cwd="/tmp",
                          check=True,timeout=30,stdout=subprocess.PIPE,stderr=subprocess.PIPE).stdout

def tree_id(rows):
    root={}
    by_name={}
    for name,row in rows.items():
        node=root
        ps=parts(name)
        for p in ps[:-1]:
            if p not in node:
                node[p]={}
            need(isinstance(node[p],dict),"tree directory/file collision")
            node=node[p]
        need(ps[-1] not in node,"duplicate tree entry")
        mode,oid=row
        need(mode in ("100644","100755") and HEX.fullmatch(oid),"bad tree pointer")
        node[ps[-1]]=(mode,oid)
        for i in range(len(ps)):
            spelling="/".join(ps[:i+1])
            key=spelling.casefold()
            need(key not in by_name or by_name[key]==spelling,"case-folded path alias: "+spelling)
            by_name[key]=spelling
    def digest(d):
        b=bytearray()
        for name,item in sorted(d.items(),key=lambda x:x[0].encode("ascii")+
                               (b"/" if isinstance(x[1],dict) else b"")):
            mode,oid=("40000",digest(item)) if isinstance(item,dict) else item
            b.extend(f"{mode} {name}\0".encode("ascii")+bytes.fromhex(oid))
        return git_hash("tree",bytes(b))
    return digest(root)

def baseline(git):
    git=realdir(git)
    need(git_call(git,"rev-parse","--is-bare-repository")==b"true\n","exact known public bare source bundle only")
    raw=git_call(git,"cat-file","commit",BASE)
    need(git_hash("commit",raw)==BASE and raw.split(b"\n",1)[0]==("tree "+STOCK_TREE).encode(),
         "public exact commit/tree identity did not match")
    table=git_call(git,"ls-tree","-r","-l","-z",BASE)
    rows={}
    size=0
    for entry in table.rstrip(b"\0").split(b"\0"):
        tag,name=entry.split(b"\t",1)
        mode,kind,oid,length=tag.decode("ascii").split()
        path=name.decode("ascii")
        parts(path)
        need(path not in rows and kind=="blob" and mode in ("100644","100755") and HEX.fullmatch(oid)
             and length.isdecimal() and int(length)<=8000000,"unknown public tree object class")
        size+=int(length)
        rows[path]=(mode,oid,int(length))
    need(len(rows)==STOCK_COUNT and size==STOCK_BYTES and tree_id({k:v[:2] for k,v in rows.items()})==STOCK_TREE,
         "public exact Git tree reconstruction failed")
    proc=subprocess.Popen(["git","--git-dir="+str(git),"cat-file","--batch"],env=git_env(),cwd="/tmp",
                           stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    data={}
    try:
        for path,(mode,oid,len_) in rows.items():
            proc.stdin.write((oid+"\n").encode())
            proc.stdin.flush()
            info=proc.stdout.readline(256)
            need(info==f"{oid} blob {len_}\n".encode(),"missing or substituted stock Git object "+path)
            body=proc.stdout.read(len_)
            need(len(body)==len_ and proc.stdout.read(1)==b"\n" and git_hash("blob",body)==oid,
                 "stock blob data mismatch "+path)
            need(not body.startswith(b"version https://git-lfs.github.com/spec/v1\n"),"partial Git LFS pointer: "+path)
            data[path]=(mode,body)
        proc.stdin.close()
        need(proc.wait(timeout=30)==0,"public exact blob read failed")
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=15)
        proc.stdout.close()
        proc.stderr.close()
        if not proc.stdin.closed:
            proc.stdin.close()
    return data

def patch_one(old,patch):
    need(sha(old)==STOCK_CP and sha(patch)==PATCH_SHA,"stock checkpoint preimage or approved patch pin differs")
    lines=patch.splitlines(keepends=True)
    need(lines[:2]==[b"--- a/game/world_save.gd\n",b"+++ b/game/world_save.gd\n"],
         "checkpoint patch targets non-allowlisted file")
    old=old.splitlines(keepends=True)
    at=0
    i=2
    out=[]
    count=0
    while i<len(lines):
        m=HUNK.fullmatch(lines[i])
        need(m is not None,"unknown unified checkpoint patch hunk")
        old_start,new_start=int(m[1])-1,int(m[3])-1
        old_len,new_len=int(m[2] or 1),int(m[4] or 1)
        need(at<=old_start<=len(old) and new_start>=0,"checkpoint hunk out of source order")
        out.extend(old[at:old_start])
        at=old_start
        need(len(out)==new_start,"checkpoint hunk reported offset differs from exact result")
        used_src=used_out=0
        i+=1
        while i<len(lines) and not lines[i].startswith(b"@@ "):
            prefix,body=lines[i][:1],lines[i][1:]
            need(prefix in (b" ",b"+",b"-"),"checkpoint patch contains unsupported metadata")
            if prefix!=b"+":
                need(at<len(old) and old[at]==body,"checkpoint context mismatch, no fuzzy patch")
                at+=1
                used_src+=1
            if prefix!=b"-":
                out.append(body)
                used_out+=1
            i+=1
        need((used_src,used_out)==(old_len,new_len),"checkpoint hunk line count mismatch")
        count+=1
    out.extend(old[at:])
    payload=b"".join(out)
    need(count>0 and sha(payload)==GUARDED_CP,"result is not the reviewed checkpoint derivative")
    return payload,count

def source_pack(primary,guards,pin,stock):
    g1=realdir(primary);g2=realdir(guards)
    need(set(os.listdir(g1))=={"base","village","lan","menu","dialogue"} and
         set(os.listdir(g2))=={"checkpoint","legacy"},"missing, extra or substituted component family")
    owned={}
    for group,record in pin["sources"].items():
        directory=(g2 if group in ("checkpoint","legacy") else g1)/group
        owned[group]=exact_files(directory,record["files"])
    for n,b in owned["base"].items():
        need(stock.get(n,(None,None))[1]==b,"selected source proof differs from complete stock tree")
    cp_sources=json.loads(owned["checkpoint"]["handoff/source-pins.json"])
    for row in cp_sources["files"]:
        mode,blob=stock[row["path"]]
        need(mode==row["mode"] and len(blob)==row["bytes"] and git_hash("blob",blob)==row["blob"],
             "checkpoint prerequisite differs "+row["path"])
    return owned

def conflict(name, existing):
    key=name.casefold()
    return (key in existing or any(k.startswith(key+"/") or key.startswith(k+"/") for k in existing))

def plan(git,primary,guards):
    pin=lock()
    stock=baseline(git)
    owned=source_pack(primary,guards,pin,stock)
    stage=stock.copy()
    touched={}
    names={n.casefold() for n in stock}
    for group,mapping in ADD.items():
        for origin,dest in mapping.items():
            parts(dest)
            need(not conflict(dest,names),"additive source target collides: "+dest)
            row=owned[group][origin]
            touched[dest]={"op":"ADD","source_group":group,"source_file":origin,"sha256":sha(row)}
            stage[dest]=("100644",row)
            names.add(dest.casefold())
    old=stock[REPLACED][1]
    patched,hunks=patch_one(old,owned["checkpoint"]["handoff/world-save-held.patch"])
    stage[REPLACED]=(stock[REPLACED][0],patched)
    touched[REPLACED]={"op":"EXACT_ONE_FILE_PATCH","source_group":"checkpoint","hunks":hunks,
                       "before":STOCK_CP,"patch":PATCH_SHA,"after":GUARDED_CP}
    need(set(stage)-set(stock)==set(touched)-{REPLACED} and
         {n for n in stock if stock[n]!=stage[n]}=={REPLACED} and
         all(stage[n]==stock[n] for n in ("project.godot","game/main.gd","game/main.tscn",
                                         "game/product_world.gd","game/lan_session.gd",
                                         "game/living_world.gd","game/village_residents.gd")) and
         STOCK_SCENE in stage["project.godot"][1],"stock fallback or protected runtime path was changed")
    need(b"var _boot_phase := Boot.LEGACY" in patched and
         b"func setup(owner_game: Node3D) -> void:\n\tif _boot_phase != Boot.LEGACY:\n\t\t_setup_managed(owner_game)\n\t\treturn\n\tgame=owner_game" in patched,
         "checkpoint stock opt-out guard changed")
    need(not any(b"admit_managed_solo(" in body for n,(_,body) in stage.items()
                 if n.startswith("game/") and n.endswith(".gd") and n!=REPLACED),
         "managed save writer must not be admitted by the assembled project")
    new_deps={}
    for dest in touched:
        if not dest.endswith((".gd",".tscn")):
            continue
        script=stage[dest][1]
        paths=sorted({m.decode() for m in re.findall(rb'(?:preload\("|load\("|extends "|path=")res://([^"<>]+)"',script)})
        need(all(x in stage for x in paths),"new static Godot preload missing")
        if paths:
            new_deps[dest]=paths
    receipt={
        "schema":SCHEMA,"authority":pin["authority"],"base":BASE,"stock_tree":STOCK_TREE,
        "proof_level":"exact_public_source_only; no native compilation or playback",
        "source_lock_sha256":LOCK_SHA,"stock_count":len(stock),
        "project_count":len(stage),"project_bytes":sum(len(v[1]) for v in stage.values()),
        "stock_fallback_entry":"res://game/main.tscn","default_entry_changed":False,
        "writes_user_data":False,"Godot_engine_started":False,"live_activated":False,"integration_ready":False,
        "native_verified":False,"APK_or_CI":False,"private_J1_checkpoint_recovered":False,
        "managed_writer_admitted":False,"historical_stock_disk_behavior_unchanged":True,
        "candidate_tree":tree_id({k:(v[0],git_hash("blob",v[1])) for k,v in stage.items()}),
        "source_refs":{k:{z:r[z] for z in ("commit","tree","parent","prefix")} for k,r in pin["sources"].items()},
        "changed":touched,"static_dependencies_present":new_deps,
        "outstanding":{k:{"status":"HOLD","reason":v} for k,v in HOLDS.items()},
    }
    collection={n:{"mode":mode,"git_blob":git_hash("blob",payload),"bytes":len(payload),"sha256":sha(payload)}
                for n,(mode,payload) in stage.items()}
    records=canonical({"schema":SCHEMA,"tree":receipt["candidate_tree"],"files":collection})
    receipt["project_file_manifest_sha256"]=sha(records)
    return stage,receipt,{MANIFEST:records,RECEIPT:canonical(receipt)}

def scratch(raw):
    p=realdir(raw)
    st=p.stat()
    need(p.parent==Path("/tmp") and re.fullmatch(r"orom-lr103\.[A-Za-z0-9_]{8,32}",p.name) and
         stat.S_IMODE(st.st_mode)==0o700 and st.st_uid==os.getuid(),"scratch must be private new /tmp/orom-lr103.*")
    return p

def write_file(p,data,mode=0o644):
    p.parent.mkdir(parents=True,exist_ok=True)
    with open(p,"xb") as f:
        f.write(data)
        os.fchmod(f.fileno(),mode)

def stage_check(root,stage,meta):
    root=realdir(root)
    need(set(os.listdir(root))=={"project",*meta},"staged candidate contains unexpected root entries")
    target=realdir(root/"project")
    names,ds=listing(target)
    need(names==set(stage) and ds==dirs_for(names),"staged Godot-source inventory differs")
    for n, (mode,body) in stage.items():
        exact, m=read_beneath(target,n,len(body))
        need(exact==body and m==int(mode[-3:],8),"modified staged source "+n)
    for n,body in meta.items():
        exact,m=read_beneath(root,n,len(body))
        need(exact==body and m==0o644,"modified staged receipt "+n)

def transaction(action,target,ingredients,stage,receipt,meta,opt_in):
    s=scratch(target)
    fd=os.open(s,os.O_NOFOLLOW|os.O_DIRECTORY|os.O_RDONLY)
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        names=set(os.listdir(fd))
        if action=="stage":
            need(opt_in and not names,"explicit source-only opt-in and wholly clean scratch required")
            temp=Path(tempfile.mkdtemp(prefix="assembly-new-",dir=s))
            try:
                for n,(mode,body) in stage.items():
                    write_file(temp/"project"/n,body,int(mode[-3:],8))
                for n,body in meta.items():
                    write_file(temp/n,body)
                stage_check(temp,stage,meta)
                need(plan(*ingredients)[2]==meta,"inputs changed before atomic source publication")
                need(set(os.listdir(fd))=={temp.name},"concurrent modification of dedicated scratch")
                os.rename(temp.name,ACTIVE,src_dir_fd=fd,dst_dir_fd=fd)
                os.fsync(fd)
            finally:
                if temp.exists():
                    shutil.rmtree(temp)
            return "RECONSTRUCTED_STOCK_FALLBACK_SOURCE_STAGED"
        need(names=={ACTIVE},"no exact active candidate to check or retire")
        stage_check(s/ACTIVE,stage,meta)
        if action=="verify":
            need(not opt_in,"verification does not accept write opt-in")
            return "EXACT_COMBINED_GODOT_SOURCE_BYTES_VERIFIED"
        need(action=="retire" and opt_in,"explicit exact retire required")
        os.rename(ACTIVE,RETIRED,src_dir_fd=fd,dst_dir_fd=fd)
        os.fsync(fd)
        return "SOURCE_CANDIDATE_RETIRED_NO_GAME_SAVE_TOUCHED"
    finally:
        os.close(fd)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("action",choices=("plan","integration","stage","verify","retire"))
    for n in ("stock-git","primary","guards"):
        p.add_argument("--"+n,type=Path,required=True)
    p.add_argument("--scratch",type=Path)
    p.add_argument("--opt-in-source-assembly",action="store_true")
    a=p.parse_args()
    pieces=(a.stock_git,a.primary,a.guards)
    try:
        stage,receipt,meta=plan(*pieces)
        if a.action in ("plan","integration"):
            need(a.scratch is None and not a.opt_in_source_assembly,"read action cannot request a write")
            result="HOLD_NO_NATIVE_INTEGRATION" if a.action=="integration" else "EXACT_SOURCE_PLAN_ONLY"
        else:
            need(a.scratch is not None,"dedicated scratch required")
            result=transaction(a.action,a.scratch,pieces,stage,receipt,meta,a.opt_in_source_assembly)
        sys.stdout.buffer.write(canonical({"status":result,"receipt":receipt}))
        return 2 if a.action=="integration" else 0
    except (Refused,OSError,ValueError,KeyError,TypeError,subprocess.SubprocessError) as e:
        sys.stderr.write("REFUSED: "+str(e)+"\n")
        return 1

if __name__=="__main__":
    raise SystemExit(main())

