#!/usr/bin/env python3
"""Independent adversarial fixture suite for the LR-101 source overlay."""
import argparse
from copy import deepcopy
import errno
import fcntl
import hashlib
import json
import os
from pathlib import Path
import runpy
import stat
import subprocess
import sys
import tempfile
from types import SimpleNamespace

HERE=Path(__file__).resolve().parent
v=SimpleNamespace(**runpy.run_path(str(HERE/"consume_overlay.py")))
REFUSALS=[]

SCOPES = ["clinic-porch-v2","school-lod-v1","shop-edges-v1"]
MAT = ["du-mat-v3","materializer-v1"]
CORRECTED = "house-transport-entry-v2"
STOCK = "house-transport-stock-v1"


def need(ok,error):
    if not ok:
        raise ValueError(error)


def expect(label,fn,*args):
    try:
        fn(*args)
    except ValueError:
        REFUSALS.append(label)
        return
    raise ValueError("accepted mutation: "+label)


def variant(x,path,value):
    q=deepcopy(x)
    level=q
    for k in path[:-1]:
        level=level[k]
    if value is Ellipsis:
        del level[path[-1]]
    else:
        level[path[-1]]=value
    return q


def census(p,metadata=False):
    rows={}
    for x in p.rglob("*"):
        st=x.lstat()
        mode=stat.S_IMODE(st.st_mode)
        extra=(st.st_ino,st.st_mtime_ns,st.st_ctime_ns) if metadata else ()
        if x.is_symlink():
            proof=(mode,"symlink",os.readlink(x))
        elif x.is_dir():
            proof=(mode,"directory")
        else:
            need(x.is_file(),"unsupported scratch fixture")
            proof=(mode,st.st_nlink,hashlib.sha256(x.read_bytes()).hexdigest())
        rows[x.relative_to(p).as_posix()]=proof+extra
    return rows


def invoke(opts,root,phase,selected,extra=(),code=0):
    args=[sys.executable,"-IB",str(HERE/"consume_overlay.py"),phase,
          "--planner",str(opts.planner),"--bundle",str(opts.bundle),"--scratch",str(root)]
    for k in selected:
        args.extend(("--select",k))
    p=subprocess.run(args+list(map(str,extra)),capture_output=True,check=False,timeout=30)
    need(p.returncode==code,f"{phase} expected {code}, got {p.returncode}: {p.stderr[:900]!r}")
    if code==1:
        need(not p.stdout and p.stderr.startswith(b"OVERLAY_REFUSED:"),"refusal is crash or partial success")
    return p.stdout


def materialize(opts,anchors,selected):
    plan,raw=v.plan_from(opts.planner,opts.bundle,selected)
    return plan,v.compile_plan(plan,raw,anchors,opts.bundle,selected)


