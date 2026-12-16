#!/usr/bin/env python3
"""Measure actual Blender desktop operator on memory-only anonymous exact artifacts."""
import fcntl
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import math
import os
import platform
import statistics
import subprocess
import sys

HERE=Path(__file__).resolve().parent
BLENDER=Path("/usr/bin/blender")
BLENDER_SHA="0dfe9af0f3e67643ecf15327fa5e14e7315f61d1a81afdcafe76a71b1918e2b4"
ROUNDS=6
NAMES=("source","candidate")
METRICS={"operator_ns","process_rss_before_bytes","process_rss_after_bytes","process_rss_delta_bytes"}
PREFIX="LR130_FLEET_IMPORT "

def check(v,k):
    if not v:raise RuntimeError(k)
def sha(b):return sha256(b).hexdigest()
def out(o):print(json.dumps(o,sort_keys=True,indent=2,allow_nan=False))
def m():
    spec=importlib.util.spec_from_file_location("scan_fleet_glb",HERE/"scan_fleet_glb.py")
    mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod);return mod
def seal_bytes(data,key):
    fd=os.memfd_create("lr130_"+key,os.MFD_ALLOW_SEALING)
    n=os.write(fd,data)
    check(n==len(data),"short memory input")
    # Linux fcntl.h: 1024+9/10, flags 0x1/2/4/8. Explicit verified kernel seals.
    fcntl.fcntl(fd,1033,15)
    check(fcntl.fcntl(fd,1034)==15,"descriptor immutability not observed")
    os.lseek(fd,0,0)
    return fd
def invoke(kind,fd,role):
    cmd=[str(BLENDER),"-b","--factory-startup","--disable-autoexec","-t","1","--python-exit-code","17",
         "--python",str(HERE/"blender_fleet_witness.py"),"--",kind,str(fd),role]
    proc=subprocess.run(cmd,cwd=HERE,pass_fds=(fd,),timeout=40,capture_output=True,text=True)
    lines=[l.removeprefix(PREFIX) for l in proc.stdout.splitlines() if l.startswith(PREFIX)]
    check(proc.returncode==0 and len(lines)==1,"actual Blender data not observed: "+proc.stderr[-1500:])
    return json.loads(lines[0])
def inputs():
    check(platform.system()=="Linux" and BLENDER.is_file() and sha(BLENDER.read_bytes())==BLENDER_SHA,
          "only exact observed Linux Blender tooling")
    mod=m()
    info,a,b=mod.original_audit()
    return mod,info,a,b
def summary(samples):
    def stat(r):
        q=sorted(r)
        return {"median":statistics.median(q),"min":q[0],"max":q[-1],"p95_nearest_rank":q[math.ceil(.95*len(q))-1]}
    return {k:{f:stat([row[f] for row in samples[k]]) for f in sorted(METRICS)} for k in NAMES}
def audit_record(s,info):
    check(s["source_glb_sha256"]==info["source_glb_sha256"] and
          s["candidate_glb_sha256"]==info["in_memory_candidate"]["unpublished_sha256"] and
          s["blender_exact_binary_sha256"]==BLENDER_SHA and s["desktop_only_unpublished"] is True,
          "measured rows not bound to exact fixture")
    r=s["samples"]
    check(set(r)==set(NAMES) and all(len(rows)==ROUNDS for rows in r.values()),"unbalanced measurements")
    for rows in r.values():
        for x in rows:
            check(set(x)==METRICS and all(type(v) is int for v in x.values()) and x["operator_ns"]>0 and
                  x["process_rss_before_bytes"]>0 and x["process_rss_after_bytes"]>0 and
                  x["process_rss_delta_bytes"]==x["process_rss_after_bytes"]-x["process_rss_before_bytes"],"implausible local rate or RSS difference")
    check(s["desktop_summary"]==summary(r),"frozen summary differs from raw paired measurements")
def main():
    check(sys.flags.isolated and sys.dont_write_bytecode,"isolated no-bytecode execution")
    mod,info,a,b=inputs()
    if sys.argv[1:]==["--audit-frozen"]:
        audit_record(json.loads((HERE/"desktop-measurement.json").read_bytes()),info)
        print("Desktop observation raw rows, exact input hashes, deltas, ranges, and medians agree.")
        return
    fds={}
    try:
        for k,v in zip(NAMES,(a,b)):fds[k]=seal_bytes(v,k)
        exact={"blender_exact_binary_sha256":BLENDER_SHA,
               "source_glb_sha256":sha(a),"candidate_glb_sha256":sha(b),"desktop_only_unpublished":True,
               "transport":"sealed Linux anonymous memfd pair, no candidate GLB materialized on disk"}
        if sys.argv[1:]==["--witness"]:
            r={k:invoke(k,fds[k],"witness") for k in NAMES}
            j={k:r[k]["actual_blender_import_shape"] for k in NAMES}
            check(j["source"]==j["candidate"],"actual Blender imported skin or visual data changed")
            out(exact|{"schema":"orom.lr130.fleet-v1.1-packing-desktop-witness/1","blender_version":"4.3.2",
                 "exact_imported_neutral_and_manual_pose_data_equal":True,"witness":j["source"]})
        elif sys.argv[1:]==["--measure"]:
            rows={k:[] for k in NAMES}
            for i in range(ROUNDS):
                for k in NAMES if i%2==0 else NAMES[::-1]:
                    x=invoke(k,fds[k],"measure")
                    check(x.pop("blender_version")=="4.3.2","actual Blender tool mismatch")
                    rows[k].append(x)
            record=exact|{"schema":"orom.lr130.fleet-v1.1-packing-observations/1","blender_version":"4.3.2",
                 "host":platform.platform(),"desktop_summary":summary(rows),"samples":rows,
                 "cold_disk_read_or_gpu_or_device_or_game_load_claim":False}
            audit_record(record,info)
            out(record)
        else:raise RuntimeError("choose --witness, --measure or --audit-frozen")
        check(mod.read(mod.AUTHOR/"asset/original_adult_neutral_a.glb",mod.GLB)==a,"author bytes changed")
    finally:
        for f in fds.values():os.close(f)
if __name__=="__main__":main()

