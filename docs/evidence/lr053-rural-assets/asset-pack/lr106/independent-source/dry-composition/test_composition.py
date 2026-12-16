#!/usr/bin/env python3
"""Independent GNU patch and physical/source-only refusal tests for the dedicated dry composition."""
import argparse
import difflib
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import types

HERE=Path(__file__).absolute().parent
COMPOSE="b975fdace6a65ded090f16eeb2232f3e8c548376843d26939846cbe886eaf422"

def require(p,msg):
    if not p: raise ValueError(msg)

def load_compose():
    candidate=HERE/"compose.py"
    b=candidate.read_bytes()
    require(hashlib.sha256(b).hexdigest()==COMPOSE,"unexpected compose.py source")
    m=types.ModuleType("lr106_composition_immutable")
    m.__file__=str(candidate);sys.modules[m.__name__]=m
    exec(compile(b,str(candidate),"exec"),m.__dict__)
    return m

def args(p):
    for n in ("parent","stage-public","stage-peer","stock-git","names","name-peer","travel","travel-peer","hydration-receipt","out"):
        p.add_argument("--"+n,type=Path,required=True)
    p.add_argument("--emit-patch",action="store_true")

def delta(m,parent,final):
    paths=sorted(f for f in final if f not in parent or final[f]!=parent[f])
    output=[]
    for f in paths:
        raw0=parent[f][1] if f in parent else b""
        raw1=final[f][1]
        before=b"a/"+f.encode() if f in parent else b"/dev/null"
        after=b"b/"+f.encode()
        pieces=difflib.diff_bytes(difflib.unified_diff,raw0.splitlines(keepends=True),raw1.splitlines(keepends=True),
                                 fromfile=before,tofile=after,lineterm=b"\n")
        output.extend([b"diff --git a/"+f.encode()+b" b/"+f.encode()+b"\n",*pieces])
    require(len(paths)==6 and m.CORE in paths,"combined delta changes exact old paths only")
    return b"".join(output)

def gnu(work,blob,rev=False):
    proc=subprocess.run(["patch","--batch","--fuzz=0","--no-backup-if-mismatch","-p1",
                         "-R" if rev else "--forward"],cwd=work,input=blob,
                        env={"PATH":os.defpath,"LC_ALL":"C"},stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15)
    require(proc.returncode==0,"GNU exact context patch refused: "+proc.stdout.decode(errors="replace")+
            proc.stderr.decode(errors="replace"))

def main():
    parser=argparse.ArgumentParser(description=__doc__);args(parser);a=parser.parse_args()
    m=load_compose()
    final,manifest,receipt=m.make(a)
    parent=m.inventory(a.parent/"project")
    actual=a.out.absolute()/m.DRY
    combined=delta(m,parent,final)
    if a.emit_patch:
        sys.stdout.buffer.write(combined);return
    m.verify_output(actual,final,manifest,receipt)
    source_root=m.output_root(a.out,a)
    require(not (actual/"assembly-receipt.json").exists() and not (actual/"source-manifest.json").exists(),
            "dry output passes native expected metadata filename")
    # Refuse overwrite of actual already-composed artifact, no filesystem write.
    before=(actual/m.RECEIPT).read_bytes()
    require(m.refuse(lambda:m.create(source_root,final,manifest,receipt)) and before==(actual/m.RECEIPT).read_bytes(),
            "refused repeat compose modified frozen output")
    label=m.bounded_file(a.names,"handoff/labels-only.patch",m.NAME_PATCH)[1]
    travel=m.bounded_file(a.travel,"patch/lr106-travel-spine.patch",m.TRAVEL_PATCH)[1]
    results={}
    with tempfile.TemporaryDirectory(prefix="orom-lr106-dry-peer-test-",dir="/tmp") as work:
        temp=Path(work)
        delta_paths=set(m.T_FILES)|set(m.N_FILES)
        for i,(left,right) in enumerate([(travel,label),(label,travel)]):
            small=temp/f"order-{i}"
            (small/"game").mkdir(parents=True)
            for f in delta_paths: (small/f).write_bytes(parent[f][1])
            for item in (left,right): gnu(small,item)
            require(all((small/f).read_bytes()==final[f][1] for f in delta_paths),"GNU dual forward differs from exact output")
            for item in (right,left): gnu(small,item,True)
            require({p.relative_to(small).as_posix() for p in small.rglob("*") if p.is_file()}==delta_paths and
                    all((small/f).read_bytes()==parent[f][1] for f in delta_paths),"GNU dual reverse differs from exact parent")
            results[f"gnu_zero_fuzz_exact_forward_and_reverse_order_{i}"]=True
        small=temp/"single-combined";(small/"game").mkdir(parents=True)
        for f in delta_paths:(small/f).write_bytes(parent[f][1])
        (small/"game/lr106_travel").mkdir()
        gnu(small,combined)
        require(all((small/f).read_bytes()==final[f][1] for f in delta_paths|{m.CORE}),"combined diff drift")
        results["combined_readonly_delta_applies_to_exact_input_on_synthetic_copy"]=True
        # Filesystem negative tests use only throwaway data in this random private directory.
        samples=temp/"samples";samples.mkdir(mode=0o700)
        (samples/"good.gd").write_bytes(b"probe\n")
        aliases=samples/"alias.gd";aliases.symlink_to(samples/"good.gd")
        require(m.refuse(lambda:m.bounded_file(samples,"alias.gd")),"symlink source accepted")
        aliases.unlink()
        hard=samples/"hard.gd";os.link(samples/"good.gd",hard)
        require(m.refuse(lambda:m.bounded_file(samples,"good.gd")),"hardlink source accepted")
        hard.unlink()
        (samples/"case.gd").write_bytes(b"A")
        (samples/"Case.gd").write_bytes(b"B")
        require(m.refuse(lambda:m.inventory(samples)),"casefold collision accepted")
        (samples/"Case.gd").unlink()
        (samples/"empty").mkdir()
        require(m.refuse(lambda:m.inventory(samples)),"unexpected empty directory accepted")
        require(m.refuse(lambda:m.bounded_file(samples,"good.gd","1"*64)),"untrusted stock digest accepted")
        require(m.refuse(lambda:m.output_root(samples,a)),"arbitrary output namespace accepted")
        results.update(hardlinks_symlinks_and_path_alias_refused=True,modal_extras_and_digest_refused=True,
                       arbitrary_output_namespace_refused=True)
    require(m.inventory(a.parent/"project")==parent,"parent changed while dry controls ran")
    report={"scope":"source-only in-memory and disposable exact-context proofs; never starts a game or reads user storage",
            "core_sha256":COMPOSE,"composition_receipt_sha256":m.digest(m.jsonbytes(receipt)),
            "combined_overlay_sha256":m.digest(combined),"project_manifest_sha256":receipt["dry_source_manifest_sha256"],
            "original_parent_tree_still":receipt["stage3_parent_source_tree"],"result_tree":receipt["dry_tree"],
            "physical_repeat_create_refused_without_mutation":True,"native_metadata_names_deliberately_absent":True,
            "source_plan_control_count":len(receipt["controls"]),"second_implementation_controls":results,
            "no_engine_ci_apk_or_release":True}
    sys.stdout.buffer.write(m.jsonbytes(report))

if __name__=="__main__":
    main()