def mutate_semantics(opts,anchors):
    chosen=[*SCOPES,*MAT,"civic-visual-v1"]
    plan,projection=materialize(opts,anchors,chosen)
    bindings=plan["binding_operations"]
    selector=bindings["du-mat-v3"]["roles"]["du_hujra.matched_selector"]
    c,default,mat=anchors
    def previous(scope,role):
        spec=default["buildings"][scope]["roles"][role]
        pin=default["payload_files"][spec["file"]]
        return {k:pin[k] for k in ("sha256","git_blob","bytes")} | {
            "repo_path":pin["source_path"],"commit":pin["source_commit"],"json_pointer":spec.get("json_pointer")
        }
    for label,path,value in [
        ("activation inflation",["activation_permitted"],True),
        ("select partial subset",["selected_ids"],chosen[:-1]),
        ("multiply IDs",["selected_ids"],chosen+[chosen[-1]]),
        ("missing record",["binding_operations","school-lod-v1"],Ellipsis),
        ("binding moved into evidence",["evidence_operations","clinic-porch-v2"],bindings["clinic-porch-v2"]),
        ("stale generation",["selection_state"],"BASELINE_ONLY_NO_OVERLAY"),
        ("drop legacy hold",["hold_states","legacy_siting"],Ellipsis),
        ("claim device acceptance",["hold_states","mobile","status"],"PASS"),
        ("claim staff release authority",["hold_states","release","owner"],"J1"),
        ("remove actual front-lock atom",["binding_operations","shop-edges-v1","roles","grocery.support_additions"],Ellipsis),
        ("crossed shop valid pointer",["binding_operations","shop-edges-v1","roles","general.support_additions","json_pointer"],
          bindings["shop-edges-v1"]["roles"]["grocery.support_additions"]["json_pointer"]),
        ("stale school LOD recipe",["binding_operations","school-lod-v1","roles","school.lod_policy"],
         previous("school","lod_policy")),
        ("clinic previous collider",["binding_operations","clinic-porch-v2","roles","clinic.fixed_proxy_contract"],
         previous("clinic","fixed_proxy_contract")),
        ("mat with old near bytes and digest",["binding_operations","du-mat-v3","roles","du_hujra.near"],
         previous("du_hujra","near")),
        ("mat with old collision",["binding_operations","du-mat-v3","roles","du_hujra.overhead_contract"],
         previous("du_hujra","overhead_contract")),
        ("mat with old selector",["binding_operations","du-mat-v3","roles","du_hujra.matched_selector"],
         previous("du_hujra","matched_selector")),
        ("mat with missing optional collision",["binding_operations","du-mat-v3","roles","du_hujra.overhead_contract"],
         Ellipsis),
        ("mat with alternative honest pointer",["binding_operations","du-mat-v3","roles","du_hujra.overhead_contract"],selector),
        ("mat mutates retained far",["binding_operations","du-mat-v3","roles","du_hujra.far"],
         previous("du_hujra","far")),
        ("replaced baseline dependency list",["binding_operations","shop-edges-v1","requires"],{}),
        ("valid wrong old LOD in prerequisite",["binding_operations","shop-edges-v1","requires","grocery.near"],
         previous("grocery","far")),
        ("same role also claimed as evidence",["binding_operations","clinic-porch-v2","evidence_roles"],
         {"clinic.fixed_proxy_contract":bindings["clinic-porch-v2"]["roles"]["clinic.fixed_proxy_contract"]}),
        ("mat graph dependency silently dropped",["binding_operations","du-mat-v3","requires_selection"],[]),
        ("source owners' cut changed",["owner_cut"],"0"*40),
        ("present stock archive as activation",["binding_operations","school-lod-v1","mode"],"ACTIVATE_IN_GAME"),
        ("native authority claims",["binding_operations","school-lod-v1","native_authority"],True),
        ("evidence contains arbitrary code",["evidence_operations","materializer-v1","roles"],
         {"local_code":{"repo_path":"helper.py","commit":"0"*40,"git_blob":"0"*40,"bytes":0}}),
    ]:
        x=variant(plan,path,value)
        need(v.canonical(x)!=v.canonical(plan),"non-mutating check "+label)
        expect(label,v.compile_plan,x,v.canonical(x),anchors,opts.bundle,chosen)
    for label,request in [
        ("duplicate-select",["clinic-porch-v2","clinic-porch-v2"]),
        ("unknown-select",["future"]),
        ("mat alone",["du-mat-v3"]),
        ("archive pair",[STOCK,CORRECTED]),
        ("stock/mat",[STOCK,*MAT]),
        ("entry/mat",[CORRECTED,*MAT]),
    ]:
        expect(label,v.check_choice,request)
    expect("duplicate hold key",v.parse,b'{"hold_states":{}, "hold_states":{}}')
    expect("duplicate nested role key",v.parse,b'{"roles":{"near":{},"near":{}}}')
    expect("numeric fake proof",v.parse,b'{"native":NaN}')
    one,ref=materialize(opts,anchors,[CORRECTED])
    other,_=materialize(opts,anchors,[STOCK])
    swapped=variant(one,["evidence_operations",CORRECTED,"roles"],other["evidence_operations"][STOCK]["roles"])
    expect("identical archive publisher but wrong zip generation",v.compile_plan,
           swapped,v.canonical(swapped),anchors,opts.bundle,[CORRECTED])
    return projection


