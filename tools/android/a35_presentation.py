#!/usr/bin/env python3
"""Read-only, local Android present/thermal gate. Does not build, install, sign, launch or tap."""
from __future__ import annotations

import argparse
from bisect import bisect_left
import json
import math
from pathlib import Path
import re
import shlex
import subprocess
import time

PACKAGES = ("com.orom.stillwaters", "com.orom.stillwaters.internetpreview")
MAX_GAP_30_NS = 33_333_334  # ceil(1e9/30), not a percentage allowance
MAX_FENCE = (1 << 63) - 1

def actual_present_ns(text: str) -> list[int]:
    # AOSP FrameTracker::dumpStats: desiredPresentTime / actualPresentTime / frameReadyTime.
    # Do not count VSYNC requests, app draw callbacks, zero/unsignaled fences, or duplicate frames.
    lines = text.splitlines()
    if not lines or not re.fullmatch(r"\s*[1-9]\d*\s*", lines[0]):
        raise ValueError("Missing SurfaceFlinger refresh-period header")
    stamps = []
    for line in lines[1:]:
        if not line.strip():
            continue
        if not re.fullmatch(r"\s*-?\d+\s+-?\d+\s+-?\d+\s*", line):
            raise ValueError("Unsupported per-layer SurfaceFlinger fence data")
        actual = int(line.split()[1])
        if 0 < actual < MAX_FENCE:
            stamps.append(actual)
    # Ring is returned oldest→newest. Never sort a discontinuous/rewound device clock.
    if stamps != sorted(stamps):
        raise ValueError("Layer timestamps went backwards")
    return list(dict.fromkeys(stamps))

class Window:
    def __init__(self, initial: list[int]):
        if not initial:
            raise ValueError("Game surface did not produce any prior presentation fences")
        self.last = initial[-1]
        self.samples: list[int] = []  # Deliberately do not count history before the collection start.
    def append(self, ring: list[int]) -> None:
        if not ring or self.last not in ring:
            raise ValueError("Missing or non-overlapping ring: measurement coverage is incomplete")
        new = ring[bisect_left(ring, self.last) + 1:]
        self.samples.extend(new)
        if new:
            self.last = new[-1]

def summary(samples: list[int], measured_seconds: float) -> dict:
    if len(samples) < 2 or not math.isfinite(measured_seconds) or measured_seconds <= 0:
        raise ValueError("Insufficient present intervals")
    if any(type(v) is not int or not 0 < v < MAX_FENCE for v in samples):
        raise ValueError("Invalid actual present timestamp")
    gaps = [b-a for a,b in zip(samples,samples[1:])]
    if min(gaps) <= 0:
        raise ValueError("Duplicate or reversed timestamp")
    elapsed = (samples[-1]-samples[0])/1e9
    # Do not certify a frozen tail or a long start wait by timing only returned frames.
    # Edge events lack a frame-to-frame interval outside the observer. Keep
    # missing-edge windows as failed measurements rather than hiding them.
    contiguous = abs(elapsed-measured_seconds) <= .15
    ordered = sorted(gaps)
    def pct(q): return ordered[math.ceil(q*len(ordered))-1]/1e6
    return {"presented_frames":len(samples), "present_span_seconds":elapsed,
            "host_observation_seconds":measured_seconds, "continuous_span":contiguous,
            "mean_fps":len(gaps)/elapsed, "frame_ms":{"p50":pct(.5),"p95":pct(.95),"p99":pct(.99),"max":ordered[-1]/1e6},
            "intervals_slower_than_30fps":sum(g>MAX_GAP_30_NS for g in gaps),
            "frame_interval_gate_30":contiguous and ordered[-1]<=MAX_GAP_30_NS}

def thermal_level(raw: str) -> int:
    hit=re.search(r"(?im)^\s*(?:current\s+)?thermal status\s*:\s*(\d+)\s*$",raw)
    if not hit or int(hit[1]) not in range(7):
        raise ValueError("Cannot verify Android thermal-service status; don't infer heat from FPS")
    return int(hit[1])

