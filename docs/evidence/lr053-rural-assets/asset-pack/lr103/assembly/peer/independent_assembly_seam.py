#!/usr/bin/env python3
"""Independent exact LR-103 historical assembly/arbiter seam audit. Source only; no engine or live user data."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys

STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
STOCK_TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
STOCK_PARENT = "1b0cf1f72ecc85d584c7ae139f794431363768fb"
CP = "game/world_save.gd"
C_POLICY = "game/managed_checkpoint_policy.gd"
MAIN = "game/main.gd"
PRODUCT = "game/product_world.gd"
PROJECT = "project.godot"
ARBITER_GD = "game/lr102_startup_input_gate.gd"
MENU = "game/lr099_startup/startup_menu.gd"
FLOW = "game/lr099_startup/startup_flow.gd"
VILLAGE = "game/village_start_adapter.gd"
F_RECEIPT_SHA = "74747fffc9d64f58a79414264927ea4fcdf256e45d70f3e5cb78dfdeb0b9278c"
F_LOCK_SHA = "1288e58fe021cbed34ccbe787a7df0f5ec7d78d5e6520d8830e33986ca9cd662"
F_TREE = "3e6c0f04835de982ab9ac30e17a6382577307de9"
F_MANIFEST = "609df9036056dfd000a596d49edb268b2ed08cdc22b7510976ddd7eabdc852d6"
CP_DIFF = "ed1fa7c4d7521af1e5f2fabdaa4e2f7441b72754c1b464d3e435e2e7eb5996c7"
CP_DERIVATIVE = "fd7db59ce3d2b45c205f3bcca39273dfd7d4cabf3ce9c8a74a616dc9b457e7f4"
ARB_DIFF = "6ec2f9855318461fd76a61e4b5da0c3c6cec6eb871b10e2a57f76acb4d8493d4"
ARB_POLICY = "2efeeb79b5b68b3c456d4a5571987a01ebfcde013eb7d7284d6e47f544a64e03"
GIT_ENV = {"PATH": os.defpath, "LC_ALL": "C", "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_CONFIG_GLOBAL": os.devnull, "GIT_NO_LAZY_FETCH": "1",
           "GIT_NO_REPLACE_OBJECTS": "1", "GIT_ALLOW_PROTOCOL": ""}


def check(ok, message):
    if not ok:
        raise ValueError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def objid(kind, raw):
    return hashlib.sha1(("%s %d\0" % (kind,len(raw))).encode() + raw).hexdigest()


def jsonbytes(raw):
    return (json.dumps(raw, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False) + "\n").encode()


def source_file(base, rel, expected=None):
    rel = str(rel)
    p = PurePosixPath(rel)
    check(p.parts and str(p) == rel and all(re.fullmatch(r"[a-zA-Z0-9_.-]{1,130}", t) and t not in (".", "..")
          for t in p.parts), "non-canonical input source path")
    root = Path(base).absolute()
    check(root.resolve() == root and root.is_dir(), "source root must be a real directory")
    fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        for step in p.parts[:-1]:
            new_fd = os.open(step, os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY, dir_fd=fd)
            os.close(fd)
            fd = new_fd
        f = os.open(p.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
        with os.fdopen(f, "rb") as handle:
            info = os.fstat(handle.fileno())
            check(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and info.st_size <= 8 * 1024 * 1024,
                  "nonregular, multiply-linked or large source file")
            raw = handle.read(info.st_size + 1)
            fields = ("st_dev", "st_ino", "st_mode", "st_size", "st_nlink", "st_mtime_ns", "st_ctime_ns")
            new = os.fstat(handle.fileno())
            check(len(raw) == info.st_size and tuple(getattr(info,x) for x in fields) == tuple(getattr(new,x) for x in fields),
                  "file changed while reading")
    finally:
        os.close(fd)
    check(expected is None or digest(raw) == expected, "exact SHA did not match: "+rel)
    return raw


def git(repo, *args):
    return subprocess.check_output(["git","--git-dir="+str(repo),"--no-replace-objects",*args],
                                   env=GIT_ENV, timeout=25)


def public_stock(repo):
    check(git(repo,"rev-parse","--is-bare-repository")==b"true\n","historical bare readback only")
    raw = git(repo,"cat-file","commit",STOCK)
    check(objid("commit", raw)==STOCK and raw.startswith(("tree "+STOCK_TREE+"\nparent "+STOCK_PARENT+"\n").encode()), "public commit object differs")
    inventory = {}
    for line in git(repo,"ls-tree","-rlz",STOCK).split(b"\0")[:-1]:
        tag, raw_name = line.split(b"\t", 1)
        mode, kind, git_oid, length = tag.decode().split()
        path = raw_name.decode("ascii")
        check(kind=="blob" and mode in ("100644","100755") and path not in inventory
              and re.fullmatch("[0-9a-f]{40}", git_oid) and length.isdecimal()
              and int(length) <= 8*1024*1024, "unexpected historical object")
        inventory[path] = (mode, git_oid, int(length))
    stock = {}
    with subprocess.Popen(["git","--git-dir="+str(repo),"--no-replace-objects","cat-file","--batch"],
                          env=GIT_ENV,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE) as g:
        try:
            for name, (mode, git_oid, length) in inventory.items():
                g.stdin.write(git_oid.encode()+b"\n")
                g.stdin.flush()
                check(g.stdout.readline(256)==f"{git_oid} blob {length}\n".encode(),"missing historical blob")
                raw = g.stdout.read(length)
                check(len(raw)==length and g.stdout.read(1)==b"\n" and objid("blob",raw)==git_oid,
                      "historical blob framing or bytes differ")
                stock[name] = (mode, raw)
            g.stdin.close()
            check(g.wait(timeout=20)==0,"Git historical read returned failure")
        finally:
            if g.poll() is None:
                g.kill()
                g.wait(timeout=10)
    check(len(stock)==812 and sum(len(b) for _,b in stock.values())==23566620 and git_tree(stock)==STOCK_TREE,"historical root tree not reconstructed")
    return stock


def git_tree(sources):
    def tree(paths):
        files={}
        dirs={}
        for name, row in paths.items():
            if "/" in name:
                d, tail = name.split("/",1)
                dirs.setdefault(d,{})[tail] = row
            else:
                files[name] = row
        check(not (dirs.keys() & files.keys()),"tree alias file shadows directory")
        out=[]
        for key in sorted([n.encode()+b"/" for n in dirs]+[n.encode() for n in files]):
            name=key.decode()
            if name.endswith("/"):
                mode, oid = "40000", tree(dirs[name[:-1]])
                name = name[:-1]
            else:
                mode, raw = files[name]
                oid = objid("blob",raw)
            out.append(f"{mode} {name}\0".encode()+bytes.fromhex(oid))
        return objid("tree",b"".join(out))
    return tree(sources)


def exact_diff(patch, originals):
    hunk = re.compile(rb"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@[^\n]*\n$")
    out = {}
    src = patch.splitlines(keepends=True)
    i=0
    while i<len(src):
        check(src[i].startswith(b"--- a/"), "diff old header refused")
        path=src[i][6:].rstrip(b"\n").decode()
        check(path in originals and path not in out and src[i+1]==b"+++ b/"+path.encode()+b"\n","diff changed exact target")
        before=originals[path].splitlines(keepends=True)
        after=[]
        pos=0
        i+=2
        while i<len(src) and src[i].startswith(b"@@ "):
            m=hunk.fullmatch(src[i])
            check(m is not None,"diff offsets malformed")
            old,n,new,w=(int(x) if x else 1 for x in m.groups())
            start = old-1 if n else old
            check(pos<=start<=len(before),"diff range not strictly forward")
            after.extend(before[pos:start])
            pos=start
            check(len(after)==(new-1 if w else new),"diff new position differs")
            i+=1
            old_count=new_count=0
            while old_count<n or new_count<w:
                check(i<len(src),"diff stops before hunk end")
                op, row=src[i][:1],src[i][1:]
                check(op in (b" ",b"-",b"+"),"undocumented diff operator")
                if op!=b"+":
                    check(old_count<n and pos<len(before) and row==before[pos],"exact diff context or deletion differs")
                    pos+=1
                    old_count+=1
                if op!=b"-":
                    check(new_count<w,"new hunk size differs")
                    after.append(row)
                    new_count+=1
                i+=1
        out[path]=b"".join(after+before[pos:])
    check(set(out)==set(originals),"diff has missing or extra targets")
    return out


def function(raw, name):
    raw = raw.decode() if isinstance(raw,bytes) else raw
    pat = re.compile(r"(?ms)^(?:static )?func\s+"+re.escape(name)+r"\(.*?(?=^func |^static func |^@rpc|\Z)")
    found = pat.findall(raw)
    check(len(found)==1, "missing or duplicate exact method "+name)
    return found[0]


def ordered(raw, *tokens):
    at=0
    for x in tokens:
        i=raw.find(x,at)
        check(i>=0, "required source order misses "+x)
        at=i+len(x)


def contains(raw, *tokens):
    for x in tokens:
        check(x in raw,"required source guard missing "+x)


def stock_and_foundation(stock, foundation, primary, guards):
    r = json.loads(source_file(foundation, "source-assembly-receipt.json", F_RECEIPT_SHA))
    source_file(foundation, "assembly.lock.json", F_LOCK_SHA)
    changed = r["changed"]
    check(set(changed) - stock.keys() == set(changed) - {CP} and len(changed)==17
          and r["stock_fallback_entry"]=="res://game/main.tscn" and r["default_entry_changed"] is False
          and r["managed_writer_admitted"] is False and r["native_verified"] is False,
          "historical foundation makes an unsupported activation claim")
    composed=stock.copy()
    for path, row in changed.items():
        if path==CP:
            p = source_file(Path(guards)/"checkpoint", "handoff/world-save-held.patch", CP_DIFF)
            b = exact_diff(p,{CP:stock[CP][1]})[CP]
            check(digest(stock[CP][1])==row["before"] and digest(b)==CP_DERIVATIVE==row["after"],
                  "WorldSave source derivative does not match published exact patch")
        else:
            check(row["op"]=="ADD","foundation source was not additive")
            group=row["source_group"]
            base=Path(guards if group in ("legacy","checkpoint") else primary)/group
            b=source_file(base,row["source_file"],row["sha256"])
        composed[path]=("100644",b)
    fr=git_tree(composed)
    manifest={p:{"mode":mode,"git_blob":objid("blob",raw),"bytes":len(raw),"sha256":digest(raw)}
              for p,(mode,raw) in composed.items()}
    seal=digest(jsonbytes({"schema":"orom.lr103.disposable-source-assembly/1","tree":fr,"files":manifest}))
    check(len(composed)==828 and sum(len(b) for _,b in composed.values())==23738647
          and r["candidate_tree"]==F_TREE==fr and F_MANIFEST==seal==r["project_file_manifest_sha256"],
          "independent foundation tree or full manifest changed")
    check({p for p in stock if stock[p]!=composed[p]}=={CP}
          and b'run/main_scene="res://game/main.tscn"' in composed[PROJECT][1],
          "stock fallback altered in foundation")
    check(not any(re.search(rb"\badmit_managed_solo\s*\(", raw)
                  for p,(_,raw) in composed.items() if p.startswith("game/") and p.endswith(".gd") and p!=CP),
          "foundation unexpectedly invokes managed writer")
    return composed, {"count":len(composed),"bytes":23738647,"tree":fr,"manifest_sha256":seal,"stock_entry":"res://game/main.tscn","changes":17}


def exact_seam(stock, foundation, arb):
    patch=source_file(arb,"handoff/startup-input-held.patch", ARB_DIFF)
    gate=source_file(arb,ARBITER_GD,ARB_POLICY)
    app=exact_diff(patch,{p:stock[p][1] for p in (MAIN,PRODUCT)})
    composed=dict(foundation)
    for p,b in {**app,ARBITER_GD:gate}.items(): composed[p]=("100644",b)
    main,product,checkpoint,policy,menu,flow,village=[composed[p][1].decode() for p in (MAIN,PRODUCT,CP,ARBITER_GD,MENU,FLOW,VILLAGE)]
    ordered(function(main,"_startup_attach_owned_checkpoint"),"world_save = _startup_checkpoint","add_child(world_save)",
            "managed_startup_status()!=\"armed\"","world_save.setup(self)","startup_read_only()","==\"held\"")
    contains(function(main,"_startup_read_only"),'world_save.get("enabled")==false','world_save.holds_managed_solo_input()',
             'life.get("save_enabled")==false','village.get("save_enabled")==false')
    ordered(function(main,"admit_startup_input"),"owner_capability != _startup_capability","expected_checkpoint != _startup_checkpoint",
            "_startup_hold_nodes(true)","_startup_input.admit", "products._update_input()", "startup_hold_input_if_needed()",
            "player.set_physics_process", "controls.set_process_input")
    contains(function(policy,"may_open"), 'intent == "new" and checkpoint == "held" and outcome == "place_once"',
             'intent == "continue" and checkpoint == "restored" and outcome == "checkpoint_restored"',
             'not read_only','role != "offline"','not locked')
    contains(function(policy,"continued_binding"), 'intent == "new" and checkpoint == "held"',
             'intent == "continue" and checkpoint == "restored"','not read_only')
    ordered(function(checkpoint,"setup"),"if _boot_phase != Boot.LEGACY:","_setup_managed(owner_game)",
            "\t\treturn","game=owner_game","_load_checkpoint()")
    contains(function(checkpoint,"_setup_managed"),"game.inspection or game.smoke_test or game.android_test","enabled = false",
             "_lock_managed_start_movement()","_boot_phase = Boot.HELD")
    ordered(function(checkpoint,"start_managed_continue"),"Boot.may_start_continue","_boot_phase = Boot.DECODING",
            "_load_checkpoint()","_pending.is_empty()", "_boot_phase = Boot.APPLYING")
    ordered(function(checkpoint,"_finish_restore"),"Boot.may_queue_or_apply","game.player.global_position=value.player.position+Vector3.UP*.06",
            "_lock_managed_start_movement()", "_boot_phase = Boot.RESTORED")
    ordered(function(checkpoint,"admit_managed_solo"),"Boot.may_admit","_boot_phase = Boot.ADMITTED",
            "enabled = _disk_error.is_empty() and not _restore_blocked")
    for p,mode,guard in ((CP,"save_now","not Boot.may_save_disk"), (CP,"_notification","not Boot.may_save_disk"),
                         (MAIN,"_save_settings","startup_input_is_managed()"),
                         ("game/living_world.gd","save_memory","not save_enabled"),
                         ("game/village_residents.gd","save_memory","not save_enabled")):
        contains(function(composed[p][1],mode),guard)
    contains(function(composed[C_POLICY][1],"may_save_disk"),"phase == LEGACY","phase == ADMITTED","path_matches")
    contains(function(product,"setup"),"_startup_managed_view()", "ManagedOfflineStatus.new()", "_setup_legacy_handheld_and_lan()")
    contains(function(product,"_setup_legacy_handheld_and_lan"),"Lan.new()", 'load("res://game/phone.gd")')
    ordered(function(village,"start_from_locked_boot"),"Engine.is_in_physics_frame()","space.intersect_ray",
            "space.intersect_shape","_slot_status(checkpoint, save_mode)", "_placed = true", "player.global_position = at")
    ordered(function(flow,"present_launch"),"still_valid","_cancel_launch()","if result_code==\"refused\" or not still_valid:",
            "committed = true", '_effect("scene_handoff"')
    ordered(function(menu,"present_launch_result"),"flow.present_launch", "_emit(effect)")
    ordered(function(menu,"_emit"),"_render()", "world_entry_approved.emit")
    check(not any(re.search(rb"\badmit_managed_solo\s*\(",raw) for p,(_,raw) in composed.items()
                  if p.startswith("game/") and p.endswith(".gd") and p!=CP),"arbiter composition contains writer-admission call")
    check(len(composed)==829 and git_tree(composed)=="dda628bacba165064d0129dd28c5d85759608018",
          "exact additional input-arbiter source tree changed")
    return composed, {"arbiter_patch":ARB_DIFF,"policy":ARB_POLICY,"derived_main":digest(app[MAIN]),
                      "derived_product_world":digest(app[PRODUCT]),"in_memory_tree":git_tree(composed),"count":len(composed),
                      "bytes":sum(len(raw) for _,raw in composed.values()),"source_only_no_receiver":True,
                      "managed_outcomes":["New: place_once + held","Continue: checkpoint_restored + restored"],
                      "writer_admission_conflicts_both_orders":True,"desktop_or_android_executed":False}


def main():
    a=argparse.ArgumentParser(description=__doc__)
    for group in ("stock-git","foundation","primary","guards","arbiter"):
        a.add_argument("--"+group,type=Path,required=True)
    o=a.parse_args()
    stock=public_stock(o.stock_git)
    foundation, rf=stock_and_foundation(stock,o.foundation,o.primary,o.guards)
    _, rs=exact_seam(stock,foundation,o.arbiter)
    out={"stock":STOCK,"stock_tree":STOCK_TREE,"foundation":rf,"checkpoint_arbiter_seam":rs,
         "real_saves_attempted":False,"native_executed":False,"CI_or_APK":False}
    print(jsonbytes(out).decode(),end="")


if __name__=="__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError, KeyError, IndexError) as e:
        print("REFUSE: "+str(e),file=sys.stderr)
        raise SystemExit(2)