def positive(opts,anchors,parent):
    summaries={}
    for label,choice in (
        ("baseline_no_overlay",[]),
        ("clinic_school_two_shops",SCOPES),
        ("all_contracts_and_visual",[*SCOPES,*MAT,"civic-visual-v1"]),
        ("corrected_transport_evidence",[CORRECTED]),
        ("old_stock_transport_evidence",[STOCK])
    ):
        root=parent/label
        root.mkdir(mode=0o700)
        _,compiled=materialize(opts,anchors,choice)
        got=invoke(opts,root,"preview",choice)
        need(not list(root.iterdir()) and got==compiled.receipt,"preview emitted work")
        active=invoke(opts,root,"stage",choice)
        state=census(root,True)
        need(active==got and len(list(root.iterdir()))==1 and
             invoke(opts,root,"verify",choice)==got and census(root,True)==state,
             "stage/verify mismatch")
        need(sha(active)==sha((root/v.DEST/v.SEAL).read_bytes()),"unsealed receipt")
        if "transport" in label:
            entries=json.loads(got)["payload"]
            need(sum(x.endswith(".zip") for x in entries)==1 and
                 not any(x.startswith("bindings/") for x in entries),
                 "evidence archive activated or interpreted")
        inactive=invoke(opts,root,"rollback",choice)
        need(not list(root.iterdir()) and json.loads(inactive)["scratch_restored_empty"] is True,
             "exact rewind failed")
        summaries[label]={"selection":sorted(choice),"files":len(compiled.entries),
                          "bytes":sum(map(len,compiled.entries.values())),
                          "receipt_sha256":sha(got),"rollback_sha256":sha(inactive)}
    # Repeat across the same physical directory to check neither an opt-in
    # nor its selected role dictionary becomes sticky after exact retirement.
    reused=parent/"cross-profile-reuse"
    reused.mkdir(mode=0o700)
    inode=reused.stat().st_ino
    full=[*SCOPES,*MAT,"civic-visual-v1"]
    results=[]
    for requested in ([],full,[]):
        r=invoke(opts,reused,"stage",requested)
        need(invoke(opts,reused,"verify",requested)==r,"a reused scope cannot verify")
        invoke(opts,reused,"rollback",requested)
        need(reused.stat().st_ino==inode and not list(reused.iterdir()),"scratch identity or bytes not restored")
        results.append(sha(r))
    need(results==[summaries["baseline_no_overlay"]["receipt_sha256"],
                   summaries["all_contracts_and_visual"]["receipt_sha256"],
                   summaries["baseline_no_overlay"]["receipt_sha256"]],"persisted optional selection")
    return summaries,results


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def frozen_before_after(opts,parent,exact):
    root=parent/"scratch"
    root.mkdir(mode=0o700)
    outside=parent/"unrelated"
    outside.mkdir(mode=0o700)
    marker=outside/"untouched"
    marker.write_text("keep exact",encoding="utf-8")
    def cli_refuses(label,which,selection,attempt=root,extra=()):
        snapshot=census(parent,True)
        invoke(opts,attempt,which,selection,extra=extra,code=1)
        need(census(parent,True)==snapshot,"unexpected mutation on refusal: "+label)
        REFUSALS.append(label)
    cli_refuses("real existing outside payload", "stage",[],outside)
    rel=parent/"alias"
    rel.symlink_to(outside)
    cli_refuses("linked unrelated scratch","stage",[],rel)
    project=parent/"fake-project"
    project.mkdir(mode=0o700)
    (project/"project.godot").write_text("only isolated local test marker")
    q=project/"scratch"
    q.mkdir(mode=0o700)
    cli_refuses("worktree guard even empty","stage",[],q)
    cli_refuses("missing mat dep from CLI","stage",["du-mat-v3"])
    cli_refuses("duplicate CLI selection","stage",["school-lod-v1","school-lod-v1"])
    cli_refuses("mutually incompatible archive pointers from CLI","stage",[STOCK,CORRECTED])
    cli_refuses("explicit mat + old archive from CLI","stage",[STOCK,*MAT])
    root.chmod(0o750)
    cli_refuses("nonprivate root","stage",[])
    root.chmod(0o700)
    fd=os.open(root,os.O_DIRECTORY)
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        cli_refuses("contended guarded scratch","stage",[])
        cli_refuses("contended read-only preview","preview",[])
    finally:
        os.close(fd)
    spec=parent/"comparison.json"
    spec.write_bytes(b'{"selected_ids":[],"selected_ids":["school-lod-v1"]}\n')
    cli_refuses("duplicate JSON member in proposed plan","stage",["school-lod-v1"],extra=("--compare-plan",spec))
    spec.write_bytes(b'{"selected_ids":["school-lod-v1"]}\n')
    cli_refuses("partially proposed opt-in despite valid primary plan","stage",["school-lod-v1"],
                extra=("--compare-plan",spec))
    noauth=invoke(opts,root,"stage",SCOPES,extra=("--activation",),code=2)
    need(not list(root.iterdir()) and json.loads(noauth)["activation_permitted"] is False,
         "readiness request changed scratch")
    full=[*SCOPES,*MAT,"civic-visual-v1"]
    invoke(opts,root,"stage",full)
    cli_refuses("double stage cannot replace chosen tree","stage",full)
    cli_refuses("switch to old profile cannot verify new snapshot","verify",SCOPES)
    cli_refuses("partial choice cannot rollback full tree","rollback",SCOPES)
    f=root/v.DEST
    near=json.loads(exact.receipt)["binding_proposals_not_installed_in_baseline"]["du_hujra.near"]
    path=f/near["proposed_exact_source"]["file"]
    good=path.read_bytes()
    stock=opts.bundle/"sources"/near["previous_baseline"]["source_path"]
    wrong=stock.read_bytes()
    need(len(good)==len(wrong) and good!=wrong,"not the actual equal-byte-length stock substitution")
    path.write_bytes(wrong)
    cli_refuses("same-size baseline near in optional overlay","verify",full)
    cli_refuses("same-size baseline near cannot rollback","rollback",full)
    path.write_bytes(good)
    one=f/"rogue-dir"
    one.mkdir(mode=0o700)
    cli_refuses("unexpected empty folder","rollback",full)
    one.rmdir()
    hard=outside/"linked-owned-test-file"
    hard.write_bytes(good)
    hard.chmod(0o600)
    path.unlink()
    path.hardlink_to(hard)
    cli_refuses("external hardlink cannot verify","verify",full)
    cli_refuses("external hardlink cannot be retired","rollback",full)
    need(hard.read_bytes()==good and hard.stat().st_nlink==2,"hardlink alias was altered")
    path.unlink()
    path.write_bytes(good)
    path.chmod(0o600)
    invoke(opts,root,"rollback",full)
    need(not list(root.iterdir()) and marker.read_text()=="keep exact","outside collateral change")

    # Remove or alter actual pinned witnesses in a disposable complete source bundle.
    from shutil import copytree
    cart=parent/"bundle-copy"
    copytree(opts.bundle,cart)
    private=SimpleNamespace(planner=opts.planner,bundle=cart)
    items=[
        ("invalid ledger history",cart/"ledger/receipt.md",b"\n"),
        ("altered baseline materializer digest",cart/"anchors/materializer-default.json",b" "),
        ("lost matched Du overlay",cart/"sources"/next(
          k for k in v.UPSTREAM_PUB["du-mat-v3"]["files"] if k.endswith("/mat-contract-v3.json")),None),
        ("altered old partner needed by overlay",cart/"sources"/near["previous_baseline"]["source_path"],b"\x00"),
    ]
    for label,target,damage in items:
        old=target.read_bytes()
        if damage is None:
            target.unlink()
        else:
            target.write_bytes(old+damage)
        before=census(parent,True)
        invoke(private,root,"stage",full,code=1)
        need(census(parent,True)==before,"partial install escaped a missing pin")
        target.write_bytes(old)
        REFUSALS.append(label)


