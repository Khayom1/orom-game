#!/usr/bin/env python3
"""Independently replay the exact public b6a0114 synthetic subtree only."""
from __future__ import annotations
import argparse
from hashlib import sha256
import io
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile

from compare_calibration import BASE,ENGINE,json_read,need,write_json

TREE="c725238d6b843ef827fd28d6849ab21c6ca5d121"
PUBLISHED_ROOT="prototypes/jarvis3/j3-lr127-rural-fleet"
MOUNT_SHA="239d16c2e1e03c890e0a5c39f6bcac40f32c679fe396004bdb7d1f1d021593c5"

def replay(a):
    with a.godot.open("rb") as f:
        need(__import__("hashlib").file_digest(f,"sha256").hexdigest()==ENGINE,"BASELINE_ENGINE","exact Godot binary required")
    need(a.git_dir.is_dir() and a.receipt_dir.is_dir(),"BASELINE_PATH","existing read-only Git and output directories required")
    git=["git","--no-replace-objects","--git-dir",str(a.git_dir)]
    env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
         "GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    source=BASE+":"+PUBLISHED_ROOT
    exact=subprocess.run(git+["rev-parse",source],capture_output=True,check=True,env=env,timeout=20)
    need(exact.stdout.decode().strip()==TREE,"BASELINE_PUBLIC_TREE","unexpected exact public subtree")
    archive=subprocess.run(git+["archive","--format=tar",source],capture_output=True,check=True,env=env,timeout=25).stdout
    need(0<len(archive)<8_000_000,"BASELINE_ARCHIVE_BOUND","archived subtree outside expected bound")
    with tempfile.TemporaryDirectory(prefix="lr129-public-sha-only-") as t:
        tmp=Path(t)
        checkout=tmp/"published"
        checkout.mkdir()
        with tarfile.open(fileobj=io.BytesIO(archive)) as tf:
            members=tf.getmembers()
            need(len(members)<300 and all(x.isfile() or x.isdir() for x in members),
                 "BASELINE_ARCHIVE_CONTENT","allow only plain released subtree files/directories")
            tf.extractall(checkout,members=members,filter="data")
        public=checkout/"integration_public"
        target=tmp/"runtime"
        subprocess.run([sys.executable,"-BO",str(public/"stage_public.py"),"--output",str(target)],
                       check=True,cwd=checkout,timeout=90)
        mount=target/"integration-manifest.json"
        need(sha256(mount.read_bytes()).hexdigest()==MOUNT_SHA,"BASELINE_MOUNT_SHA","published mount did not rebuild exactly")
        configured=[]
        for app,n in [("verify.py","baseline-native.json"),("keyboard_check.py","baseline-keyboard.json"),("asset_check.py","baseline-wheels.json")]:
            p=a.receipt_dir/n
            need(not p.exists(),"BASELINE_NO_OVERWRITE","fresh receipt name required "+n)
            subprocess.run([sys.executable,"-BO",str(public/"verification"/app),"--godot",str(a.godot),
                            "--manifest",str(mount),"--receipt",str(p)],check=True,cwd=checkout,timeout=260)
            configured.append(p)
    n,k,w=[json_read(p)[1] for p in configured]
    need(n["configuration"]["candidate_manifest_sha256"]==k["candidate_manifest_sha256"]==w["candidate_manifest_sha256"]==MOUNT_SHA and
         n["solo"]["individual_physical_cases"]==24 and k["staged_yard_actual_instances"]==24 and w["tested_wheel_poses"]==2880,
         "BASELINE_CARRYOVER","all exact native published-scope proof gates required")
    write_json(a.receipt_dir/"baseline-summary.json",{"schema":"orom.lr129.published-baseline-replay/1","commit":BASE,
       "public_subtree_tree":TREE,"verified_runtime_mount_sha256":MOUNT_SHA,"engine_sha256":ENGINE,
       "json_receipt_sha256":{p.name:sha256(p.read_bytes()).hexdigest() for p in configured},
       "stock_and_device_used":False,"cold_replay_from_exact_released_files":True})

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    p.add_argument("--godot",type=Path,required=True)
    p.add_argument("--receipt-dir",type=Path,required=True)
    a=p.parse_args()
    for key in ("git_dir","godot","receipt_dir"):
        setattr(a,key,getattr(a,key).resolve())
    try:
        replay(a)
    except (OSError,ValueError,KeyError,subprocess.SubprocessError,tarfile.TarError) as e:
        print("HOLD:",getattr(e,"code","BASELINE_REPLAY"),str(e),file=sys.stderr)
        raise SystemExit(2) from e