def capture(a):
    package=a.package
    if a.warmup < 300 or a.seconds < 600:
        raise ValueError("At least 5 min warm-up and 10 min continuous collection are required per run")
    if not re.fullmatch(r"[0-9a-f]{64}",a.apk_sha256):
        raise ValueError("Use the published SHA256 of the exact local candidate")
    def shell(*args):
        r=subprocess.run([a.adb,"-s",a.serial,"shell",shlex.join(args)],capture_output=True,text=True,timeout=9)
        if r.returncode: raise ValueError("Device read failed: "+args[0])
        return r.stdout.strip()
    props={p:shell("getprop",k) for p,k in {"manufacturer":"ro.product.manufacturer","model":"ro.product.model","sdk":"ro.build.version.sdk","qemu":"ro.kernel.qemu","boot_qemu":"ro.boot.qemu"}.items()}
    if props["manufacturer"].lower()!="samsung" or not re.fullmatch(r"SM-A356[A-Z0-9/-]*",props["model"].upper()) or any(props[k]=="1" for k in ("qemu","boot_qemu")):
        raise ValueError("Not the expected physical Galaxy A35 5G family")
    size=shell("wm","size")
    if "Override" in size or not re.search(r"Physical size:\s*(1080x2340|2340x1080)\b",size):
        raise ValueError("Needs native A35 window manager size, no override")
    paths=[p.removeprefix("package:") for p in shell("pm","path",package).splitlines() if p.startswith("package:")]
    if len(paths)!=1 or not paths[0].endswith("/base.apk"):
        raise ValueError("Cannot match a single installed base APK to this candidate")
    if shell("sha256sum",paths[0]).split()[:1] != [a.apk_sha256]:
        raise ValueError("Installed APK digest unavailable or different")
    def getpid():
        s=shell("pidof",package)
        if not re.fullmatch(r"[1-9]\d*",s): raise ValueError("Game process absent/ambiguous")
        return s
    def fg():
        # Inspect only the current top entry; the receipt never records other apps.
        top=shell("dumpsys","activity","activities")
        return any(package+"/" in line for line in top.splitlines() if re.search(r"\b(mResumedActivity|topResumedActivity|mTopResumedActivity)\b",line))
    pid=getpid()
    def verify_live():
        if getpid()!=pid or not fg(): raise ValueError("Game crashed, restarted, or lost foreground")
    names=shell("dumpsys","SurfaceFlinger","--list").splitlines()
    names=[n for n in names if package+"/" in n and "SurfaceView" in n and "BLAST" in n]
    if a.layer is not None: names=[n for n in names if n==a.layer]
    if len(names)!=1: raise ValueError("Need one data-producing OROM SurfaceView BLAST layer; select an exact listed --layer if ambiguous")
    selected=names[0]
    def ring():return actual_present_ns(shell("dumpsys","SurfaceFlinger","--latency",selected))
    verify_live()
    peaks=[]; levels=[]
    printed=False
    for seconds,warm in [(a.warmup,True),(a.seconds,False)]:
        window=Window(ring())
        start=time.monotonic()
        check_at=start
        while True:
            now=time.monotonic()
            if now>=check_at:
                verify_live()
                level=thermal_level(shell("dumpsys","thermalservice"))
                levels.append(level)
                if level>=3: raise ValueError("Severe or worse thermal status; stop the run and allow the phone to cool")
                check_at=now+10
            before=time.monotonic()
            window.append(ring())
            after=time.monotonic()
            if after-start>=seconds: break
            time.sleep(max(0,min(.30-(after-before),start+seconds-after)))
        verify_live()
        if not warm:
            # Works without modifying thermal policy, display resolution, refresh rate, or game state.
            peaks=summary(window.samples,after-start)
        if warm and not printed:
            print("Warm-up complete. Continue same ordinary scene/route under load.",flush=True);printed=True
    return {"schema":"orom.android.present-observation.v1","package":package,"apk_sha256":a.apk_sha256,
            "physical_device_reported":props["model"],"native_wm_size":size,"android_sdk":props["sdk"],
            "workload":a.workload,"warmup_seconds":a.warmup,"thermal_peak_status":max(levels),
            "no_observed_restart_or_focus_loss":True,**peaks,
            "whole_game_acceptance":False,
            "limits":"Per selected surface and scenario only. Needs separately witnessed native Godot viewport and resident/service actors, warm three-route repeats and remote multiplayer. OS thermal status is not skin temperature."}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--adb",default="adb");p.add_argument("--serial",required=True,help="Authorized local USB target; never written to receipt")
    p.add_argument("--apk-sha256",required=True);p.add_argument("--package",choices=PACKAGES,default=PACKAGES[0])
    p.add_argument("--layer",help="Exact OROM BLAST SurfaceView layer from dumpsys SurfaceFlinger --list")
    p.add_argument("--workload",required=True,choices=["yozgand-street","panj-market-traffic","internet-guest"])
    p.add_argument("--warmup",type=int,default=300);p.add_argument("--seconds",type=int,default=600)
    p.add_argument("--out",type=Path,required=True);a=p.parse_args()
    if a.out.exists():p.error("Output exists; choose a new path.")
    try:r=capture(a);status=0 if r["frame_interval_gate_30"] else 1
    except (ValueError,FileNotFoundError,OSError,subprocess.SubprocessError) as e:
        r={"schema":"orom.android.present-observation.v1","frame_interval_gate_30":False,
           "whole_game_acceptance":False,"incomplete":str(e)};status=2
    a.out.write_text(json.dumps(r,indent=2,ensure_ascii=False)+"\n",encoding="utf8");print(json.dumps(r,ensure_ascii=False))
    return status
if __name__=="__main__":raise SystemExit(main())
