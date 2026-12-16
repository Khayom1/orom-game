#!/usr/bin/env python3
"""Independent LR-094 static/delivery proof. Python stdlib, no file writes.

Usage: verify_peer.py OVERLAY BASELINE CUT_LEDGER WITNESS_JSON
Witness JSON is caller-supplied raw immutable Git input, never part of the pack.
No engine, checkout, network, CI, APK or user secrets.
"""
from collections import Counter
from hashlib import sha1, sha256
import json
from pathlib import Path
import re
import subprocess
import sys

CUT="eb37c47bfd4ec608883bfa64c764aaedb0c827f0"
PARENT="dca4d46fd1d3e062e49e8cf9e71d21d0d14037eb"
TREE_REMOTE_READBACK={
  "eb37c47bfd4ec608883bfa64c764aaedb0c827f0": {
    "tree": "823a99017ed5b293eebccd6229ec699846bd10b0",
    "parents": [
      "6d032c0c38476f7f0b0107d5f8c2d694e9ec7615"
    ],
    "committed_at": "2026-12-16T08:10:19Z"
  },
  "dca4d46fd1d3e062e49e8cf9e71d21d0d14037eb": {
    "tree": "288d2ebafacd4f2dfa9a52dbc3bce40bb86896e7",
    "parents": [
      "284c82db8791059681ddfcd6a5e246d19b034108"
    ],
    "committed_at": "2026-12-16T08:11:57Z"
  },
  "24e799e0db5f48d85f5643f64b08d820c703c877": {
    "tree": "c8f46f87b664d9694c1a713b407dbcf5cf66f341",
    "parents": [
      "07db3e8c5272b1feb162329e205b2e067bca3229"
    ],
    "committed_at": "2026-12-16T08:06:00Z"
  },
  "5b8f991c062288da0917fdb9a78f365e66966cd9": {
    "tree": "0e9477f7c5f09aeff1a5282d6a377a955c2fe813",
    "parents": [
      "e3b7b885ddbdb1603c175a266ac24a28aa8ca9dc"
    ],
    "committed_at": "2026-12-16T08:07:16Z"
  },
  "f21a40f2d8a8445ab4b461e7dab7401870dd663a": {
    "tree": "4598b20d606afe88241e82d855e11c92f81c6d15",
    "parents": [
      "284c82db8791059681ddfcd6a5e246d19b034108"
    ],
    "committed_at": "2026-12-16T08:05:48Z"
  },
  "c0a2f7cdf5b6a4c32f77b7037d0700b348e315a7": {
    "tree": "752f5a2da3289b069ce98eaa9e4472cdf2ecfd78",
    "parents": [
      "b60e3b5684d0e5f6a49a6f97c79c8670a1d67f4c"
    ],
    "committed_at": "2026-12-16T08:06:24Z"
  },
  "6795574d086892e801b4d0bfdc3fd733708ef99a": {
    "tree": "6f69e05f0d9da227d5bfd9a876edda5fec210bfb",
    "parents": [
      "2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b"
    ],
    "committed_at": "2026-12-16T08:08:33Z"
  },
  "393eb88c3b331f4ab58d6d3ed0d6518a7d6dd584": {
    "tree": "4a9f4d39dc30a1be870585daae03dea300bbdd6b",
    "parents": [
      "f21a40f2d8a8445ab4b461e7dab7401870dd663a"
    ],
    "committed_at": "2026-12-16T08:09:52Z"
  }
}
VETTED_DELTA="4c6a26c56fdab66c6af220e1d1b613a06332d710b43643f526d06eb8bf1e1339"
VETTED_RECEIPT="4bdef5fa2cb565c94ab417a7522acb63c955afedbde092e14816cb501d369fe9"


def need(x,why):
    if not x:raise ValueError(why)


def hash256(b):return sha256(b).hexdigest()
def gblob(b):return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def load(p):return json.loads(p.read_bytes())


