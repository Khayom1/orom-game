#!/usr/bin/env python3
"""Source-only tests for LR-103 reconstruction, conflict refusal, and isolated retirement."""
import argparse
from contextlib import contextmanager
import hashlib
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
import assemble as a

COUNTS={"identity":0,"refusal":0,"transaction":0}

def check(x,label,group="identity"):
    if not x:
        raise RuntimeError(group+": "+label)
    COUNTS[group]+=1

def refused(fn,args,needle,group="refusal"):
    try:
        fn(*args)
    except (a.Refused,OSError) as e:
        check(not needle or needle in str(e),str(e),group)
    else:
        check(False,"unexpected acceptance: "+needle,group)

@contextmanager
def box():
    with tempfile.TemporaryDirectory(prefix="orom-lr103.",dir="/tmp") as p:
        yield Path(p)

def run(action,pieces,*flags,env=None):
    g,p,c=pieces
    return subprocess.run([sys.executable,"-IB",str(HERE/"assemble.py"),action,
                           "--stock-git",str(g),"--primary",str(p),"--guards",str(c),*map(str,flags)],
                          stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=45,check=False,env=env)

def identity(z,manifest,pieces,stock,stage):
    check(z["candidate_tree"]=="3e6c0f04835de982ab9ac30e17a6382577307de9","canonical foundation Git tree")
    check(z["project_file_manifest_sha256"]=="609df9036056dfd000a596d49edb268b2ed08cdc22b7510976ddd7eabdc852d6",
          "canonical complete file manifest")
    check(z["project_count"]==828 and z["project_bytes"]==23738647 and z["stock_count"]==812,
          "full executable-source byte count")
    check(z["stock_tree"]==a.STOCK_TREE and z["base"]==a.BASE,"historical remote objects pinned")
    check(set(manifest["files"])==set(stage) and manifest["tree"]==z["candidate_tree"],"every assembled file in manifest")
    check(len(z["changed"])==17 and sum(v["op"]=="ADD" for v in z["changed"].values())==16,"only 16 allowed module additions")
    check({x for x in stock if stock[x]!=stage[x]}=={"game/world_save.gd"},"sole exact one-file patch")
    check(z["changed"]["game/world_save.gd"]["after"]==a.GUARDED_CP,"approved WorldCheckpoint derivative")
    check(z["changed"]["game/world_save.gd"]["hunks"]==9,"exact reviewed unified diff hunk count")
    for n in ("project.godot","game/main.tscn","game/main.gd","game/product_world.gd","game/lan_session.gd",
              "game/living_world.gd","game/village_residents.gd","game/touch_controls.gd","game/player.gd"):
        check(stock[n]==stage[n],"keep old public source "+n)
    check(z["stock_fallback_entry"]=="res://game/main.tscn" and not z["default_entry_changed"],"no default main switch")
    check("game/lan_session.gd" in z["static_dependencies_present"]["game/lr099/lan_group_session.gd"],"extends closure")
    check(any(n.startswith("game/lr103_dialogue/") for n in stage)
          and any(n.startswith("game/lr103_legacy/") for n in stage),"isolated dialogue and legacy modules")
    check(not any("checkpoint_gate_native" in n or "lr099_startup_menu_test" in n for n in stage),"author test scripts never installed")
    for k in ("live_activated","Godot_engine_started","integration_ready","native_verified","APK_or_CI",
              "private_J1_checkpoint_recovered","writes_user_data","managed_writer_admitted"):
        check(z[k] is False,"held "+k)
    check(all(v["status"]=="HOLD" for v in z["outstanding"].values()) and len(z["outstanding"])==8,"explicit release holds")
    for command,ret in (("plan",0),("integration",2)):
        r=run(command,pieces)
        check(r.returncode==ret and json.loads(r.stdout)["receipt"]==z and not r.stderr,
              "same physical manifest even when integration explicitly refuses")
    for n in sorted(stage):
        want=manifest["files"][n];mode,data=stage[n]
        if (want["mode"],want["git_blob"],want["sha256"],want["bytes"])!=(mode,a.git_hash("blob",data),a.sha(data),len(data)):
            check(False,"manifest mismatch "+n)
    check(True,"all 828 raw staged plans match mode/bytes/Git blob/SHA-256")

