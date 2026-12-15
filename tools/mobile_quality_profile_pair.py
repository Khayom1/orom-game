#!/usr/bin/env python3
"""Compare exact source16 and its narrow capsule candidate with the pinned LR022 observer.

This controller does not change either project's source, import cache, observer,
readiness predicates or sample limits. Each case retains its original raw files.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import time

SOURCE16 = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
CAPSULE = "b351629552a24459efcce7f8f8c5fee30aa2dad7"
OBSERVER = "54513b04ab2e93916d91df67e1c8e4b888dc5c68"
OBSERVER_FILES = (
    "qa/mobile_quality_profile.gd", "qa/mobile_quality_profile_turns.gd",
    "tools/mobile_quality_profile.py", "tools/mobile_quality_profile_turns.py",
    "tests/test_mobile_quality_profile.py", "docs/PERFORMANCE_LR022_16.md",
)
RUNTIME_DIFF = {"game/swim_motion.gd", "game/npc.gd", "game/player.gd"}
CAPSULE_DIFF = RUNTIME_DIFF | {"qa/mobile_quality_profile_capsule_test.gd", "docs/PERFORMANCE_LR022_CAPSULE.md"}
ENGINE = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ENGINE_BUILD = "7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3"


class Refusal(ValueError):
    pass


def require(ok, message):
    if not ok:
        raise Refusal(message)


def sha(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root)


def json_write(path, data):
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")


def verify_project(root, expected):
    require(expected in (SOURCE16, CAPSULE), "Unapproved gameplay source")
    require(git(root, "rev-parse", "HEAD").decode().strip() == expected, "Wrong exact checkout HEAD")
    require(subprocess.run(["git", "diff", "--quiet", expected, "--"], cwd=root).returncode == 0,
            "Tracked source differs from exact checkout")
    additions = set(git(root, "diff", "--name-only", SOURCE16, CAPSULE).decode().splitlines())
    require(additions == CAPSULE_DIFF, "Capsule source scope changed")
    observed = {}
    for name in OBSERVER_FILES:
        wanted = git(root, "show", OBSERVER + ":" + name)
        require((root / name).read_bytes() == wanted, "Observer differs from its published bytes: " + name)
        observed[name] = hashlib.sha256(wanted).hexdigest()
    return {"source_commit": expected, "source_tree": git(root, "rev-parse", expected + "^{tree}").decode().strip(),
            "observer_commit": OBSERVER, "observer_hashes": observed}


def load_observer(project):
    # Reuse its strict report validator and full inventories; do not change its
    # source16 constant or execute its baseline-only CLI entry point.
    path = project / "tools/mobile_quality_profile.py"
    spec = importlib.util.spec_from_file_location("orom_lr022_published_observer", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    require(module.SOURCE16 == SOURCE16 and module.ENGINE_SHA256 == ENGINE, "Unexpected observer contract")
    return module


def verify_controller(project, commit):
    require(len(commit) == 40 and all(x in "0123456789abcdef" for x in commit), "Exact controller commit required")
    actual = Path(__file__).read_bytes()
    require(git(project, "show", commit + ":tools/mobile_quality_profile_pair.py") == actual,
            "Running controller differs from its published Git blob")
    return {"controller_commit": commit, "controller_sha256": hashlib.sha256(actual).hexdigest(),
            "controller_git_blob_sha1": hashlib.sha1(b"blob " + str(len(actual)).encode() + b"\0" + actual).hexdigest()}


def backend_proof():
    require(os.environ.get("DISPLAY"), "Owned real display required")
    path = Path(os.environ.get("VK_ICD_FILENAMES", ""))
    require(path.is_file(), "Explicit Vulkan ICD required")
    library = Path(json.loads(path.read_text())["ICD"]["library_path"])
    require(library.is_file(), "Actual ICD library missing")
    return {"icd_path": str(path), "icd_sha256": sha(path), "library": str(library), "library_sha256": sha(library)}


def memory(pid):
    row = {"monotonic_seconds": time.monotonic(), "rss_kib": None, "hwm_kib": None}
    try:
        status = dict(line.split(":", 1) for line in Path(f"/proc/{pid}/status").read_text().splitlines() if ":" in line)
        for name, field in (("rss_kib", "VmRSS"), ("hwm_kib", "VmHWM")):
            if field in status:
                row[name] = int(status[field].split()[0])
    except (FileNotFoundError, ProcessLookupError):
        pass
    host = dict(line.split(":", 1) for line in Path("/proc/meminfo").read_text().splitlines())
    row["host_available_kib"] = int(host["MemAvailable"].split()[0])
    row["host_shmem_kib"] = int(host["Shmem"].split()[0])
    return row


def validate_pair(baseline, candidate):
    require(baseline["engine"]["hash"] == candidate["engine"]["hash"] == ENGINE_BUILD,
            "Different or unpinned actual engine build")
    for field in ("renderer", "driver", "adapter", "resolution", "window_size", "visible_rect",
                  "scaled_3d_size_estimate", "max_fps", "physics_ticks_per_second", "time_scale",
                  "vsync_mode", "audio_driver", "initial_weather"):
        require(baseline[field] == candidate[field], "Paired condition differs: " + field)
    for key in ("quality", "adaptive", "fps"):
        require(baseline["settings"][key] == candidate["settings"][key], "Paired settings differ: " + key)
    for field in ("mode", "place", "weather", "frames", "seconds", "width", "height"):
        require(baseline["case"][field] == candidate["case"][field], "Different scenario setting: " + field)
    require(len(baseline["blocks"]) == len(candidate["blocks"]), "Missing paired block")
    static = baseline["case"]["mode"] == "static"
    for a, b in zip(baseline["blocks"], candidate["blocks"]):
        require(a["label"] == b["label"] and a["fog_enabled"] == b["fog_enabled"], "Different fog/phase ordering")
        if static:
            for field in ("camera_position", "camera_basis", "camera_far", "fog_density", "sun_shadows", "shadow_distance"):
                require(a[field] == b[field], "Static paired geometry/lighting condition differs: " + field)
        # Active actors and real contacts need not match pixel-for-pixel. Keep
        # their original trajectories/time/stream snapshots for interpretation.
    return {"matched": True, "scope": "Same fixed source observer, input scenario, authored initial climate and viewport; static camera/light exact. Dynamic actor trajectories may diverge and are not presented as pixel equivalence."}


def run_case(project, source, args, case, directory, deadline):
    identity = verify_project(project, source)
    helper = load_observer(project)
    directory.mkdir()
    before = helper.inventory(project)
    json_write(directory / "source-before.json", before)
    backend = backend_proof()
    require(sha(args.godot) == ENGINE, "Official engine mismatch")
    mode, place = helper.CASES[case]
    report_path = directory / "raw.json"
    command = [str(args.godot), "--path", str(project), "--rendering-method", "mobile", "--rendering-driver", "vulkan",
               "--audio-driver", "Dummy", "--script", "res://qa/mobile_quality_profile.gd", "--", "--mq-mode=" + mode,
               "--mq-place=" + place, "--mq-weather=" + args.weather, "--mq-frames=60", "--mq-seconds=20",
               "--mq-width=" + str(args.width), "--mq-height=" + str(args.height), "--mq-output=" + str(report_path)]
    env = dict(os.environ, XDG_DATA_HOME=str(directory / "user-data"), XDG_CACHE_HOME=str(directory / "cache"))
    receipt = identity | {"passed": False, "command": command, "backend_before": backend, "engine_sha256_before": ENGINE,
                          "case": case, "weather": args.weather, "workflow_run_id": None, "local_invocation": True,
                          "cache_policy": "Fresh consumer shader cache and userdata; imported input cache shared read-only and hashed before/after.",
                          "scope": "24 real warm draws and60 actual measured intervals; dynamic minimum20 wall seconds. Published90s terrain readiness and120s sample limits unchanged. No fixed-fps, time-scale change or A35 claim. External workload isolation unconfirmed."}
    started = time.monotonic()
    try:
        remaining = min(360.0, deadline - started)
        require(remaining >= 60, "Reserved controller wall budget exhausted before next case")
        with (directory / "engine.log").open("wb") as log, (directory / "process-memory.jsonl").open("w") as memlog:
            child = subprocess.Popen(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT)
            while child.poll() is None and time.monotonic() - started < remaining:
                memlog.write(json.dumps(memory(child.pid)) + "\n");memlog.flush();time.sleep(.25)
            timed_out = child.poll() is None
            if timed_out:
                child.kill()
            receipt.update(exit_code=child.wait(), controller_timed_out=timed_out)
        text = (directory / "engine.log").read_text(errors="replace")
        require(receipt["exit_code"] == 0 and "OROM_MOBILE_QUALITY_OK" in text, "Actual observation failed or exceeded reserved budget")
        require(not any(x in text for x in ("ERROR:", "SCRIPT ERROR:", "Parse Error:", "ObjectDB instances leaked", "resources still in use")), "Native error or leaked-resource log")
        raw = json.loads(report_path.read_text())
        summaries = helper.validate_report(raw, case, 60, (args.width, args.height))
        images = []
        for block in raw["blocks"]:
            picture = Path(block["image"]["path"])
            require(picture.parent == directory and picture.is_file(), "Missing original screenshot")
            images.append(dict(block["image"], sha256=sha(picture), bytes=picture.stat().st_size))
        json_write(directory / "summary.json", {"source_commit": source, "case": case, "weather": args.weather,
                   "adapter": raw["adapter"], "resolution": raw["resolution"], "scaled_3d_size_estimate": raw["scaled_3d_size_estimate"],
                   "blocks": summaries, "images": images, "scope": raw["scope"]})
        receipt["passed"] = True
    except (Refusal, helper.Refusal, OSError, ValueError) as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
    finally:
        receipt["wall_seconds"] = time.monotonic() - started
        after = helper.inventory(project)
        json_write(directory / "source-after.json", after)
        receipt["source_unchanged"] = before == after
        receipt["engine_sha256_after"] = sha(args.godot)
        receipt["backend_after"] = backend_proof()
        receipt["passed"] = receipt["passed"] and before == after and receipt["engine_sha256_after"] == ENGINE and receipt["backend_before"] == receipt["backend_after"]
        receipt["outputs"] = {p.name: {"sha256": sha(p), "bytes": p.stat().st_size} for p in directory.iterdir() if p.is_file() and p.name != "proof.json"}
        json_write(directory / "proof.json", receipt)
    print("OROM_LR022_CASE " + json.dumps({"source": source, "case": case, "passed": receipt["passed"], "wall_seconds": receipt["wall_seconds"], "directory": str(directory)}), flush=True)
    return receipt


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    p.add_argument("--baseline", type=Path, required=True);p.add_argument("--candidate", type=Path, required=True)
    p.add_argument("--godot", type=Path, required=True);p.add_argument("--output", type=Path, required=True)
    p.add_argument("--controller-commit", required=True, help="Published Git commit containing these exact controller bytes")
    p.add_argument("--cases", nargs="+", choices=("static-open", "static-village", "walk-village", "drive-stream"), default=["static-village", "walk-village", "drive-stream"])
    p.add_argument("--weather", choices=("fog", "clear"), default="fog")
    p.add_argument("--width", type=int, default=1280);p.add_argument("--height", type=int, default=720)
    p.add_argument("--wall-budget", type=float, default=600)
    a = p.parse_args(argv)
    a.baseline=a.baseline.resolve();a.candidate=a.candidate.resolve();a.godot=a.godot.resolve();a.output=a.output.resolve()
    require(a.baseline != a.candidate and not a.output.exists(), "Independent source views and fresh output required")
    require((a.width,a.height) in ((1280,720),(2340,1080)) and 60 <= a.wall_budget <= 600, "Unapproved resolution/budget")
    require(len(set(a.cases)) == len(a.cases), "Duplicate scenario")
    verify_project(a.baseline,SOURCE16);verify_project(a.candidate,CAPSULE)
    controller=verify_controller(a.baseline,a.controller_commit)
    a.output.mkdir(parents=True)
    proof={"schema":"orom-mobile-quality-pair-v1","source16":SOURCE16,"capsule":CAPSULE,"observer":OBSERVER,
           "local_invocation":True,"workflow_run_id":None,"passed":False,"cases":[],"wall_budget_seconds":a.wall_budget}
    proof.update(controller)
    deadline=time.monotonic()+a.wall_budget
    try:
        for index,case in enumerate(a.cases):
            case_rows=[]
            first_receipt=None
            first_inputs=None
            for label,project,source in (("source16",a.baseline,SOURCE16),("capsule",a.candidate,CAPSULE)):
                directory=a.output/(f"{index:02d}-"+case+"-"+label)
                receipt=run_case(project,source,a,case,directory,deadline);case_rows.append({"label":label,"directory":directory.name,"proof_sha256":sha(directory/"proof.json"),"passed":receipt["passed"]})
                proof["cases"].append(case_rows[-1]);json_write(a.output/"proof.json",proof)
                require(receipt["passed"],"Preserved failed case; stop before misleading comparison")
                inputs=json.loads((directory/"source-before.json").read_text())
                if first_receipt is None:
                    first_receipt=receipt;first_inputs=inputs
                else:
                    require(first_receipt["backend_before"]==receipt["backend_before"],"Backend changed between paired processes")
                    for key in ("assets_and_import_sidecars","imported_cache","instrumentation"):
                        # Candidate has one additional declared capsule fixture/doc.
                        if key=="instrumentation":
                            required=first_receipt["observer_hashes"]
                            require(all(inputs[key].get(p)==h and first_inputs[key].get(p)==h for p,h in required.items()),"Published observer inventory changed between runs")
                        else:require(first_inputs[key]==inputs[key],"Prepared inputs differ between source variants: "+key)
            raw=[json.loads((a.output/r["directory"]/"raw.json").read_text()) for r in case_rows]
            matched=validate_pair(*raw);json_write(a.output/(f"{index:02d}-"+case+"-matched.json"),matched)
        proof["passed"]=True
    except (Refusal,OSError,ValueError) as error:
        proof["failure"]=type(error).__name__+": "+str(error)
    finally:
        proof["outputs"]={str(x.relative_to(a.output)):{"sha256":sha(x),"bytes":x.stat().st_size} for x in a.output.glob("*.json") if x.name!="proof.json"}
        json_write(a.output/"proof.json",proof)
    print("OROM_LR022_PAIR_"+("OK" if proof["passed"] else "REFUSED")+" "+str(a.output))
    return 0 if proof["passed"] else 1


if __name__=="__main__":
    raise SystemExit(main())
