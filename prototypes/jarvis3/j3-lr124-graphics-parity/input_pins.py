"""Read selected exact published evidence files with no checkout, fetch or code edits."""
from __future__ import annotations

from hashlib import sha1,sha256
import json
import os
from pathlib import Path
import re
import subprocess

HERE=Path(__file__).resolve().parent
A35="docs/evidence/lr053-rural-assets/asset-pack/lr103/a35-readiness-v1.2/"
PHYS="docs/evidence/lr113-d-physical-queue-source-review/"
RIPPLE="docs/evidence/lr113-d-stream-ripple-source-review/"
CUSTODY="docs/evidence/lr113-d-cost-custody-v11-review/"
WIND="tests/jarvis3/j3-122-vegetation-wind-preview/"
OFFER="docs/evidence/lr124-detached-handoff-allowlist/handoff-allowlist.json"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"


def check(ok,reason):
    if not ok:
        raise ValueError(reason)


def strict(raw):
    def pairs(rows):
        out={}
        for key,v in rows:
            check(key not in out,"duplicate JSON field")
            out[key]=v
        return out
    def reject(_):raise ValueError("nonfinite JSON")
    return json.loads(raw,object_pairs_hook=pairs,parse_constant=reject)


def shell(repo,*args):
    env={k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
    env|={"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
          "GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    return subprocess.run(["git","--no-replace-objects","-c","protocol.allow=never","--git-dir",str(repo),
        *args],check=True,capture_output=True,env=env,timeout=25).stdout


def obj(repo,kind,digest):
    check(re.fullmatch(r"[a-f0-9]{40}",digest),"exact Git object required")
    raw=shell(repo,"cat-file",kind,digest)
    check(sha1(kind.encode()+b" "+str(len(raw)).encode()+b"\0"+raw).hexdigest()==digest,"Git object drift")
    return raw


def source_set(repo):
    pins=strict((HERE/"pins.json").read_bytes())
    check(set(pins)=={"base","ripple","physical","a35","custody","wind","offer"},"incomplete packet inventory")
    out={}
    for group,row in pins.items():
        commit,tree=row["commit"],row["tree"]
        check(obj(repo,"commit",commit).splitlines()[0]==b"tree "+tree.encode(),"not pinned commit tree")
        obj(repo,"tree",tree)
        paths=sorted(row["files"])
        for path in paths:
            check(all(re.fullmatch("[A-Za-z0-9_][A-Za-z0-9_.-]*",x) for x in path.split("/")),
                  "nonliteral path rejected")
        listing={}
        for line in shell(repo,"--literal-pathspecs","ls-tree","-r","-z",commit,"--",*paths).split(b"\0")[:-1]:
            meta,name=line.decode().split("\t",1)
            mode,kind,oid=meta.split()
            check(name in row["files"] and mode=="100644" and kind=="blob" and name not in listing,
                  "not canonical regular exact Git paths")
            listing[name]=oid
        check(listing=={k:v["blob"] for k,v in row["files"].items()},"path-to-blob mismatch")
        payload={}
        for name,info in row["files"].items():
            raw=obj(repo,"blob",info["blob"])
            check(sha256(raw).hexdigest()==info["sha256"] and len(raw)==info["bytes"],"source payload mismatch")
            payload[name]=raw
        out[group]=payload
    return out,pins


def custody(payload,pins):
    base=payload["base"]
    check(pins["base"]["commit"]==STOCK and base["game/rural_world.gd"].find(
        b'"bed_albedo",preload("res://assets/surfaces/coast_sand_02.jpg")')>=0,
        "stock bed tie changed")
    offered=strict(payload["offer"][OFFER])
    offers=offered["offers"]
    candidate=[x for x in offers if "j3-lr124-graphics-parity" in json.dumps(x)] if isinstance(offers,list) else [
               x for x in offers.values() if "j3-lr124-graphics-parity" in json.dumps(x)]
    check(offered["source_transfer_only"] is True and len(candidate)==1,"exact source-only graphics offer absent")
    before=strict(payload["physical"][PHYS+"author/handoff.NON_RUNNABLE.json"])
    check(before["physical_draft_only"] is True and before["candidate_activation"] is False and
          before["actual_loader_or_epoch_authority"] is False and before["stock"]==STOCK,
          "physical custody changed")
    witness=strict(payload["a35"][A35+"fixtures/synthetic-aba.json"])
    review=strict(payload["a35"][A35+"peer/independent-a35-v1.2.json"])
    computed=sum(max(len(win["frames_us"])-1,0) for trace in witness["traces"] for win in trace["windows"])
    check(witness["actual_device"] is None and witness["baseline"]==STOCK and
          witness["timing_source"]=="synthetic_monotonic_post_draw_intervals_not_presentation" and
          review["portable_comparisons"]["intervals"]==computed==10521 and review["real_A35_metrics"] is False,
          "synthetic witness identity or scope mismatch")
    v11=strict(payload["custody"][CUSTODY+"peer/independent-result.json"])
    check(v11["physical_case_count"]==24 and v11["real_witness_allowed"]==0 and
          v11["real_device_cpu_gpu_frames_or_capture_acquired"]==0,"custody evidence became inadmissible")
    r=strict(payload["ripple"][RIPPLE+"author/handoff.NON_RUNNABLE.json"])
    p=strict(payload["ripple"][RIPPLE+"peer/independent-mobile-render.json"])
    check(r["mounted"] is False and r["physical_game_or_device_frames"]==0 and
          p["portable_model_projection"]["total_independent_rows"]==44928,"source-only ripple reference drift")
    weather=p["independent_fog_rain_lighting_and_pinned_quality_probe"]
    return {"exact_readonly_commits":{key:{"commit":p["commit"],"tree":p["tree"],"files":len(p["files"])}
                for key,p in sorted(pins.items())},
            "independent_ripple_source_rows":44928,"physical_source_candidate_activated":False,
            "synthetic_reported_frame_intervals":computed,"physical_device_frames":0,
            "v11_frozen_24_physical_cases_with_zero_real_witnesses":True,
            "synthetic_timing_source":witness["timing_source"],
            "historical_wet_climate_reference_only":weather["village_14_65_at_minus250_760"]["wet"],
            "historical_camera_fog_reference_only":weather["village_14_65_at_minus250_760"]["fog_density"],
            "v11_used_as_read_only_admission_evidence_no_retest_or_correction":True}
