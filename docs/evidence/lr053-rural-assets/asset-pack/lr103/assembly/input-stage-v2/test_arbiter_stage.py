#!/usr/bin/env python3
"""Isolated exact-source derivation tests; no Godot, real profiles or release actions."""
import argparse
from contextlib import contextmanager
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
import derive_arbiter as d

COUNTS={"identity":0,"refusal":0,"transaction":0}
def check(v,msg,group):
    if not v:
        raise RuntimeError(group+": "+msg)
    COUNTS[group]+=1

def refuses(fn,args,expected):
    try:
        fn(*args)
    except (ValueError,OSError) as e:
        check(expected in str(e),str(e),"refusal")
    else:
        check(False,"unexpected acceptance "+expected,"refusal")

@contextmanager
def scratch():
    with tempfile.TemporaryDirectory(prefix="orom-lr103.",dir="/tmp") as p:
        yield Path(p)

FLAGS=("foundation-tools","foundation-root","stock-git","primary","guards","arbiter")
def cli(action,args,*options,env=None):
    cmd=[sys.executable,"-IB",str(HERE/"derive_arbiter.py"),action]
    for k,v in zip(FLAGS,args):
        cmd.extend(("--"+k,str(v)))
    cmd.extend(map(str,options))
    return subprocess.run(cmd,check=False,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=45,env=env)