def atomic_checks(opts,anchors,parent):
    root=parent/"atomic-boundary"
    root.mkdir(mode=0o700)
    _,exact=materialize(opts,anchors,SCOPES)
    namespace=v.operate.__globals__
    rename=namespace["rename_new"]
    marks=[]
    def monitored(fd,src,dst):
        a,b=(root/src),(root/dst)
        need(not b.exists(),"inspected rename would overwrite prior target")
        v.sealed(a,exact.entries)
        before=census(a)
        rename(fd,src,dst)
        need(not a.exists() and census(b)==before,"one-shot rename did not preserve full tree")
        marks.append("stage" if dst==v.DEST else "rollback")
    namespace["rename_new"]=monitored
    try:
        v.operate("stage",root,exact)
        v.operate("rollback",root,exact)
    finally:
        namespace["rename_new"]=rename
    need(marks==["stage","rollback"] and not list(root.iterdir()),"actual atomic path not witnessed")
    def interrupted(fd,src,dst):
        raise OSError(errno.EIO,"synthetic pre-install failure")
    namespace["rename_new"]=interrupted
    try:
        try:
            v.operate("stage",root,exact)
        except OSError as e:
            need(e.errno==errno.EIO and not list(root.iterdir()),"partial stage did not retreat")
            REFUSALS.append("injected failure before install restored identical clean directory")
        else:
            raise ValueError("fault injection did not fail")
    finally:
        namespace["rename_new"]=rename
    v.operate("stage",root,exact)
    previous=census(root,True)
    namespace["rename_new"]=interrupted
    try:
        try:
            v.operate("rollback",root,exact)
        except OSError as e:
            need(e.errno==errno.EIO and previous==census(root,True),"failed retirement erased or changed data")
            REFUSALS.append("injected failure before retirement leaves sealed exact tree")
        else:
            raise ValueError("retirement failure not surfaced")
    finally:
        namespace["rename_new"]=rename
    v.operate("rollback",root,exact)
    need(not list(root.iterdir()),"post-fault rollback not exact")
    return marks


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("planner","bundle","scratch"):
        p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args()
    a.planner=v.planner_snapshot(a.planner)
    a.bundle=v.real_dir(a.bundle)
    a.scratch=v.work_guard(a.scratch,[HERE,a.planner,a.bundle])
    before=(census(a.planner,True),census(a.bundle,True))
    try:
        anchors=v.anchored(a.bundle)
        exact=mutate_semantics(a,anchors)
        with tempfile.TemporaryDirectory(dir=a.scratch,prefix="lr101-peer-") as dir:
            parent=Path(dir)
            rows,cycle=positive(a,anchors,parent)
            frozen_before_after(a,parent,exact)
            marks=atomic_checks(a,anchors,parent)
    finally:
        need(before==(census(a.planner,True),census(a.bundle,True)),"verified source artifacts were mutated")
    summary={"lifecycles":rows,"same_scratch_default_opt_in_default_receipt_sha256":cycle,
             "all_pinned_inputs_unchanged":True,
             "refusal_count":len(REFUSALS),"refusals":REFUSALS,"observed_no_replace_boundaries":marks,
             "unverified":["native","placement","device","packaging","release"],
             "scope":"trusted sealed LR-101 scratch projection only"}
    sys.stdout.buffer.write(v.canonical(summary))


if __name__=="__main__":
    main()
