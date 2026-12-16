#!/usr/bin/env python3
"""Read exact semantic inputs and all staged payloads; no Godot, saves or stage writes."""
import hashlib
import json
from pathlib import Path
import stat

ENTRY="game/lr103_desktop/desktop_entry.gd"
SCENE="game/lr103_desktop/desktop_entry.tscn"
LEASE="game/lr103_desktop/desktop_lease.gd"
BROKER="game/lr103_desktop/desktop_solo_broker.gd"
RECEIVER="game/lr103_solo/solo_receiver.gd"
POLICY="game/lr103_solo/solo_receiver_policy.gd"
PREVIOUS_TREE="dda628bacba165064d0129dd28c5d85759608018"
RECEIVER_TREE="95f163d6c68bf97b0e996ccec8276dd2d822ee1e"
RECEIVER_SHA="c647c1e239116b63c1727530a7b3317d2ac1276de6df5a6f15b5e24e51464f75"
POLICY_SHA="b5a035bf9c5f49faaf3925de3ff7b302c6b2d7308d842683b9a7154e606486a8"
V1_TREE="467380f4d40b03a9a78e8215e768473bf7ba14a3"
V1_MANIFEST="7c78135522846b1c5ec36ed4da3ec90a8dddde380089848b320768363024c667"
V1_PHYSICAL="83043d92b8ff6e669eb6cc91a8c78b41e0186cfb64a712ca8c2dc147ba5e3015"
V1_PINS={
 "README.md":"d9fb57c05100878577ba61dfaeb44a9cd3b764e0d4f6ea0972aa81d30b669b75",
 "stage3.py":"6d4159a1d3098253c7a7575c889ba6c573b9f47019e41898b76e74ba7919c81e",
 "test_stage3.py":"17a5759457b943f8f82278c26e29fd572ea62fbf74b1efba53a17e34607fcf2d",
 "entry.lock.json":"c55769490418d2bb8e3b5b49cafb40701c282308556e31c67ecfe325ae925f44",
 "desktop-source-receipt.json":"5761f9687812b9c3d69096c042cb2345ae4e192fa2608fd2c5364bcd25020b63",
 ENTRY:"a10b9ac66df7b610dbdf7a3640647dc483eb3a87d078cf471b85a3b421f2bd9b",
 SCENE:"679e3dfaf499d5179952e12e69047b2520fd6efdc6539871bed749dcdfd26488",
 LEASE:"f3a453d43c1fcc6b0db83006d7d1d2dc5bdbf15e1c359e2b328e04022401e400",
 BROKER:"28ee8eae5e936e22393c84b0a38c244bbb90f82f12d8ba2a7772cfd7dd2e5769",
}

def need(ok,message):
    if not ok: raise ValueError(message)

def sha(b): return hashlib.sha256(b).hexdigest()

def frozen(sf, root, pins):
    paths={x.relative_to(root).as_posix() for x in root.rglob("*") if x.is_symlink() or not x.is_dir()}
    need(paths==set(pins) and len(paths) in (9,10),"author allowlist differs")
    return {p:sf(root,p,h) for p,h in pins.items()}

def readback(glue, path, p, candidate, overlay, tree, manifest_sha, receipt_sha):
    sf,oid,tree_of=(glue[k] for k in ("source_file","objid","git_tree"))
    need({x.name for x in path.iterdir()}=={"project","source-manifest.json","assembly-receipt.json"},
          "unexpected isolated stage layout")
    docs=json.loads(sf(path,"source-manifest.json",manifest_sha))
    run=json.loads(sf(path,"assembly-receipt.json",receipt_sha))
    expected=dict(p)
    expected.update({f:("100644",blob) for f,blob in overlay.items()})
    root=path/"project"
    need(root.is_dir() and not root.is_symlink(),"unsafe project root")
    actual={};dirs=set()
    for node in root.rglob("*"):
        key=node.relative_to(root).as_posix()
        s=node.lstat()
        if stat.S_ISDIR(s.st_mode):
            dirs.add(key); continue
        need(stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode) in (0o644,0o755) and s.st_nlink==1,
             "wrong physical stage mode or link "+key)
        actual[key]=("100755" if s.st_mode&stat.S_IXUSR else "100644",sf(root,key))
    need(actual==expected and len(actual)==835 and set(docs["files"])==set(actual),"physical stage differs")
    need(dirs=={str(a) for key in actual for a in Path(key).parents if str(a)!="."},"unexpected physical directories")
    manifest={f:{"mode":mode,"git_blob":oid("blob",b),"sha256":sha(b),"bytes":len(b)}
              for f,(mode,b) in actual.items()}
    need(manifest==docs["files"] and tree_of(actual)==tree==docs["tree"]==run["stage_tree"],
         "physical Git tree/manifest bytes differ")
    public=json.loads(candidate["desktop-source-receipt.json"])
    need(public["physical_assembly_receipt_sha256"]==receipt_sha and public["project_manifest_sha256"]==manifest_sha
         and public["stage_tree"]==tree and public["project_files"]==835 and
         run["project_bytes"]==public["project_bytes"]==sum(len(b) for _,b in actual.values()),
         "public-to-physical receipt mismatch")
    need(all(run.get(k) is False and public.get(k) is False for k in ("default_entry_changed","engine_executed",
         "managed_writer_admitted","native_semantics","runtime_integration")) and run.get("source_only") is True and
         public.get("source_only") is True, "receipt promotes native or writer status")
    need(run["existing_files_changed"]==[] and len(set(actual)-set(p))==6 and
         b'run/main_scene="res://game/main.tscn"' in actual["project.godot"][1] and
         actual["game/main.tscn"]==p["game/main.tscn"] and actual["game/main.gd"]==p["game/main.gd"],
         "legacy default scene changed")
    return actual,{"physical_replayed":True,"files":len(actual),"bytes":run["project_bytes"],"tree":tree,
          "manifest_sha256":manifest_sha,"stage_receipt_sha256":receipt_sha,"stock_default_entry":"res://game/main.tscn"}

def resolve_inputs(glue, candidate, receiver):
    sf,oid=glue["source_file"],glue["objid"]
    lock=json.loads(candidate["entry.lock.json"])
    need(lock["parent_tree"]==PREVIOUS_TREE and set(lock["entry_additions"])=={SCENE,ENTRY,LEASE,BROKER},"unexpected author scope")
    accepted=lock["receiver"]
    need(accepted["project_tree_on_parent"]==RECEIVER_TREE and accepted["native_accepted"] is False and
         accepted["source_only_accepted"] is True and len(accepted["files"])==9,"wrong exact receiver")
    for path,v in accepted["files"].items():
        b=sf(receiver,path,v["sha256"])
        need(oid("blob",b)==v["git_blob"] and len(b)==v["bytes"],"receiver blob mismatch "+path)
    for path,v in lock["entry_additions"].items():
        b=candidate[path]
        need(oid("blob",b)==v["git_blob"] and len(b)==v["bytes"] and sha(b)==v["sha256"],"desktop blob mismatch "+path)
    return {SCENE:candidate[SCENE],ENTRY:candidate[ENTRY],LEASE:candidate[LEASE],BROKER:candidate[BROKER],
            RECEIVER:sf(receiver,RECEIVER,RECEIVER_SHA),POLICY:sf(receiver,POLICY,POLICY_SHA)}