def digest_paths(paths):
    paths=sorted((p for p in paths),key=lambda p:p.name)
    return {p.name:(d.sha(p.read_bytes()),p.stat().st_mtime_ns) for p in paths}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in FLAGS:
        p.add_argument("--"+k,type=Path,required=True)
    x=p.parse_args()
    args=tuple(getattr(x,k.replace("-","_")) for k in FLAGS)
    tools,parent,git,primary,guards,arbiter=args
    a,tree,rec,meta=d.derive(*args)
    base,stockrec,stockmeta=a.plan(git,primary,guards)
    reread=a.baseline(git)
    parent_seal=digest_paths([parent/a.MANIFEST,parent/a.RECEIPT])
    check(rec["candidate_tree"]=="dda628bacba165064d0129dd28c5d85759608018","exact derived tree","identity")
    check(rec["project_files"]==829 and rec["project_bytes"]==23753234,"exact derived project size","identity")
    check(rec["project_manifest_sha256"]=="26f98e96bda734ca8ae62212b99eec498ebada07333c7b1c4393cc4d4788b2e1",
          "full derived file manifest","identity")
    check(d.sha(stockmeta[a.RECEIPT])==d.FOUNDATION_RECEIPT and
          stockrec["candidate_tree"]==d.FOUNDATION_TREE,"requires previous physical exact foundation","identity")
    check(set(tree)-set(base)=={d.POLICY} and {n for n in base if tree[n]!=base[n]}==set(d.TARGET),
          "only arbiter's two exact targets and one addition","identity")
    check(tree[a.REPLACED]==base[a.REPLACED] and d.sha(tree[a.REPLACED][1])==a.GUARDED_CP,
          "no checkpoint patch collision","identity")
    check(tree["project.godot"]==base["project.godot"] and a.STOCK_SCENE in tree["project.godot"][1],
          "default stock scene remains exactly configured","identity")
    for n in ("game/main.tscn","game/lan_session.gd","game/living_world.gd","game/village_residents.gd","game/player.gd","game/touch_controls.gd"):
        check(tree[n]==reread[n],"retained exact public protected path "+n,"identity")
    rebind=rec["approved_non_target_context_rebind"]
    check(len(rec["exact_context_matches"])==8 and set(d.TARGET)<=set(rec["exact_context_matches"]),
          "8 other context pin matches; both patch preimages match","identity")
    check(rebind["original_sha256"]==a.STOCK_CP and rebind["combined_sha256"]==a.GUARDED_CP
          and rebind["write_overlap"] is False and rebind["writer_admitted"] is False,
          "exactly documented mismatch with different non-target roles","identity")
    check(len(rebind["witnesses"])==6,"all exact guarded checkpoint API anchors present","identity")
    check(rec["changes_since_foundation"]["game/main.gd"]["hunks"]==13 and
          rec["changes_since_foundation"]["game/product_world.gd"]["hunks"]==10,
          "23 exact reviewed arbiter hunks","identity")
    for k in ("runtime_integration","native","default_main_changed","startup_receiver_included","managed_writer_admitted",
              "native_engine_opened","APK_CI_PR"):
        check(rec[k] is False,"content does not claim "+k,"identity")
    for k in ("checkpoint_writer_held","living_world_sidecar_writer_held","village_resident_sidecar_writer_held","managed_writer_held"):
        check(rec[k] is True,"writer gate explicit "+k,"identity")
    macro=tree[a.REPLACED][1]
    check(macro.count(b"func admit_managed_solo(")==1 and
          b"not _startup_read_only()" in tree["game/main.gd"][1],"unused original helper does not authorize a caller","identity")
    for name,want in json.loads(meta[a.MANIFEST])["files"].items():
        m,b=tree[name]
        if (want["mode"],want["bytes"],want["sha256"],want["git_blob"])!=(m,len(b),d.sha(b),a.git_hash("blob",b)):
            check(False,"manifest member mismatch "+name,"identity")
    check(True,"all merged source bytes/modes/blob identities reproduced","identity")
    patch=arbiter/"handoff/startup-input-held.patch"
    for act,ec in (("plan",0),("integration",2)):
        val=cli(act,args)
        check(val.returncode==ec and json.loads(val.stdout)["receipt"]==rec,"CLI distinct plan vs held integration","identity")
    command=shutil.which("patch")
    check(command is not None,"independent exact external textual patch comparator available","identity")
    with scratch() as t:
        for n in d.TARGET:
            f=t/n;f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(base[n][1])
        result=subprocess.run([command,"--batch","--fuzz=0","--no-backup-if-mismatch","--forward","-p1","-i",str(patch.resolve())],
                              cwd=t,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=10,check=False)
        check(result.returncode==0,"independent GNU patch applies without fuzz/offset","identity")
        check(all((t/n).read_bytes()==tree[n][1] for n in d.TARGET),
              "independent textual patch application yields byte-identical postimages","identity")
    refuses(d.sections,(patch.read_bytes()+b"\n",),"not exact")
    sub=d.sections(patch.read_bytes())
    refuses(d.overlay_exact,(a,b"x"+base[d.TARGET[0]][1],sub[d.TARGET[0]]),"preimage changed")
    with scratch() as t:
        bad=t/"arbiter"
        shutil.copytree(arbiter,bad)
        mutated=args[:-1]+(bad,)
        f=bad/"game/lr102_startup_input_gate.gd"
        f.write_bytes(f.read_bytes()+b" ")
        check(cli("plan",mutated).returncode==1,"refuse changed gate bytes","refusal")
        shutil.copyfile(arbiter/"game/lr102_startup_input_gate.gd",f)
        (bad/"superseded-extra").mkdir()
        check(cli("plan",mutated).returncode==1,"reject mixed-version loose directory","refusal")
        (bad/"superseded-extra").rmdir()
        check(cli("plan",mutated).returncode==0,"exact source restored gate","refusal")
        old=t/"parent-copy"
        shutil.copytree(parent,old)
        changed=args[:1]+(old,)+args[2:]
        ws=old/"project"/a.REPLACED
        ws.write_bytes(reread[a.REPLACED][1])
        check(cli("plan",changed).returncode==1,"original stock checkpoint cannot substitute for required staged derivative","refusal")
        ws.write_bytes(base[a.REPLACED][1])
        main=old/"project"/d.TARGET[0]
        main.write_bytes(main.read_bytes()+b" ")
        check(cli("plan",changed).returncode==1,"moved target cannot be patched as exact preimage","refusal")
        main.write_bytes(base[d.TARGET[0]][1])
        check(cli("plan",changed).returncode==0,"byte-identical parent copy is accepted as evidence, not live state","refusal")
        fake=t/"foundation-tools"
        shutil.copytree(tools,fake)
        f=fake/"assemble.py"
        f.write_bytes(f.read_bytes()+b" ")
        check(cli("plan",(fake,)+args[1:]).returncode==1,"forged foundation program cannot certify parent","refusal")
    with scratch() as oldhome, scratch() as target:
        f=oldhome/"OROM-world-v2.save";f.write_bytes(b"synthetic old default")
        resident=oldhome/"orom-life.cfg";resident.write_bytes(b"synthetic unchanged")
        unmodified=digest_paths([f,resident])
        env=os.environ.copy()|{"HOME":str(oldhome),"XDG_DATA_HOME":str(oldhome),"XDG_CONFIG_HOME":str(oldhome)}
        check(cli("stage",args,"--scratch",parent.parent,"--opt-in-source-assembly",env=env).returncode==1,
              "explicit opt-in cannot replace original foundation","transaction")
        check(cli("stage",args,"--scratch",target,env=env).returncode==1 and not os.listdir(target),
              "separate staging requires explicit opt-in","transaction")
        original=d.derive
        d.derive=lambda *_:(a,tree,rec,meta|{"not_exact":b"X"})
        try:
            refuses(d.transact,("stage",target,args,a,tree,meta,True),"changed before publication")
        finally:
            d.derive=original
        check(not os.listdir(target),"stale sources cannot leave an active partial second tree","transaction")
        staged=cli("stage",args,"--scratch",target,"--opt-in-source-assembly",env=env)
        check(staged.returncode==0 and set(os.listdir(target))=={d.ACTIVE},"new whole arbiter tree staged atomically","transaction")
        check(cli("verify",args,"--scratch",target,env=env).returncode==0,"exact physical new stage readback","transaction")
        check(cli("stage",args,"--scratch",target,"--opt-in-source-assembly",env=env).returncode==1,
              "repeated assembly cannot overwrite","transaction")
        mod=target/d.ACTIVE/"project"/d.POLICY
        body=mod.read_bytes()
        mod.write_bytes(body+b" ")
        check(cli("retire",args,"--scratch",target,"--opt-in-source-assembly",env=env).returncode==1 and mod.exists(),
              "tampered candidate cannot be retired","transaction")
        mod.write_bytes(body)
        check(cli("retire",args,"--scratch",target,"--opt-in-source-assembly",env=env).returncode==0 and
              set(os.listdir(target))=={d.RETIRED},"atomic exact source retirement without deleting output","transaction")
        check((target/d.RETIRED/a.MANIFEST).read_bytes()==meta[a.MANIFEST],"retired complete manifest preserved","transaction")
        check(digest_paths([f,resident])==unmodified,"synthetic old saves and resident storage unchanged","transaction")
    a.stage_check(parent,base,stockmeta)
    check(digest_paths([parent/a.MANIFEST,parent/a.RECEIPT])==parent_seal,"original full foundation never changed","transaction")
    print(json.dumps({"checks":COUNTS,"total":sum(COUNTS.values()),"candidate_tree":rec["candidate_tree"],
                      "Godot_engine_started":False,"runtime_integration":False,"managed_writer_admitted":False},
                     sort_keys=True,indent=2))

if __name__=="__main__":
    main()