def main(over,base,ledger,witness):
    over,base,ledger,witness=map(Path,(over,base,ledger,witness))
    d=load(over/"delta.json"); m=load(base/"reconciliation.json"); prior=load(base/"receipt.json")
    proof=load(over/"receipt.json"); cut=ledger.read_bytes()
    need(hash256((over/"delta.json").read_bytes())==VETTED_DELTA,"delta changed")
    need(hash256((over/"receipt.json").read_bytes())==VETTED_RECEIPT,"receipt changed")
    need(d["parent"]["commit"]==PARENT and
         gblob((base/"reconciliation.json").read_bytes())=="f352547026601b9d44db57b8a20e5b649dcf6cf6",
         "wrong matrix commit")
    need(gblob((base/"receipt.json").read_bytes())=="5ecb6bfc9afa0098600ae26d8988d1ca6ae434d0","wrong parent receipt blob")
    need(d["ledger"]["commit"]==CUT and gblob(cut)=="f5a88ee9a2fae3f1c71aa1d9114b64cfe59ef35a","wrong snapshot")
    lines=cut.decode().splitlines()
    a=lines.index("## Requests")+1
    z=lines.index("## New request format")
    pattern=r"### (LR-\d{3}) — (.+)"
    ids=[re.fullmatch(pattern,x).group(1) for x in lines[a:z] if re.fullmatch(pattern,x)]
    need(ids==[f"LR-{i:03d}" for i in range(1,95)],"not exactly 94 declarations")
    raw=load(witness); entries=d["witnesses"]
    need(set(raw)==set(entries) and len(raw)==12,"not the exact 12 witnesses")
    for k,v in raw.items():
        b=v.encode();p=entries[k]
        need((gblob(b),hash256(b),len(b))==(p["blob"],p["sha256"],p["size"]),"wrong witness "+k)
        if "parent" in p:
            q=TREE_REMOTE_READBACK[p["commit"]]
            need(q["parents"]==[p["parent"]] and q["tree"]==p["tree"] and q["committed_at"]==p["date"],
                 "wrong exact commit lineage "+k)
    # Historical matrix labels are independently read, not calculated from receipt.
    labels={r["id"]:r["classification"] for r in m["rows"]}
    need(len(labels)==92 and labels["LR-091"]=="standing","bad parent labels")
    labels["LR-091"]="superseded"
    labels.update({"LR-093":"partial","LR-094":"partial"})
    counts=Counter(labels.values())
    need(counts=={"complete":27,"partial":24,"standing":25,"superseded":12,"blocked":2,"unverified":4},
         "independent classification counts disagree")
    need(proof["classification"]==counts and proof["requirements"]==len(ids),"classification receipt mismatch")
    need(all(labels[k]=="partial" for k in ("LR-087","LR-092","LR-093","LR-094")) and
         labels["LR-085"]=="standing", "policy or asset promoted")
    need((prior["historical_records_complete"],prior["offline_asset_packages_complete"])==(17,10)
         and proof["historical_records_complete"]==17 and proof["offline_asset_packages_complete"]==10,
         "scope inflation")
    removed={c["replaces_hold"] for c in d["source_changes"] if c["replaces_hold"]}
    need(removed=={"visitor","general_canopy","grocery"},"source closure overreach")
    stage=lambda items:{g["id"]:g["stage"] for g in items}
    e=stage([g for g in m["holds"] if g["id"] not in removed]+d["extra_holds"])
    r={k:stage for stage,keys in proof["open_gates"].items() for k in keys}
    need(e==r and len(r)==15 and r["specific_approval"]=="permission" and
         r["a35_retest"]=="device_after_approval" and r["motion_rebase"]=="native","gate lost or moved")
    bad=("apk_authorized","ci_authorized","protected_merge_authorized","release_authorized","spend_authorized",
         "consolidated_test_ready","can_combine_motion_proofs")
    need(all(proof[k] is False for k in bad) and proof["source_only"] is True and
         proof["physical_A35"]==proof["combined_native_candidate"]=="not_verified" and proof["runtime_owner"]=="J1",
         "readiness inflation")
    v=raw["visitor_player"];c=raw["canopy_player"]
    classic=["const GRAVITY := 18.0","const JUMP_SPEED := 5.7","var _standing_height := 1.74","capsule.radius = 0.29"]
    guards=("if collision_shape.transform!=capsule_pose:",
            "if collision_shape.transform!=post_animation_capsule:")
    need(all(x in v and x in c for x in classic) and all(x in v and x not in c for x in guards)
         and (gblob(v.encode()),gblob(c.encode()))==("2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
                                                    "d8b9732c6b012af0120ff8aba281c6d8dac9e9fb"),
         "motion evidence mixed")
    # Exercise the package as a black box in addition to this independent walk.
    common=["--base",str(base),"--witness-json",str(witness)]
    def cli(file,args,cut=ledger):
        r=subprocess.run([sys.executable,"-I","-B",str(over/file),"--ledger",str(cut),*common,*args],
                         capture_output=True,check=False,text=True)
        return r.returncode,r.stdout,r.stderr
    code,out,err=cli("check_delta.py",[])
    need(code==0 and not err and out.encode()==(over/"receipt.json").read_bytes(),"exact black-box replay")
    code,out,err=cli("check_delta.py",["--require-ready"])
    need(code==2 and all(json.loads(out)[k] is False for k in bad),"readiness switch did not fail closed")
    code,out,err=cli("check_delta.py",["--require-ready","--current-ledger",str(base/"receipt.json")])
    need(code==3 and json.loads(out)["stale"] is True and not json.loads(out)["consolidated_test_ready"],"stale status")
    code,out,err=cli("check_delta.py",[],base/"receipt.json")
    need(code==1 and not out and "byte mismatch" in err,"wrong ledger accepted")
    code,out,err=cli("check_delta.py",["--show-rows"])
    need(code==0 and json.loads(out)["effective_classification"]==labels,"show-rows divergence")
    code,out,err=cli("test_delta.py",[])
    need(code==0 and "84 expected refusals" in out and not err,"author controls did not replay")
    print(json.dumps({"status":"PASS","cut":CUT,"immutable_baseline":PARENT,"retained_classifications":dict(counts),
         "ids":len(ids),"raw_witnesses":len(raw),"new_source_acceptances_only":list(proof["source_acceptances"]),
         "open_gates":len(r),"motion_witnesses_split":True,"guarded_transform_sites_independently_observed":len(guards),
         "combined_native_candidate":"not_verified","physical_A35":"not_verified","apk_authorized":False,
         "release_authorized":False,"specific_approval_required":True,
         "replayed_package_controls":84,"black_box_exit_codes":[0,1,2,3],"scope":"dated static traceability only"},
         indent=2,sort_keys=True))


if __name__=="__main__":
    main(*sys.argv[1:])