def negatives(pieces,stock,stage):
    g,p,c=pieces
    for test in (".git/config","foo/.godot/cache","foo/../bar","foo/","a\tb","//root",".","with space","x."):
        refused(a.parts,(test,),"unsafe")
    for rows in ({"a":("100644","a"*40),"a/x":("100644","b"*40)},
                 {"a/x":("100644","a"*40),"A/y":("100644","b"*40)},
                 {"a/x":("100644","x"*40)},{"a/x":("120000","a"*40)}):
        refused(a.tree_id,(rows,),"")
    check(a.conflict("GAME/WORLD_SAVE.GD",{"game/world_save.gd"}) and
          a.conflict("game",{"game/world_save.gd"}),"file and prefix collision refused","refusal")
    patch=(c/"checkpoint"/"handoff"/"world-save-held.patch").read_bytes()
    refused(a.patch_one,(stock["game/world_save.gd"][1]+b"x",patch),"preimage")
    refused(a.patch_one,(stock["game/world_save.gd"][1],patch.replace(b"game/world_save.gd",b"game/main.gd")),"pin differs")
    check(stage["game/world_save.gd"][1]==a.patch_one(stock["game/world_save.gd"][1],patch)[0],
          "exact deterministic checkpoint replay","refusal")
    with box() as t:
        wrong=t/"wrong-git"
        wrong.mkdir()
        check(run("plan",(wrong,p,c)).returncode==1,"unauthorized/incomplete Git object store refused","refusal")
        prim=t/"primary"
        guards=t/"guards"
        shutil.copytree(p,prim)
        shutil.copytree(c,guards)
        mutated=(g,prim,guards)
        (prim/"menu").rename(prim/"old-menu")
        check(run("plan",mutated).returncode==1,"missing exact v3 menu refuses complete tree","refusal")
        (prim/"old-menu").rename(prim/"menu")
        for k,n in (("menu","game/lr099_startup/startup_flow.gd"),("dialogue","dialogue_host_bridge.gd"),
                    ("lan","game/lr099/lan_group_session.gd"),("village","game/village_start_adapter.gd")):
            f=prim/k/n;orig=f.read_bytes(); f.write_bytes(b"X"+orig[1:])
            check(run("plan",mutated).returncode==1,"reject source mix in "+k,"refusal")
            f.write_bytes(orig)
        for n in ("checkpoint","legacy"):
            f=guards/n/"README.md";orig=f.read_bytes(); f.write_bytes(b"X"+orig[1:])
            check(run("plan",mutated).returncode==1,"reject mismatched optional guard "+n,"refusal")
            f.write_bytes(orig)
        (guards/"old-checkpoint").mkdir()
        check(run("plan",mutated).returncode==1,"unexpected guard family cannot join allowlist","refusal")
        (guards/"old-checkpoint").rmdir()
        f=prim/"menu"/"source-receipt.json"
        orig=f.read_bytes();f.unlink()
        target=t/"same-content";target.write_bytes(orig)
        f.symlink_to(target)
        check(run("plan",mutated).returncode==1,"deny identical-byte symlink outside bundle","refusal")
        f.unlink();os.link(target,f)
        check(run("plan",mutated).returncode==1,"deny identical-byte hardlink outside guard ownership","refusal")
        f.unlink();f.write_bytes(orig)
        check(run("plan",mutated).returncode==0,"restore exact locks recovers only full plan","refusal")

