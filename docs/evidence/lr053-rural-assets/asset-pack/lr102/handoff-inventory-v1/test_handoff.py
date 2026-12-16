#!/usr/bin/env python3
"""Fail-closed LR-102 receipt tests. No Git or runtime mutations."""
import argparse
from copy import deepcopy
import json
from pathlib import Path
import runpy
import subprocess
import sys
from types import SimpleNamespace

HERE=Path(__file__).resolve().parent
v=SimpleNamespace(**runpy.run_path(str(HERE/"check_handoff.py")))
refusals=[]


def demand(ok,note):
    if not ok:
        raise ValueError(note)


def refusal(name,f,*args):
    try:
        f(*args)
    except ValueError:
        refusals.append(name)
        return
    raise ValueError("false completion accepted: "+name)


def mutate(data,path,value):
    result=deepcopy(data)
    item=result
    for k in path[:-1]:
        item=item[k]
    item[path[-1]]=value
    return result


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--ledger",type=Path,required=True)
    a=ap.parse_args()
    d,raw,by=v.from_files(a.ledger)
    expected=(json.dumps(v.assessment(d,by),sort_keys=True,indent=2)+"\n").encode()
    demand(expected==(HERE/"receipt.json").read_bytes(),"default receipt drift")
    refusal("edited inventory",v.locked,(HERE/"handoff.json").read_bytes()+b" ",v.DATA_SHA)
    for name,b in (
        ("new append",raw+b"\n"),("prior cut",raw[:350_000-10_000]),
        ("forged approval",raw.replace(b"prior writers are confirmed quiescent",b"prior writers are assumed quiescent",1)),
        ("untrusted actor repaste",raw.replace(b"JARVIS 2",b"OUTSIDE AUTHORITY",1)),
        ("newline normalization",raw.replace(b"\n",b"\r\n"))
    ):
        demand(b!=raw,"mutation was inert")
        refusal(name,v.ledger_matches,d,b)
    refusal("duplicate lease key",v.json_object,b'{"lease":"released","lease":"unknown"}')
    refusal("nonfinite FPS",v.json_object,b'{"A35":NaN}')
    for key,new in (
        ("can_claim_exclusive",True),("native_lease_authorized",True),("apk_authorized",1),
        ("ci_authorized",True),("protected_merge_authorized",True),("current_writers","off")
    ):
        refusal("authority "+key,v.ledger_matches,mutate(d,["ownership",key],new),raw)
    refusal("invented quiescence by stale lease",v.ledger_matches,
            mutate(d,["ownership","lease","current"],"free"),raw)
    refusal("relabel working launch as release",v.ledger_matches,mutate(d,["readiness"],"READY"),raw)
    for i in range(len(d["requests"])):
        refusal("fake writer "+d["requests"][i]["id"],v.ledger_matches,
                mutate(d,["requests",i,"current_writer"],"retired"),raw)
    for path,value in [
        (["public","branch_count"],184),
        (["public","branches",by[90]["ref"]],by[38]["head"]),
        (["public","open_pr_index","90",2],False),
        (["cross_runtime_git_blobs","38","game/world_save.gd","blob"],d["cross_runtime_git_blobs"]["90"]["game/world_save.gd"]["blob"]),
        (["signed_context","historical_push","sha"],by[90]["head"]),
        (["signed_context","matching_pr_skip","conclusion"],"success"),
        (["signed_context","cattle_failed_existing","arm64_archive"],{"name":"unverified"}),
    ]:
        refusal("forged provenance "+"/".join(map(str,path)),v.shapes,mutate(d,path,value))
    current={k:d["public"][k] for k in ("branches","open_pr_index")}
    demand(v.ref_changes(d,current)==([],[]),"fresh refs falsely stale")
    ref=by[96]["ref"]
    stale=mutate(current,["branches",ref],by[97]["head"])
    demand(v.ref_changes(d,stale)==([ref],[]),"moved sheep head accepted")
    stale=mutate(current,["open_pr_index","90",1],by[2]["head"])
    demand(v.ref_changes(d,stale)==([],["90"]),"old PR head accepted")
    genuine_not_draft=mutate(current,["open_pr_index","90",2],False)
    demand(v.ref_changes(d,genuine_not_draft)==([],["90"]),"changed boolean flag should be stale")
    for flag in (1, 0, "true", None):
        refusal("malformed current draft flag "+repr(flag),v.ref_changes,d,
                mutate(current,["open_pr_index","90",2],flag))
    refusal("malformed branch SHA",v.ref_changes,d,mutate(current,["branches",ref],None))
    refusal("malformed PR array",v.ref_changes,d,mutate(current,["open_pr_index","90"],[ref]))
    draft={"request":"LR-098","kind":"inspect_read_only","base_pr":90,"head":by[90]["head"],
           "tree":by[90]["tree"],"paths":["game/main.gd"]}
    status,result=v.proposal(d,by,draft)
    demand(status==0 and result["can_claim_exclusive"] is False and
           {"LR-092","LR-094","LR-095","LR-098","LR-099"}<=result["overlaps_are_not_owned"].keys(),
           "known private Main overlap was erased")
    for kind in v.HOLD_KINDS:
        status,result=v.proposal(d,by,draft|{"kind":kind})
        demand(status==2 and result["current_godot_lease"]=="unknown" and not result["can_claim_exclusive"],
               "runtime/approval became active "+kind)
        refusals.append("held action "+kind)
    good=draft|{"kind":"prepare_isolated_evidence","paths":["docs/evidence/lr102-isolated/lr-098/receipt.json"]}
    demand(v.proposal(d,by,good)[0]==0,"legitimate isolated evidence denied")
    for field,bad in (
        ("request","LR-103"),("base_pr",2),("head",by[2]["head"]),("tree",by[2]["tree"]),
        ("paths",["/workspace/private.gd"]),("paths",["game/main.gd","game/main.gd"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/../../game/main.gd"]),("paths",["game/main.gd"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/.git/config"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/.GODOT/cache"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/preferences\t.json"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/preferences\u007f.json"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/fuzzy./a.txt"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/fuzzy /a.txt"]),
        ("paths",["docs/evidence/lr102-isolated/lr-098/PROJECT.GODOT"]),
    ):
        refusal("claim mutation "+field+" "+str(bad),v.proposal,d,by,good|{field:bad})
    refusal("claim foreign lease attestation field",v.proposal,d,by,good|{"lease":"free"})
    args=[sys.executable,"-IB",str(HERE/"check_handoff.py"),"--ledger",str(a.ledger)]
    for ext,code in (
        ([],0),(["--require-transfer"],2),
        (["--current-ledger",str(a.ledger)],0),
        (["--current-ledger",str(HERE/"receipt.json"),"--require-transfer"],3),
        (["--ledger",str(HERE/"receipt.json")],1),
    ):
        out=subprocess.run(args+ext,capture_output=True,timeout=10)
        demand(out.returncode==code,f"CLI {code} != {out.returncode}: {out.stderr!r}")
        if code==0:
            demand(out.stdout==expected,"command did not match default receipt")
        elif code in (2,3):
            vout=json.loads(out.stdout)
            demand(vout["can_claim_exclusive"] is vout["release_ready"] is False,"unsafe CLI refusal")
    print(f"PASS: 27 exact public heads/dependency seams, {len(refusals)} refusals, statuses 0/1/2/3; no writer or Godot lease claimed")


if __name__=="__main__":
    main()
