#!/usr/bin/env python3
"""LR-102 dated safe-handoff verification. Read-only: this cannot claim a writer or Godot lease."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys

HERE=Path(__file__).resolve().parent
DATA_SHA="51009885e9e618b7e23f48914f417008a2b51ecdcb6b7511cf0889de366e2986"
OWNER="d8eed3e95dd37abbb869b0a371568a380a96ec4b"
IDS={"LR-092","LR-094","LR-095","LR-098","LR-099"}
HOLD_KINDS={"claim_existing_scope","engine_runtime","run_native","integrate","start_apk","start_ci","open_pr","release"}


def need(ok,note):
    if not ok:
        raise ValueError(note)


def hash256(b):
    return hashlib.sha256(b).hexdigest()


def git_oid(kind,b):
    return hashlib.sha1(f"{kind} {len(b)}\0".encode()+b).hexdigest()


def unique(pairs):
    d={}
    for k,v in pairs:
        need(k not in d,"duplicate record: "+k)
        d[k]=v
    return d


def json_object(b):
    return json.loads(b.decode(),object_pairs_hook=unique,parse_constant=lambda x:need(False,"nonfinite "+x))


def locked(b,pin):
    need(hash256(b)==pin,"immutable receipt digest mismatch")
    return json_object(b)


def read(p):
    need(p.is_file() and not p.is_symlink() and p.stat().st_size<1_500_000,"not a regular evidence input")
    return p.read_bytes()


def oid(x):
    return isinstance(x,str) and re.fullmatch(r"[0-9a-f]{40}",x) is not None


def ledger_matches(data,raw):
    cut=data["cut"]
    need(len(raw)==cut["bytes"] and git_oid("blob",raw)==cut["git_blob"] and hash256(raw)==cut["sha256"],
         "wrong immutable owner ledger bytes")
    lines=raw.decode().splitlines()
    need(cut["commit"]==OWNER and cut["author_id"]==142344499
         and lines[cut["header_line"]-1].startswith("### LR-102 —")
         and lines[data["ownership"]["approval_line"]-1].startswith("### LR-085 —"),"owner declaration")
    section="\n".join(lines[cut["header_line"]-1:lines.index("## New request format")])
    for phrase in ("only after safe handoff","Do not assume J1 background workers stopped",
                   "prior writers are confirmed quiescent","LR-085 remains mandatory"):
        need(phrase in section,"scope not present in the owner cut")
    for r in data["requests"]:
        need(lines[r["owner_line"]-1].startswith("### "+r["id"]+" —") and "JARVIS 1" in lines[r["intake_line"]-1]
             and r["current_writer"]=="unknown","current writer not proven")
    own=data["ownership"]
    for name,word in (("snapshot","6 active"),("lease","Sole Godot lease remains #96"),("private_core","Private Git-equivalent tree")):
        need(word in lines[own[name]["line"]-1], "lost historical observation")
    need(own["snapshot"]["historical_active"]==6 and own["lease"]["current"]==own["current_writers"]=="unknown"
         and own["can_claim_exclusive"] is own["native_lease_authorized"] is own["apk_authorized"]
         is own["ci_authorized"] is own["protected_merge_authorized"] is False and data["readiness"]=="HOLD",
         "ownership, lease or permission inflation")


def shapes(d):
    public=d["public"]
    opens=public["open_pr_index"]
    branches=public["branches"]
    need(len(branches)==public["branch_count"]==185 and len(opens)==public["open_pr_count"]==97,"inexact observed inventory")
    need(all(oid(x) for x in branches.values()) and all(len(x)==3 and oid(x[1]) and x[2] is True for x in opens.values()),
         "unexpected observed ref or PR scope")
    audited=public["inspected"]
    by={p["number"]:p for p in audited}
    need(len(by)==len(audited)==27 and {r["id"] for r in d["requests"]}==IDS,"missing scope or exact public anchors")
    for n,r in by.items():
        ref,head,draft=opens[str(n)]
        need((ref,head,draft)==(r["ref"],r["head"],r["draft"]) and branches[ref]==head
             and r["state"]=="open" and all(oid(r[k]) for k in ("head","tree","first_parent")),
             "visible draft/head/branch mismatch")
        need(all(x["sha"]==head for x in r["actions"]["runs"]),"cross-head Actions proof")
    for item in d["requests"]:
        need(set(item["public_prs"])<=by.keys(),"unknown supporting PR")
    worlds=d["cross_runtime_git_blobs"]
    for file,base,left,right in d["conflicts"]:
        b,l,r=(worlds[str(p)][file]["blob"] for p in (base,left,right))
        need(all(map(oid,(b,l,r))) and len({b,l,r})==3,"collision claim without three exact distinct preimages")
    sc=d["signed_context"]
    need(sc["historical_push"]["sha"]==sc["matching_pr_skip"]["sha"]==by[2]["head"]
         and sc["historical_push"]["conclusion"]=="success" and sc["matching_pr_skip"]["conclusion"]=="skipped"
         and sc["historical_push"]["sha"]!=by[90]["head"] and sc["cattle_failed_existing"]["sha"]==by[83]["head"]
         and sc["cattle_failed_existing"]["arm64_archive"] is None,"old workflow promoted to candidate")
    return by


def from_files(ledger):
    data=locked(read(HERE/"handoff.json"),DATA_SHA)
    raw=read(ledger)
    ledger_matches(data,raw)
    by=shapes(data)
    return data,raw,by


def ref_changes(d,current):
    need(type(current) is dict and type(current.get("branches")) is dict
         and type(current.get("open_pr_index")) is dict,"malformed fresh public ref snapshot")
    for name,sha in current["branches"].items():
        need(type(name) is str and bool(name) and oid(sha),"malformed fresh branch")
    for number,item in current["open_pr_index"].items():
        need(type(number) is str and re.fullmatch(r"[1-9][0-9]*",number) is not None
             and type(item) is list and len(item)==3
             and type(item[0]) is str and bool(item[0]) and oid(item[1]) and type(item[2]) is bool,
             "malformed fresh PR ref or draft flag")
    old=d["public"]
    check={"main","live-requests"}|{p["ref"] for p in old["inspected"]}
    refs=[k for k in sorted(check) if current["branches"].get(k)!=old["branches"][k]]
    prs=[str(p["number"]) for p in old["inspected"] if current["open_pr_index"].get(str(p["number"]))
         !=old["open_pr_index"][str(p["number"])]]
    return refs,prs


def git_check(repo,d,by):
    # Optional readback, only already-available objects. Never lazy fetch, check out or launch Godot.
    env={"PATH":os.environ.get("PATH",""),"GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
         "GIT_NO_LAZY_FETCH":"1","GIT_ALLOW_PROTOCOL":"","GIT_TERMINAL_PROMPT":"0"}
    def read_git(expr):
        p=subprocess.run(["git","--no-replace-objects","-C",str(repo),"-c","protocol.allow=never","cat-file","-p",expr],
                         check=False,capture_output=True,env=env,timeout=8)
        need(p.returncode==0,"preloaded Git object unavailable: "+expr)
        return p.stdout
    for p in by.values():
        b=read_git(p["head"])
        l=b.split(b"\n")
        need(l[0]==b"tree "+p["tree"].encode() and git_oid("commit",b)==p["head"],"wrong public object from local Git")
    for n,files in d["cross_runtime_git_blobs"].items():
        for path,expected in files.items():
            b=read_git(by[int(n)]["head"]+":"+path)
            need(len(b)==expected["bytes"] and git_oid("blob",b)==expected["blob"],"exact cross-slice blob differs")
    cut=d["cut"]
    owner=read_git(cut["commit"])
    need(git_oid("commit",owner)==cut["commit"] and owner.startswith(b"tree "+cut["tree"].encode()+b"\n"),
         "local owner metadata differs")
    return {"preloaded_public_commits":len(by),"preloaded_runtime_path_witnesses":sum(map(len,d["cross_runtime_git_blobs"].values()))}


def pathsafe(s):
    p=PurePosixPath(s)
    reserved={".git",".github",".godot",".gitmodules",".gitignore"}
    need(p.parts and p.as_posix()==s and not p.is_absolute() and ".." not in p.parts
         and not any(ord(c)<32 or ord(c)==127 or c in ("\\",":") for c in s)
         and not any(part.casefold() in reserved or part.endswith((".", " ")) for part in p.parts),
         "unsafe requested path")
    return s


def proposal(d,by,p):
    need(set(p)=={"request","kind","base_pr","head","tree","paths"},"unexpected claim input fields")
    ids={r["id"]:r for r in d["requests"]}
    need(p["request"] in ids and type(p["base_pr"]) is int and p["base_pr"] in ids[p["request"]]["public_prs"]
         and type(p["paths"]) is list and len(p["paths"])<=100 and len(set(p["paths"]))==len(p["paths"]),"unrecorded request or base")
    base=by[p["base_pr"]]
    need((p["head"],p["tree"])==(base["head"],base["tree"]),"base exact head or tree mismatch")
    scope=[pathsafe(s) for s in p["paths"]]
    hit={r["id"]: sorted(s for s in scope if any(s==p or (p.endswith("/") and s.startswith(p)) for p in r["protected_paths"]))
         for r in ids.values()}
    overlap={key:v for key,v in hit.items() if v}
    action=p["kind"]
    if action=="inspect_read_only":
        return 0,dict(status="READ_ONLY_ON_EXACT_PUBLIC_ANCHOR",overlaps_are_not_owned=overlap,can_claim_exclusive=False)
    if action=="prepare_isolated_evidence":
        need(scope and all(s.startswith("docs/evidence/lr102-isolated/"+p["request"].lower()+"/") and
                           not any(c.casefold() in {"project.godot","export_presets.cfg"} for c in PurePosixPath(s).parts)
                           for s in scope),
             "isolated evidence must remain in its own proposed folder, not runtime")
        need(not overlap,"proposed evidence is not isolated")
        return 0,dict(status="ISOLATED_EVIDENCE_PROPOSAL_ONLY",overlaps_are_not_owned=overlap,can_claim_exclusive=False)
    need(action in HOLD_KINDS,"unsupported action")
    return 2,dict(status="NO_EXCLUSIVE_OR_RELEASE_HANDOFF",overlaps_are_not_owned=overlap,
                  current_prior_writers="unknown",current_godot_lease="unknown",can_claim_exclusive=False,
                  recovery=d["required_handoff"])


def assessment(d,by,local=None):
    return {
        "scope":"historical exact public source intake, not current worker or native acceptance",
        "cut":OWNER,"data_sha256":DATA_SHA,"visible_branches":d["public"]["branch_count"],
        "visible_open_prs":d["public"]["open_pr_count"],"labeled_exact_heads":len(by),
        "current_j1_writers":"unknown","current_godot_lease":"unknown",
        "last_recorded_godot_lane":d["ownership"]["lease"]["last_recorded"],
        "private_core_public_accessible":False,"can_claim_exclusive":False,
        "release_ready":False,"apk_authorized":False,
        "requests":[r["id"] for r in d["requests"]],
        "overlap_witnesses":d["conflicts"],"local_readback":local
    }


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--ledger",type=Path,required=True)
    p.add_argument("--current-ledger",type=Path,help="optional separate fresh bytes; changed bytes coerce HOLD/stale")
    p.add_argument("--current-refs",type=Path,help="fresh observed branch and PR-head mapping")
    p.add_argument("--local-git",type=Path,help="optional exact preloaded Git objects, no fetching")
    p.add_argument("--proposal",type=Path,help="evaluate one proposed exact narrow scope")
    p.add_argument("--require-transfer",action="store_true",help="refuse until current writer and lease evidence exists")
    a=p.parse_args()
    try:
        d,raw,by=from_files(a.ledger)
        local=git_check(a.local_git,d,by) if a.local_git is not None else None
        out=assessment(d,by,local)
        if a.current_ledger is not None and read(a.current_ledger)!=raw:
            print(json.dumps(out|{"stale":"latest owner ledger changed; intake again"},sort_keys=True,indent=2))
            return 3
        if a.current_refs is not None:
            refs,prs=ref_changes(d,json_object(read(a.current_refs)))
            if refs or prs:
                print(json.dumps(out|{"stale":"public pins changed or missing","branch_changes":refs,"pr_changes":prs},
                                 sort_keys=True,indent=2))
                return 3
        status=0
        if a.proposal is not None:
            status,result=proposal(d,by,json_object(read(a.proposal)))
            out["preflight"]=result
        if a.require_transfer:
            status=2
            out["handoff"]="HOLD: current prior writer and single Godot lease have not been verified"
        print(json.dumps(out,sort_keys=True,indent=2))
        return status
    except (OSError,ValueError,TypeError,IndexError,KeyError,RecursionError,subprocess.SubprocessError) as e:
        print("HANDOFF_REFUSED:",e,file=sys.stderr)
        return 1


if __name__=="__main__":
    raise SystemExit(main())