def transactions(pieces,stage,z,meta):
    with box() as external:
        user=external/"dummy-home"
        user.mkdir()
        old={}
        for n,b in (("OROM-world-v2.save",b"SYNTHETIC OLD DEFAULT"),("OROM-world-v2-slot-07.save",b"PRIVATE FIXTURE ONLY"),
                    ("OROM-village.json",b'{"sentinel":true}'),("orom-life.cfg",b"synthetic memory")):
            f=user/n;f.write_bytes(b);old[n]=(a.sha(b),f.stat().st_mtime_ns)
        env=os.environ.copy()|{"HOME":str(user),"XDG_DATA_HOME":str(user),"XDG_CONFIG_HOME":str(user),
                              "XDG_CACHE_HOME":str(user)}
        with box() as t:
            check(run("stage",pieces,"--scratch",t,env=env).returncode==1 and not os.listdir(t),
                  "write opt-in cannot be implied","transaction")
            placed=t/"OROM-world-v2.save"
            placed.write_bytes(b"SYNTHETIC DIRTY SCRATCH")
            check(run("stage",pieces,"--scratch",t,"--opt-in-source-assembly",env=env).returncode==1 and
                  placed.read_bytes()==b"SYNTHETIC DIRTY SCRATCH","guard refuses pre-existing old slot in scratch", "transaction")
            placed.unlink()
            bad=external/"alias";bad.symlink_to(t)
            check(run("stage",pieces,"--scratch",bad,"--opt-in-source-assembly",env=env).returncode==1,
                  "alias of private scratch is not a valid destination","transaction")
            path=t
            prior=a.write_file
            count=[]
            def interrupted(*args):
                count.append(args[0])
                if len(count)==7:
                    raise OSError("author interruption fixture before publish")
                return prior(*args)
            a.write_file=interrupted
            try:
                refused(a.transaction,("stage",path,pieces,stage,z,meta,True),"interruption","transaction")
            finally:
                a.write_file=prior
            check(not os.listdir(t),"failed staging left no partial project","transaction")
            r=run("stage",pieces,"--scratch",t,"--opt-in-source-assembly",env=env)
            check(r.returncode==0 and set(os.listdir(t))=={a.ACTIVE},"one exact source tree atomically appeared","transaction")
            check(json.loads(r.stdout)["receipt"]==z,"physical staged byte receipt exact","transaction")
            active=t/a.ACTIVE
            check((active/"project"/"project.godot").read_bytes()==stage["project.godot"][1] and
                  (active/a.MANIFEST).read_bytes()==meta[a.MANIFEST],"actual project file and manifest readback","transaction")
            check(not (active/"project"/".godot").exists() and not (active/"project"/".git").exists(),
                  "no engine cache or checkout state","transaction")
            check(run("verify",pieces,"--scratch",t,env=env).returncode==0,"entire physical source reverified","transaction")
            check(run("stage",pieces,"--scratch",t,"--opt-in-source-assembly",env=env).returncode==1,
                  "never replace existing candidate","transaction")
            check(run("retire",pieces,"--scratch",t,env=env).returncode==1 and (active/"project").is_dir(),
                  "retirement requires explicit authorization","transaction")
            f=active/"project"/"game"/"main.gd"
            original=f.read_bytes()
            f.write_bytes(original+b"\n")
            check(run("verify",pieces,"--scratch",t,env=env).returncode==1,"modified stock body refuses readback","transaction")
            check(run("retire",pieces,"--scratch",t,"--opt-in-source-assembly",env=env).returncode==1 and f.exists(),
                  "modified candidate refuses potential destructive retirement","transaction")
            f.write_bytes(original)
            r=run("retire",pieces,"--scratch",t,"--opt-in-source-assembly",env=env)
            check(r.returncode==0 and set(os.listdir(t))=={a.RETIRED},"atomically retire exact verified source only","transaction")
            check((t/a.RETIRED/a.MANIFEST).read_bytes()==meta[a.MANIFEST],"retired tree keeps exact receipt","transaction")
            check(run("stage",pieces,"--scratch",t,"--opt-in-source-assembly",env=env).returncode==1,
                  "retired workspace is not a clean stage","transaction")
        current={p.name:(a.sha(p.read_bytes()),p.stat().st_mtime_ns) for p in user.iterdir()}
        check(current==old,"synthetic old saves and resident sidecars unchanged","transaction")

def main():
    cli=argparse.ArgumentParser(description=__doc__)
    for n in ("stock-git","primary","guards"):
        cli.add_argument("--"+n,type=Path,required=True)
    x=cli.parse_args()
    inputs=(x.stock_git,x.primary,x.guards)
    stage,receipt,meta=a.plan(*inputs)
    stock=a.baseline(x.stock_git)
    identity(receipt,json.loads(meta[a.MANIFEST]),inputs,stock,stage)
    negatives(inputs,stock,stage)
    transactions(inputs,stage,receipt,meta)
    print(json.dumps({"checks":COUNTS,"total":sum(COUNTS.values()),"candidate_tree":receipt["candidate_tree"],
                      "plan_only_native":False,"Godot_engine_started":False,"runtime_integration":False},
                     sort_keys=True,indent=2))

if __name__=="__main__":
    main()

