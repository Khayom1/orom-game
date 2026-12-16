#!/usr/bin/env python3
"""Create/verify an immutable, intentionally non-leaseable LR106 dry source composition."""
import argparse
from dataclasses import dataclass
import ctypes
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

SCHEMA = "orom.lr106.first-name-and-travel-dry/1"
DRY = "dry-project-v1"
PROJECT = "project"
MANIFEST = "dry-source-manifest.json"
RECEIPT = "dry-composition-receipt.json"
LEDGER = "7b36ad06126304417e9453978838509971eb0a41"
BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
BASE_TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
STAGE_TREE = "0c9a617ddb9370a54f001a933ec18acb758b7b3f"
STAGE_MANIFEST = "ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f"
STAGE_RECEIPT = "0d2631604174fb91b4d379979493746b51475efc08eec4c57c99885df53d3c42"
STAGE_PUBLIC = "4c5c23f5612aa47ce53dce27f82440d1d30dca76b82640e74adaf991a9cf3bd3"
STAGE_PEER = "926f5b28e8179face80740250036c8fc7ade20ef5899fe87f18339f14ab97abc"
TRAVEL_FREEZE = "403ad4256ef91be3d1242eceb72b1dcc1b7224aa76d9ccf77dcad3fa66175bf6"
TRAVEL_PATCH = "928b16a6f1b47051873ca66f08ee7b05084c256c399d6368e90083cfbf67cfb4"
TRAVEL_PEER = "16f0485b338a26d6b459dcccb622d3e5bdf276aa886d23acf16746955c1c495c"
TRAVEL_MODULE = "e0bef3d166534d3a65f11a1009449655ff955e4ae012b5ba356f061acdfa1fb0"
NAME_CUT = "69432eaea5f79a9b4d0a1de514861b37e6639320"
NAME_PATCH = "4a2393f0927c5e297b86ce9addb2a95358b72a693148f920bc5ffb226c83c94b"
NAME_PATCH_GIT = "c5eef9426ee8ccb1e118693470e7f8e420cbed1a"
NAME_REPLACEMENTS = "77b5368ca0fe12bea32f166c284508c68a1eab942a865019cf238feb4e335b0f"
NAME_IDENTITY = "b35f32848abcc903dfba5b33d0c4fd880852e2a6d4c027df93dfa91dc45852b3"
NAME_PEER = "3f7de9de5af9d5810a3aaca69821b59c2d28e28f8ba8731205b3008cf7d5bb05"
HYDRATION = "cd84333f647a7c1265f0cbecdeed80d0b477b19cb925618c0ad77667b5d8c32e"
RURAL_COMBINED = "35a55835cf03efc4896e1b8dce610205ba7cf37c7f1fc8fe971c60f3bfed23ef"
RURAL = "game/rural_layout.gd"
SHORE = "game/shore.gd"
VILLAGE = "game/village_layout.gd"
SETTLEMENT = "game/settlement.gd"
PHONE = "game/phone_ui.gd"
MAP = "game/phone_map.gd"
IDENTITY = "game/village_identity.gd"
CORE = "game/lr106_travel/travel_spine.gd"
LEASE = "game/lr103_desktop/desktop_lease.gd"
T_FILES = {RURAL,SHORE}
N_FILES = {RURAL,VILLAGE,SETTLEMENT,PHONE}
EFFECTS = {
   "sarband": ("Ёҳғанд", "village", [0,6.5,154], "village_doors"),
   "bogiston": ("Чикал", "bogiston", [-250,34,800], "rural_world.doors.bogiston"),
   "chashmasor": ("Дебланд", "chashmasor", [280,92,1530], "rural_world.doors.chashmasor")}
