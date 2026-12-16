#!/usr/bin/env python3
"""Independent LR-092 historical cut review; consumes but never copies witness inputs."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

PIN = "66254af2ff18edba3b141b2e550b456fe7c66871"
BLOB = "a5eb0ef99104c9fa0db35baa938bef3a1cdc4c5f"
AUTHOR_FILES = {
    "README.md":"00216f45727cf4e8a7cc90ecb0a69ea57d58404ce98bf95e593a167ff12b7186",
    "check_trace.py":"15a2dd4b34788c5c1bb25a4f5e046e1923517a4d1a8d2df6a94158122ac837dd",
    "receipt.json":"46957170296c0753a32480a3dfb98b4ae893601e03f5f7f3dc0798e1f03e1f2a",
    "reconciliation.json":"1ce602bf3a0800ba7a163b1135ec2521a6f866edd72c6aa4ed0b769ea6ac1bd7",
    "test_trace.py":"459de4f4f2753cf7f4d8d21252666c1a28cd53cc7a44972cca17a5c7000d1e15",
}


def need(condition, message):
    if not condition:
        raise ValueError(message)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def git_id(b):
    return hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()


def assess(package, ledger, witness):
    for f, h in AUTHOR_FILES.items():
        need(sha((package / f).read_bytes()) == h, "non-reviewed asset: "+f)
    body = ledger.read_bytes()
    lines = body.decode().splitlines()
    m = json.loads((package/"reconciliation.json").read_bytes())
    need(m["ledger"]["commit"] == PIN and m["ledger"]["blob"] == git_id(body) == BLOB
         and m["ledger"]["sha256"] == sha(body), "cut")
    a, b = lines.index("## Requests"), lines.index("## New request format")
    matches = [(i+1,re.fullmatch(r"### LR-(\d{3}) — (.+)",l)) for i,l in enumerate(lines) if a<i<b]
    heads = [(i,int(c[1]),c[2]) for i,c in matches if c]
    need([number for _,number,_ in heads] == list(range(1,93)), "missing owner declarations")
    rows = m["rows"]
    need(len(rows) == 92, "matrix rows")
    def keys(row):
        return row["classification"], row["level"]
    for j, (start, num, title) in enumerate(heads):
        row = rows[j]
        end = (heads[j+1][0] if j+1<len(heads) else b+1)-2
        need((row["id"],row["title"],row["range"]) == (f"LR-{num:03}",title,[start,end])
             and lines[start] == "- Status: " + row["declared"], f"declaration trace {num}")
    for nums, typ in (
        ((3,4,6),("unverified","native")), ((22,),("partial","device_report")),
        ((70,),("partial","native")), ((80,87),("partial","asset")), ((92,),("partial","source")),
    ):
        need(all(keys(rows[i-1])==typ for i in nums), f"promoted evidence {nums}")
    for i in (3,4,6):
        need(rows[i-1]["declared"] == "COMPLETED", "historical baseline lost")
    complete = [r for r in rows if r["classification"]=="complete"]
    need(Counter(r["level"] for r in complete)=={"asset":10,"record":17}, "completed gameplay overclaim")
    w = json.loads(witness.read_bytes())
    idx = m["witnesses"]
    need(set(w)==set(idx) and len(w)==26, "witness coverage")
    nbytes = 0
    for k,v in idx.items():
        raw = w[k].encode("utf-8")
        nbytes += len(raw)
        need((len(raw),sha(raw),git_id(raw)) == (v["size"],v["sha256"],v["blob"])
             and v["commit"] in lines[v["line"]-1], "bad independent digest "+k)

    args = [sys.executable,"-I","-B",str(package/"check_trace.py"),"--ledger",str(ledger)]
    inputs = ["--witness-json",str(witness)]
    result = {}
    def call(name, rc, suffix):
        p = subprocess.run(args+suffix,capture_output=True,check=False)
        need(p.returncode==rc, f"{name}: {p.returncode} != {rc}")
        result[name] = p.returncode
        if rc==1:
            need(not p.stdout and p.stderr.startswith(b"INVALID:"), "failed open")
            return None
        d = json.loads(p.stdout)
        need(not any(d[k] for k in ("consolidated_test_ready","apk_authorized","release_authorized"))
             and d["combined_native_candidate"]==d["physical_A35"]=="not_verified", "promoted state")
        return d
    complete_replay = call("exact_complete",0,inputs)
    need(complete_replay == json.loads((package/"receipt.json").read_bytes()), "receipt mismatch")
    need(call("ledger_only",0,[])["observed_source_witnesses"]["verified"]==0, "ledger-only overclaim")
    call("require_ready_complete",2,inputs+["--require-ready"])
    call("exact_current",0,inputs+["--current-ledger",str(ledger)])
    with tempfile.TemporaryDirectory(prefix="orom-lr092-peer-") as tmp:
        root=Path(tmp)
        current=root/"simulated-later-valid-ledger.md"
        current.write_bytes(body+b"\n- Offline review synthetic append-only marker.\n")
        out = call("stale_with_all_witnesses_and_ready_guard",3,inputs+["--require-ready","--current-ledger",str(current)])
        need(out["current_ledger"].startswith("changed;"), "silent staleness")
        wfile=root/"simulated-witnesses.json"
        wfile.write_text('{"duplicate":0,"duplicate":1}',encoding="utf-8")
        call("duplicate_keys",1,["--witness-json",str(wfile)])
        for k in tuple(w):
            original = w[k]
            w[k] += "\n"
            wfile.write_text(json.dumps(w,ensure_ascii=False),encoding="utf-8")
            call("corrupted_"+k,1,["--witness-json",str(wfile)])
            w[k] = original
        link=root/"linked-witness"
        link.symlink_to(witness.resolve(strict=True))
        call("symlink_input",1,["--witness-json",str(link)])
    t = subprocess.run([sys.executable,"-I","-B",str(package/"test_trace.py"),"--ledger",
                        str(ledger),*inputs],capture_output=True,check=False)
    suite=json.loads(t.stdout)
    need(t.returncode==0 and suite["expected_refusals"]==48, "author negative replay")
    return {"scope":"Historical source-only peer acceptance; no native/device/approval/production result",
            "cut_commit":PIN,"ledger_blob":BLOB,"rows_exact":len(rows),"witness_count":len(w),
            "witness_bytes":nbytes,"author_negative_controls":suite["expected_refusals"],
            "additional_cli_cases":dict(sorted(result.items())),
            "accepted_classes":dict(Counter(r["classification"] for r in rows)),
            "combined_native_verified":False,"current_A35_verified":False,"specific_apk_approval":False}


if __name__ == "__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("package",type=Path)
    ap.add_argument("ledger",type=Path)
    ap.add_argument("witness_json",type=Path)
    x=ap.parse_args()
    print(json.dumps(assess(x.package.resolve(),x.ledger.resolve(),x.witness_json.resolve()),indent=2,sort_keys=True))