REQUIRED_VISUAL = tuple("assets/visual/"+n for n in ("lighting.hdr","ground_diff.jpg","ground_normal.jpg","ground_rough.jpg","rock/rock.glb"))
SAFE_PART = re.compile(r"[A-Za-z0-9_.-]{1,130}\Z")
HUNK = re.compile(rb"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
LOCAL_LIMIT = 8*1024*1024

class Hold(ValueError):
    pass

def check(pred, message):
    if not pred: raise Hold(message)

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def object_id(kind,raw):
    return hashlib.sha1(f"{kind} {len(raw)}\0".encode()+raw).hexdigest()

def jsonbytes(obj):
    return (json.dumps(obj,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+"\n").encode()

def tokens(path):
    p=PurePosixPath(path)
    check(p.parts and not p.is_absolute() and p.as_posix()==path and
          all(x not in {".",".."} and SAFE_PART.fullmatch(x) for x in p.parts),"noncanonical source path")
    return p.parts

def canonical_directory(path):
    p=path.absolute()
    check(p.resolve()==p and p.is_dir() and not p.is_symlink(),"source directory is not canonical")
    return p

def bounded_file(root,path,expected=None,cap=LOCAL_LIMIT):
    root=canonical_directory(root)
    steps=tokens(path)
    fd=os.open(root,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC)
    try:
        for piece in steps[:-1]:
            nx=os.open(piece,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC,dir_fd=fd)
            os.close(fd);fd=nx
        a=os.open(steps[-1],os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC,dir_fd=fd)
        with os.fdopen(a,"rb") as handle:
            st=os.fstat(handle.fileno())
            check(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and 0<=st.st_size<=cap and
                  stat.S_IMODE(st.st_mode) in (0o644,0o755),"not canonical readonly input file "+path)
            b=handle.read(st.st_size+1)
            st2=os.fstat(handle.fileno())
            ind=lambda s:(s.st_dev,s.st_ino,s.st_mode,s.st_mtime_ns,s.st_ctime_ns,s.st_nlink,s.st_size)
            check(len(b)==st.st_size and ind(st)==ind(st2),"readback file changed "+path)
    finally:
        os.close(fd)
    check(expected is None or digest(b)==expected,"exact input SHA-256 mismatch: "+path)
    return ("100755" if stat.S_IMODE(st.st_mode)==0o755 else "100644",b)

def plain(path,dig=None):
    p=path.absolute()
    return bounded_file(p.parent,p.name,dig)[1]

def inventory(root):
    root=canonical_directory(root)
    files={}; directories=set(); folded={}
    for cur,dirs,filenames in os.walk(root,followlinks=False):
        for d in sorted(dirs):
            x=Path(cur)/d
            key=x.relative_to(root).as_posix(); tokens(key)
            check(x.is_dir() and not x.is_symlink(),"directory shadow or alias "+key)
            check(key.casefold() not in folded,"case alias "+key)
            folded[key.casefold()]=key;directories.add(key)
        for f in sorted(filenames):
            x=Path(cur)/f
            key=x.relative_to(root).as_posix();tokens(key)
            check(key.casefold() not in folded,"case alias "+key)
            folded[key.casefold()]=key
            files[key]=bounded_file(root,key)
    needed={p.as_posix() for f in files for p in PurePosixPath(f).parents if p.as_posix()!="."}
    check(directories==needed,"unexpected empty tracked-directory shadow")
    return files

def tree(files):
    def rec(items):
        directories={}; nodes={}
        for path,data in items.items():
            pieces=path.split("/",1)
            if len(pieces)==1: nodes[path]=data
            else: directories.setdefault(pieces[0],{})[pieces[1]]=data
        check(not (nodes.keys()&directories.keys()),"file shadows directory")
        encoded=[]
        for name in sorted([x.encode()+b"/" for x in directories]+[x.encode() for x in nodes]):
            q=name.decode()
            if q.endswith("/"):
                q=q[:-1];mode="40000"; git=rec(directories[q])
            else: mode,raw=nodes[q];git=object_id("blob",raw)
            encoded.append(f"{mode} {q}\0".encode()+bytes.fromhex(git))
        return object_id("tree",b"".join(encoded))
    return rec(files)

def describe(files):
    return {f:{"mode":mode,"git_blob":object_id("blob",b),"sha256":digest(b),"bytes":len(b)}
            for f,(mode,b) in files.items()}

def public_history(db):
    db=canonical_directory(db)
    env={"PATH":os.defpath,"LC_ALL":"C","GIT_ALLOW_PROTOCOL":"","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
         "GIT_NO_REPLACE_OBJECTS":"1","GIT_NO_LAZY_FETCH":"1","GIT_TERMINAL_PROMPT":"0","GIT_OPTIONAL_LOCKS":"0"}
    def cmd(*args): return subprocess.check_output(["git","--git-dir="+str(db),*args],env=env,timeout=20)
    check(cmd("cat-file","commit",BASE).startswith(("tree "+BASE_TREE+"\n").encode()),"unexpected pinned #90 root")
    old={}
    for f in sorted(T_FILES|N_FILES):
        gt=cmd("rev-parse",BASE+":"+f).decode().strip()
        raw=cmd("cat-file","blob",gt)
        check(object_id("blob",raw)==gt,"corrupted public Git object "+f)
        old[f]=raw
    return old

@dataclass(frozen=True)
class Section:
    old_at: int
    old: tuple
    new: tuple

def patch(data):
    rows=data.splitlines(keepends=True); sections={}; i=0
    while i<len(rows):
        if rows[i].startswith(b"diff --git "): i+=1
        old,new=rows[i:i+2]
        check(old.startswith(b"--- a/game/") and new.startswith(b"+++ b/game/") and old[6:]==new[6:],
              "unsafe old/new patch path")
        f=old[6:-1].decode();tokens(f)
        check(f not in sections,"duplicate patch path")
        i+=2; items=[]
        while i<len(rows) and rows[i].startswith(b"@@"):
            mat=HUNK.match(rows[i]);check(mat is not None,"malformed hunk")
            off,num0,_,num1=(int(n) if n is not None else 1 for n in mat.groups())
            before,after=[],[];i+=1
            while len(before)<num0 or len(after)<num1:
                check(i<len(rows),"truncated hunk")
                r=rows[i];i+=1
                check(r[:1] in {b" ",b"+",b"-"},"unexpected hunk line")
                if r[:1]!=b"+":before.append(r[1:])
                if r[:1]!=b"-":after.append(r[1:])
            check(num0==len(before) and num1==len(after) and num0 and num1,"wrong hunk counts")
            items.append(Section(off,tuple(before),tuple(after)))
        check(items,"empty patch target")
        sections[f]=items
    return sections

def apply(sections, mapped, absolute_positions=False, inverse=False):
    out=dict(mapped)
    for f,hunks in sections.items():
        check(f in out,"missing target from immutable preimage")
        rest=tuple(out[f].splitlines(keepends=True));diff=0
        for h in hunks:
            left,right=(h.new,h.old) if inverse else (h.old,h.new)
            matches=[i for i in range(len(rest)-len(left)+1) if rest[i:i+len(left)]==left]
            check(len(matches)==1,"exact patch hunk has no unique unmodified context: "+f)
            at=matches[0]
            if absolute_positions: check(at==h.old_at+diff-1,"wrong pinned hunk line")
            rest=rest[:at]+right+rest[at+len(left):];diff+=len(right)-len(left)
        out[f]=b"".join(rest)
    return out

def refuse(fn):
    try: fn()
    except (Hold,OSError): return True
    raise Hold("a negative control was accepted")

def validate_parent(stage, public, peer):
    stage=canonical_directory(stage)
    check(set(x.name for x in stage.iterdir())=={"project","source-manifest.json","assembly-receipt.json"},
          "authority parent must be exact independent physical Stage3 root")
    mf=json.loads(bounded_file(stage,"source-manifest.json",STAGE_MANIFEST)[1])
    rp=json.loads(bounded_file(stage,"assembly-receipt.json",STAGE_RECEIPT)[1])
    disk=inventory(stage/"project")
    check(len(disk)==835 and sum(len(b) for _,b in disk.values())==23822169 and describe(disk)==mf["files"] and
          tree(disk)==mf["tree"]==rp["stage_tree"]==STAGE_TREE,"parent physical Stage3 readback mismatch")
    pub=json.loads(plain(public,STAGE_PUBLIC))
    referee=json.loads(plain(peer,STAGE_PEER))
    check(pub["physical_assembly_receipt_sha256"]==STAGE_RECEIPT and pub["project_manifest_sha256"]==STAGE_MANIFEST and
          pub["stage_tree"]==STAGE_TREE and rp["desktop_continue_terminal_hold"] is True and rp["source_only"] is True and
          rp["managed_writer_admitted"] is False and rp["runtime_integration"] is False and "app_source" in referee,
          "existing Stage3 source authority mismatch")
    return disk

def gd(source,name):
    q=re.search(r"(?ms)^(?:static )?func "+re.escape(name)+r"\([^\n]*\n.*?(?=^(?:static )?func |\Z)",source)
    check(q is not None,"missing exact GDScript binding "+name)
    return q[0].strip()

def strip_arm(lines):
    return "\n".join(r for r in lines.splitlines() if "if TravelSpine.is_armed()" not in r)

def anchors(s,*phrases):
    for p in phrases:check(p in s,"source seam not found: "+p)

def naming(parent, labels, final, catalog_peer, name_pins):
    auth=json.loads(plain(catalog_peer,NAME_PEER))
    for k,expected in {"game/village_identity.gd":NAME_IDENTITY,"handoff/labels-only.patch":NAME_PATCH,
                       "handoff/presentation-transforms.json":NAME_REPLACEMENTS}.items():
        check(auth["reviewed_files_sha256"][k]==expected,"unaccepted name authority "+k)
    expect_rows={r["stable_site"]:(r["display_exact"],r["stable_phone_tag"],r["world_marker"],r["save_key"]) for r in auth["owner_mapping"]}
    check(expect_rows==EFFECTS,"name authority mapping drift")
    identity=final[IDENTITY][1].decode()
    for tag,(display,_,_,_) in EFFECTS.items():
        anchors(identity,'const '+tag.upper()+' := "'+display+'"', 'if site_id == "'+tag+'":')
    check(parent[IDENTITY]==final[IDENTITY] and digest(parent[IDENTITY][1])==NAME_IDENTITY,"original accepted name registry not reused")
    transforms=json.loads(name_pins)
    check(set(transforms)==N_FILES,"name transformation coverage drift")
    for f,edits in transforms.items():
        doc=parent[f][1].decode()
        for a,b in edits:
            check(doc.count(a)==1,"ambiguous original naming string in "+f)
            doc=doc.replace(a,b,1)
        check(doc.encode()==labels[f],"accepted transform disagrees with exact presented postimage "+f)
    old_rural=parent[RURAL][1].decode()
    new_rural=final[RURAL][1].decode()
    old_village=parent[VILLAGE][1].decode()
    new_village=final[VILLAGE][1].decode()
    old_locs=re.findall(r'"id":"(?:bogiston|chashmasor)","name":[^,]+,"center":Vector2\(([-\d]+),([-\d]+)\),"level":([\d.]+)',old_rural)
    new_locs=re.findall(r'"id":"(?:bogiston|chashmasor)","name":[^,]+,"center":Vector2\(([-\d]+),([-\d]+)\),"level":([\d.]+)',new_rural)
    check(old_locs==new_locs==[("-250","800","34.0"),("280","1530","92.0")],"rural site ids/coords moved")
    anchors(gd(old_village,"points"),'"id":"village", "name":"Деҳаи Сарбанд", "position":Vector3(0,LEVEL,154)')
    anchors(gd(new_village,"points"),'"id":"village", "name":VillageIdentity.SARBAND, "position":Vector3(0,LEVEL,154)')
    anchors(new_village,"const LEVEL := 6.5","const PARKING := [")
    anchors(gd(new_rural,"points"),
       '{"id":site.id,"name":site.name,"position":Vector3(site.center.x,site.level,site.center.y)}')
    anchors(final[SETTLEMENT][1].decode(),
       "var site_name := VillageIdentity.SARBAND","var node := _root(\"VillageTeahouse\",community_center)",
       'Model.sign_text(node,Vector3(0,2.57,-5.34),VillageIdentity.service_sign(site_id,service_name),.19,DARK)')
    anchors(final[PHONE][1].decode(),"VillageIdentity.display_name(id)",
       '_map.destination=id;_map.follow=false;_map.center=lives.sites[id].center')
    check(final[MAP]==parent[MAP],"map click route source changed")
    anchors(gd(final[MAP][1].decode(),"_select"),"at: Vector2")
    anchors(final[MAP][1].decode(),"Rural.road_path(_route_from, _route_to)","for road in Rural.ROADS:")
    return {k:{"display":v[0],"stable_map_id":v[1],"stable_marker_xyz_m":v[2],"stable_saved_door_key":v[3]}
            for k,v in EFFECTS.items()}

def file_references(files):
    # Strict local imports only; dynamic startup inputs and optional arms are accounted separately.
    matcher=re.compile(rb'(?:preload\(\s*["\x27]res://|path="res://|#include\s*"res://)([^"\x27\r\n]+)')
    dirs={"game","assets","shaders"}
    out={}
    for f,(_,raw) in sorted(files.items()):
        p=PurePosixPath(f)
        if p.parts[0] not in dirs or p.suffix not in {".gd",".tscn",".tres",".gdshader",".gdshaderinc"}:continue
        deps=sorted({match.decode() for match in matcher.findall(raw) if b"%" not in match})
        missing=[d for d in deps if d not in files]
        if missing: out[f]=missing
    return out

def semantics(parent,labels,final,added):
    off=added.decode()
    anchors(off,"static var _armed := false","if not approved or _armed","tree.root.get_child_count(true) != 0")
    check([f for f,(mode,b) in final.items() if f.startswith("game/") and f.endswith(".gd") and b"arm_before_scene(" in b]==[CORE],
          "non-optional travel arm enters existing code")
    travel_n=0
    for k,functions in {RURAL:("road_sample",),SHORE:("open_ground","surface")}.items():
        for f in functions:
            s=gd(final[k][1].decode(),f)
            b=gd(labels[k].decode(),f)
            check(strip_arm(s)==b,"travel OFF changes an existing route/surface calculation")
            travel_n+=1
    for k,functions in {RURAL:("height","_landform","bridge_deck","walk_height","normal","road_path","points"),
                        SHORE:("height","normal","track_distance")}.items():
        for f in functions:
            check(gd(final[k][1].decode(),f)==gd(labels[k].decode(),f),"unexpected changed inherited geometry for "+f)
    anchors(gd(final[RURAL][1].decode(),"lr106_surveyed_graph"),
        "return TravelSpine.surveyed_graph(ROADS) if TravelSpine.is_armed() else []")
    old_miss=file_references(parent); new_miss=file_references(final)
    check(old_miss==new_miss,"new or replaced missing literal import")
    check([k for k in REQUIRED_VISUAL if k not in parent]==list(REQUIRED_VISUAL) and
          all(k not in final for k in REQUIRED_VISUAL),"unexpected package hydration occurred")
    main=parent["game/main.gd"][1].decode()
    anchors(main,'const VISUAL := "res://assets/visual/"','for name in ["lighting.hdr","ground_diff.jpg","ground_normal.jpg","ground_rough.jpg","rock/rock.glb"]:',
            "if not ResourceLoader.exists(VISUAL+name):","get_tree().quit(2)")
    critical=re.search(rb'(?s)const CRITICAL := \[(.*?)\]\n',parent[LEASE][1])[1]
    critical=[s.decode() for s in re.findall(rb'"([^"]+)"',critical)]
    check(len(critical)==len(set(critical))==20 and all(parent.get(k)==final.get(k) for k in critical),"changed critical installer path")
    anchors(final["project.godot"][1].decode(),'run/main_scene="res://game/main.tscn"')
    anchors(final[LEASE][1].decode(),
            'path.ends_with("/orom-managed-desktop-source/project")','scratch.get_base_dir()!="/tmp"',
            'contents.get("schema")!="orom.lr103.exact-managed-desktop-source/1"',
            'continue_proof_sha256.is_empty()')
    changed=set(N_FILES)|T_FILES
    new_imports={}
    for f in changed|{CORE}:
        before=set(re.findall(rb'preload\("res://([^"]+)"\)',parent[f][1])) if f in parent else set()
        now=set(re.findall(rb'preload\("res://([^"]+)"\)',final[f][1]))
        for dependency in now-before:
            dep=dependency.decode()
            check(dep in final and dep in {IDENTITY,CORE},"unexpected new live resource "+dep)
            new_imports.setdefault(f,[]).append(dep)
    return {"critical_installer_paths_byte_identical_count":len(critical),"default_project_main_resource":"res://game/main.tscn",
            "name_overlay_changes_ungated_default_presentation_source":True,"travel_forced_off_clean_process":True,
            "stock_off_predicates_compared":travel_n,"unchanged_height_bridge_graph_and_points_functions":10,
            "existing_inherited_missing_literal_imports":old_miss,"new_literal_imports":{k:sorted(v) for k,v in new_imports.items()},
            "mandatory_inherited_startup_assets_not_staged":list(REQUIRED_VISUAL),"optional_arms_staged":"assets/characters/player_arms.glb" in final,
            "fresh_lease_deliberately_incompatible":True,"persisted_identity_keys_map_ids_and_phone_route_unchanged":True}

def validate_author_travel(a,stage_inputs,patch_bytes,mod):
    j=json.loads(bounded_file(a.travel,"freeze-manifest.json",TRAVEL_FREEZE)[1])
    check(j["source_only_default_off"] is True and j["actual_walk_or_drive"] is False and j["baseline_tree"]==BASE_TREE,
          "travel waiver incorrect")
    for k,d in [("patch/lr106-travel-spine.patch",patch_bytes),(CORE,mod)]:
        check(j["files"][k]["bytes"]==len(d) and j["files"][k]["sha256"]==digest(d),"travel freeze mismatched bytes")
    peer=json.loads(plain(a.travel_peer,TRAVEL_PEER))
    check(peer["frozen_sha256"]==TRAVEL_FREEZE and peer["actual_native_or_operator_activity"] is False and
          peer["stock_terrain_and_label_patch_equivalence"] is True,"travel peer did not accept exact v2 source")
    for k,v in j["patch_preimages_and_postimages"].items():
        check(digest(stage_inputs[k])==v["pre"],"travel preimage not valid with exact inherited stage "+k)
    return j

def make(a):
    parent=validate_parent(a.parent,a.stage_public,a.stage_peer)
    public=public_history(a.stock_git)
    pre={f:parent[f][1] for f in T_FILES|N_FILES}
    check(pre==public,"patch file's exact physical Stage3 preimage differs from public #90")
    accepted_name=bounded_file(a.names,"handoff/labels-only.patch",NAME_PATCH)[1]
    check(object_id("blob",accepted_name)==NAME_PATCH_GIT,"published name patch object differs")
    show_names=bounded_file(a.names,"handoff/presentation-transforms.json",NAME_REPLACEMENTS)[1]
    accepted_ident=bounded_file(a.names,"game/village_identity.gd",NAME_IDENTITY)[1]
    check(parent[IDENTITY][1]==accepted_ident,"accepted name registry not already in Stage3")
    travel_raw=bounded_file(a.travel,"patch/lr106-travel-spine.patch",TRAVEL_PATCH)[1]
    mod=bounded_file(a.travel,CORE,TRAVEL_MODULE)[1]
    j=validate_author_travel(a,pre,travel_raw,mod)
    ns,ts=patch(accepted_name),patch(travel_raw)
    check(set(ns)==N_FILES and set(ts)==T_FILES and N_FILES&T_FILES=={RURAL},"change outside owned first slice")
    n0,t0=apply(ns,pre,True),apply(ts,pre,True)
    check(all(digest(t0[k])==v["post"] for k,v in j["patch_preimages_and_postimages"].items()),"exact one-layer travel postimage mismatch")
    both_a=apply(ns,t0); both_b=apply(ts,n0)
    check(both_a==both_b and digest(both_a[RURAL])==RURAL_COMBINED,"two overlay orders diverge")
    final=dict(parent); final.update({f:(parent[f][0],b) for f,b in both_a.items()});final[CORE]=("100644",mod)
    check(set(final)-set(parent)=={CORE} and set(f for f in parent if parent[f]!=final[f])==T_FILES|N_FILES,
          "unexpected inherited mutation or optional overlay present")
    check([f for f in final if f.startswith("game/lr106_") or f.startswith("assets/lr106_")]==[CORE]
          and not any(f.startswith("qa/lr106_") for f in final) and not any(f.startswith(".godot/") for f in final),
          "unapproved optional preview, native recipe or cache mounted")
    # Reverse a composition computed from both directions; compare all 835 original project bytes and modes.
    rev_a=apply(ts,apply(ns,both_a,inverse=True),inverse=True)
    rev_b=apply(ns,apply(ts,both_b,inverse=True),inverse=True)
    roll={k:v for k,v in final.items() if k!=CORE}; roll.update({f:(parent[f][0],b) for f,b in rev_a.items()})
    check(rev_a==rev_b==pre and roll==parent and tree(roll)==STAGE_TREE,"exact rollback failed")
    facts=naming(parent,n0,final,a.name_peer,show_names)
    sem=semantics(parent,n0,final,mod)
    h=json.loads(plain(a.hydration_receipt,HYDRATION))
    check(h["source_tree"]==BASE_TREE and h["native_ready"] is False and h["engine_started"] is False and
          h["startup_main_missing_code_2"]==list(REQUIRED_VISUAL),"missing-asset authority mismatch")
    bad={**pre,RURAL:pre[RURAL].replace(b"const STREAM_HALF_WIDTH:=1.65",b"const STREAM_HALF_WIDTH:=1.66",1)}
    shifted={**pre,SHORE:b"\n"+pre[SHORE]}
    dup={**pre,SHORE:pre[SHORE]+pre[SHORE]}
    controls={
      "wrong_travel_shared_base_offside":refuse(lambda:apply(ts,bad,True)),
      "wrong_first_patch_preimage_position":refuse(lambda:apply(ts,shifted,True)),
      "duplicated_context_refused":refuse(lambda:apply(ts,dup)),
      "second_application_cannot_duplicate_source":refuse(lambda:apply(ts,t0)),
      "second_application_cannot_duplicate_label":refuse(lambda:apply(ns,n0)),
      "patch_path_alias_refused":refuse(lambda:patch(travel_raw.replace(b"+++ b/game/shore.gd",b"+++ b/game//shore.gd",1))),
      "reverse_before_apply_refused":refuse(lambda:apply(ts,n0,inverse=True)),
      "unsafe_path_traversal_refused":refuse(lambda:tokens("game/../rural_layout.gd")),
    }
    delta={f:{"preimage_sha256":digest(parent[f][1]) if f in parent else None,"postimage_sha256":digest(b),
              "git_blob":object_id("blob",b),"bytes":len(b)} for f,(_,b) in final.items() if f not in parent or final[f]!=parent[f]}
    content_tree=tree(final)
    manifest={"schema":SCHEMA,"role":"dry source examination, not an authorized candidate build", "tree":content_tree,
              "files":describe(final)}
    receipt={"schema":SCHEMA,"status":"exact_dry_source_composition_native_and_activation_held","stage3_parent_source_tree":STAGE_TREE,
             "stage3_parent_manifest_sha256":STAGE_MANIFEST,"stage3_parent_receipt_sha256":STAGE_RECEIPT,"stock_90_commit":BASE,
             "owner_request_cut":LEDGER,"naming_cut":NAME_CUT,"naming_patch_sha256":NAME_PATCH,"naming_patch_git_blob":NAME_PATCH_GIT,
             "travel_v2_source_sha256":TRAVEL_FREEZE,"travel_patch_sha256":TRAVEL_PATCH,"travel_peer_sha256":TRAVEL_PEER,
             "stage3_peer_sha256":STAGE_PEER,"naming_peer_sha256":NAME_PEER,"hydration_fact_sha256":HYDRATION,"dry_tree":content_tree,
             "dry_source_manifest_sha256":digest(jsonbytes(manifest)),"dry_file_count":len(final),
             "dry_bytes":sum(len(b) for _,b in final.values()),"changed_only":delta,
             "travel_then_names_and_names_then_travel_equal":True,"reverse_both_orders_readback_to_exact_parent":True,
             "owner_name_map":facts,"source_scope":sem,"controls":controls,
             "holds":["inherited missing mandatory startup visuals","exact import/lease/carrier/native and repeat device QA absent",
                      "town plots and clinic/other civic placements held","no LR106 housing, civic, livestock, fleet activation",
                      "read-only managed New/terminal Continue unchanged; production saves/roles/private profiles untouched"],
             "runtime_activation":False,"godot_run":False,"real_profile_access":False,"device_apk_ci_or_remote_write":False,
             "old_roster_or_other_world_merges":False,"native_authority":False}
    return final,manifest,receipt

def write_file(path,data,mode="100644"):
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,0o755 if mode=="100755" else 0o644)
    with os.fdopen(fd,"wb") as file:
        os.fchmod(file.fileno(),0o755 if mode=="100755" else 0o644)
        file.write(data);file.flush();os.fsync(file.fileno())

def output_root(path,a):
    root=canonical_directory(path)
    check(root.name=="orom-lr106-first-composition","output root must be the separate named source-only workspace")
    for q in (a.parent,a.travel,a.names,a.stock_git):
        q=q.absolute()
        check(root!=q and not root.is_relative_to(q) and not q.is_relative_to(root),"output shares an author or historical namespace")
    return root

def create(out,final,manifest,receipt):
    created=out/DRY
    check(not os.path.lexists(created),"dry destination already exists (never replace)")
    path=Path(tempfile.mkdtemp(prefix=".lr106-dry-stage-",dir=out))
    try:
        proj=path/PROJECT;proj.mkdir(mode=0o700)
        for k,(mode,b) in sorted(final.items()):
            destination=proj/k
            destination.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
            write_file(destination,b,mode)
        write_file(path/MANIFEST,jsonbytes(manifest))
        write_file(path/RECEIPT,jsonbytes(receipt))
        verify_output(path,final,manifest,receipt)
        # Linux RENAME_NOREPLACE has no fallback: never replace even an empty foreign root.
        lib=ctypes.CDLL(None,use_errno=True)
        check(hasattr(lib,"renameat2"),"host cannot safely create immutable fresh dry project")
        rename=lib.renameat2
        rename.argtypes=(ctypes.c_int,ctypes.c_char_p,ctypes.c_int,ctypes.c_char_p,ctypes.c_uint)
        rename.restype=ctypes.c_int
        if rename(-100,os.fsencode(path),-100,os.fsencode(created),1)!=0:
            err=ctypes.get_errno()
            raise OSError(err,os.strerror(err),str(created))
        d=os.open(out,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC)
        try: os.fsync(d)
        finally: os.close(d)
        return created
    finally:
        if path.exists(): shutil.rmtree(path)  # only our own failing temp, not parent nor previous output

def verify_output(root,final,manifest,receipt):
    root=canonical_directory(root)
    check({x.name for x in root.iterdir()}=={PROJECT,MANIFEST,RECEIPT} and
          inventory(root/PROJECT)==final and
          bounded_file(root,MANIFEST)[1]==jsonbytes(manifest) and bounded_file(root,RECEIPT)[1]==jsonbytes(receipt),
          "dry physical readback mismatch or disguised native package")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("command",choices=["plan","create","verify"])
    for n in ("parent","stage-public","stage-peer","stock-git","names","name-peer","travel","travel-peer","hydration-receipt"):
        p.add_argument("--"+n,type=Path,required=True)
    p.add_argument("--out",type=Path)
    a=p.parse_args()
    final,manifest,receipt=make(a)
    if a.command!="plan":
        check(a.out is not None,"physical commands need the separate dry workspace")
        out=output_root(a.out,a)
        if a.command=="create":create(out,final,manifest,receipt)
        verify_output(out/DRY,final,manifest,receipt)
    sys.stdout.buffer.write(jsonbytes(receipt))

if __name__=="__main__":
    try: main()
    except (OSError,ValueError,subprocess.SubprocessError,KeyError) as e:
        print("HOLD: "+str(e),file=sys.stderr)
        raise SystemExit(2)
