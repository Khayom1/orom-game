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
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import zipfile
import subprocess
import time

SOURCE16 = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
CAPSULE = "b351629552a24459efcce7f8f8c5fee30aa2dad7"
OBSERVER = "6fa9d81104d49b51a40d0ff0fb73b8f3399a9980"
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


CACHE_EVIDENCE_SHA256 = "67b8ff32f7850ab5df381cc5dd39598c5dd35bd4b71b8ca7fba950540087fe2e"
CACHE_LIMIT_BYTES = 128 * 1024 * 1024
CACHE_LIMIT_FILE_BYTES = 32 * 1024 * 1024
CACHE_LIMIT_FILES = 2048
CACHE_PREFIXES = ("cache/mesa_shader_cache_db", "user-data/godot/app_userdata/ОРОМ/shader_cache")


def cache_relative(name):
    """Only native shader-cache payloads, never settings, saves or arbitrary files."""
    require(isinstance(name, str) and name and "\\" not in name and "\0" not in name,
            "Invalid shader-cache path")
    p = PurePosixPath(name)
    require(not p.is_absolute() and ".." not in p.parts and p.as_posix() == name,
            "Noncanonical shader-cache path")
    mesa = re.fullmatch(r"cache/mesa_shader_cache_db/(?:index|marker|part(?:0|[1-9][0-9]{0,2})/mesa_cache\.(?:db|idx))", name)
    godot = re.fullmatch(r"user-data/godot/app_userdata/ОРОМ/shader_cache/[A-Za-z][A-Za-z0-9_]{0,99}/[0-9a-f]{64}/[0-9a-f]{40}\.vulkan\.cache", name)
    require(mesa is not None or godot is not None, "Unapproved cache path: " + name)
    return p


def real_directory(path):
    path = Path(path).absolute()
    require(path.exists() and path.is_dir() and not path.is_symlink() and path.resolve() == path,
            "Cache root must be an existing real directory without symlink ancestors")
    return path


def cache_inventory(root, strict_consumer=False):
    root = real_directory(root)
    rows = {}
    total = 0
    starts = [root / p for p in ("cache", "user-data")] if strict_consumer else [root / p for p in CACHE_PREFIXES]
    for start in starts:
        require(start.is_dir() and not start.is_symlink() and start.resolve() == start, "Required real cache directory missing")
        for directory, dirs, files in os.walk(start, followlinks=False):
            for name in dirs + files:
                p = Path(directory) / name
                require(not p.is_symlink() and p.resolve() == p, "Cache symlinks are not allowed")
            for name in files:
                p = Path(directory) / name
                require(stat.S_ISREG(p.stat().st_mode), "Only regular cache files are allowed")
                relative = p.relative_to(root).as_posix();cache_relative(relative)
                size = p.stat().st_size
                total += size
                require(size <= CACHE_LIMIT_FILE_BYTES and total <= CACHE_LIMIT_BYTES and len(rows) < CACHE_LIMIT_FILES,
                        "Shader-cache seed exceeds explicit file/byte bounds")
                rows[relative] = {"bytes": size, "sha256": sha(p)}
    require(rows and all(any(name.startswith(prefix + "/") for name in rows) for prefix in CACHE_PREFIXES),
            "Both Mesa and Godot cache families are required")
    return dict(sorted(rows.items()))


def cache_origin(seed_root, evidence_zip):
    """Verify the exact preserved origin; native completion is not technical acceptance."""
    seed_root = real_directory(seed_root)
    evidence_zip = Path(evidence_zip)
    require(evidence_zip.is_file() and not evidence_zip.is_symlink() and 0 < evidence_zip.stat().st_size <= 16 * 1024 * 1024, "Bounded original cache evidence ZIP required")
    require(sha(evidence_zip) == CACHE_EVIDENCE_SHA256, "Wrong preserved cache-origin archive")
    with zipfile.ZipFile(evidence_zip) as archive:
        require(archive.testzip() is None, "Cache-origin archive CRC failed")
        manifest = json.loads(archive.read("shader-cache-inventory.json"))
        origin_bytes = archive.read("capsule-standalone/observation/proof.json")
        raw_bytes = archive.read("capsule-standalone/observation/raw.json")
        log_bytes = archive.read("capsule-standalone/observation/engine.log")
    for name, data in (("proof.json", origin_bytes), ("raw.json", raw_bytes), ("engine.log", log_bytes)):
        path = seed_root / name
        require(path.is_file() and not path.is_symlink() and path.read_bytes() == data,
                "Cache origin does not match preserved native receipt: " + name)
    origin = json.loads(origin_bytes);raw = json.loads(raw_bytes);log = log_bytes.decode("utf-8", errors="replace")
    require(origin.get("source_commit") == CAPSULE and origin.get("exit_code") == 0 and origin.get("source_unchanged") is True,
            "Native cache source is not the exact completed capsule observation")
    require(origin.get("engine_sha256_before") == origin.get("engine_sha256_after") == ENGINE and
            origin.get("backend_before") == origin.get("backend_after"), "Cache engine/backend origin changed")
    require(raw.get("engine", {}).get("hash") == ENGINE_BUILD and raw.get("renderer") == "mobile" and
            raw.get("driver") == "vulkan" and raw.get("complete") is True and raw.get("passed") is True,
            "Cache did not originate from completed native Mobile rendering")
    require("OROM_MOBILE_QUALITY_OK" in log and not any(x in log for x in
            ("ERROR:", "SCRIPT ERROR:", "Parse Error:", "ObjectDB instances leaked", "resources still in use")),
            "Native cache-origin error or lifetime failure")
    require(origin.get("outputs", {}).get("raw.json", {}).get("sha256") == hashlib.sha256(raw_bytes).hexdigest() and
            origin.get("outputs", {}).get("engine.log", {}).get("sha256") == hashlib.sha256(log_bytes).hexdigest(),
            "Origin receipt does not bind its raw observation/log")
    expected = {}
    for row in manifest["capsule"]["files"]:
        name = row["path"];cache_relative(name)
        require(name not in expected and type(row["bytes"]) is int and row["bytes"] >= 0 and
                re.fullmatch(r"[0-9a-f]{64}", row["sha256"]) is not None, "Invalid or duplicate original cache record")
        expected[name] = {"bytes": row["bytes"], "sha256": row["sha256"]}
    actual = cache_inventory(seed_root)
    require(actual == dict(sorted(expected.items())), "Actual seed differs from the preserved post-run inventory")
    return {"schema": "orom-lr022-observed-warm-seed-v1", "evidence_archive_sha256": CACHE_EVIDENCE_SHA256,
            "source_commit": CAPSULE, "origin_receipt_sha256": hashlib.sha256(origin_bytes).hexdigest(),
            "origin_native_exit_code": 0, "origin_technical_passed": origin.get("passed"),
            "origin_technical_failure": origin.get("failure"), "engine_sha256": ENGINE,
            "backend": origin["backend_before"], "files": actual,
            "scope": "Only the original native-generated shader cache. Origin's technical refusal remains unchanged; this is not FPS acceptance."}


def load_cache_seed(seed_root, manifest_path, evidence_zip, backend):
    seed_root = real_directory(seed_root)
    path = Path(manifest_path)
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= 2 * 1024 * 1024,
            "Bounded explicit cache-seed manifest required")
    expected = json.loads(path.read_text())
    actual = cache_origin(seed_root, evidence_zip)
    require(expected == actual, "Declared seed manifest does not match exact preserved origin/cache")
    require(actual["backend"] == backend, "Warm cache uses a different actual Vulkan ICD/library")
    return {"root": seed_root, "manifest_path": path, "evidence_zip": Path(evidence_zip),
            "manifest_sha256": sha(path), "receipt": actual}


def check_seed_unchanged(seed):
    require(sha(seed["manifest_path"]) == seed["manifest_sha256"], "Seed manifest changed")
    require(cache_inventory(seed["root"]) == seed["receipt"]["files"], "Original shader-cache seed changed")
    require(sha(seed["evidence_zip"]) == CACHE_EVIDENCE_SHA256, "Original evidence ZIP changed")
    proof_path = seed["root"] / "proof.json"
    require(sha(proof_path) == seed["receipt"]["origin_receipt_sha256"], "Original seed receipt changed")
    origin = json.loads(proof_path.read_text())
    for name in ("raw.json", "engine.log"):
        require(sha(seed["root"] / name) == origin["outputs"][name]["sha256"], "Original seed observation changed: " + name)


def copy_cache_file(source, target, expected):
    require(not source.is_symlink() and source.resolve() == source, "Cache source link/race detected")
    # A bounded read prevents a changed/oversized source from becoming an unbounded copy.
    with source.open("rb") as handle:
        data = handle.read(expected["bytes"] + 1)
    require(len(data) == expected["bytes"] and hashlib.sha256(data).hexdigest() == expected["sha256"],
            "Cache source changed during copy")
    target.parent.mkdir(parents=True, exist_ok=True)
    require(target.parent.resolve() == target.parent and not target.exists(), "Cache target must be new and local")
    with target.open("xb") as handle:
        handle.write(data)
    require(not os.path.samefile(source, target) and sha(target) == expected["sha256"],
            "Consumer must be an independent exact copy")


def prepare_cache_pair(seed, directories):
    """Copy/verify both independent consumers before the first engine launch."""
    require(len(directories) == 2, "Exactly two warm-cache consumers required")
    directories = [Path(p).absolute() for p in directories]
    require(directories[0] != directories[1] and not directories[0].is_relative_to(directories[1]) and
            not directories[1].is_relative_to(directories[0]), "Consumers must be independent siblings")
    for directory in directories:
        require(not directory.exists() and directory.parent.resolve() == directory.parent and
                not directory.is_relative_to(seed["root"]) and not seed["root"].is_relative_to(directory),
                "Fresh consumer outside the original seed is required")
    check_seed_unchanged(seed)
    prepared = {}
    try:
        for directory in directories:
            directory.mkdir()
            row = {"mode": "observed-warm", "ready": False, "engine_launched": False, "seed_manifest_sha256": seed["manifest_sha256"],
                   "seed_receipt": seed["receipt"], "copied_files": 0, "copied_bytes": 0}
            prepared[str(directory)] = row
            for name, expected in seed["receipt"]["files"].items():
                copy_cache_file(seed["root"] / name, directory / name, expected)
                row["copied_files"] += 1;row["copied_bytes"] += expected["bytes"]
            inputs = cache_inventory(directory, strict_consumer=True)
            require(inputs == seed["receipt"]["files"], "Consumer cache is incomplete or differs from seed")
            require(all(not os.path.samefile(seed["root"] / name, directory / name) for name in inputs),
                    "Warm consumer must not hardlink the immutable seed")
            row["inputs_before"] = inputs;row["ready"] = True
        require(prepared[str(directories[0])]["inputs_before"] == prepared[str(directories[1])]["inputs_before"],
                "Warm consumers must begin with exactly equal file/byte hashes")
        require(all(not os.path.samefile(directories[0] / name, directories[1] / name) for name in seed["receipt"]["files"]),
                "Warm consumers must not share writable file inodes")
        check_seed_unchanged(seed)
    except (OSError, Refusal) as error:
        for row in prepared.values():
            row["ready"] = False;row["failure"] = type(error).__name__ + ": " + str(error)
        raise
    finally:
        for path, row in prepared.items():
            json_write(Path(path) / "cache-inputs.json", row)
    return prepared


def cache_manifest_main(argv):
    p = argparse.ArgumentParser(description="Preserve an explicit verified warm shader-cache seed; no engine", allow_abbrev=False)
    p.add_argument("--source-case", type=Path, required=True)
    p.add_argument("--evidence-zip", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--controller-project", type=Path, required=True)
    p.add_argument("--controller-commit", required=True)
    a = p.parse_args(argv)
    verify_controller(a.controller_project, a.controller_commit)
    a.output = a.output.absolute()
    require(not a.output.exists() and not a.output.is_symlink() and a.output.parent.resolve() == a.output.parent,
            "New real manifest path without symlink ancestors required")
    root = real_directory(a.source_case)
    require(not a.output.absolute().is_relative_to(root), "Do not write inside the preserved seed evidence")
    receipt = cache_origin(root, a.evidence_zip)
    a.output.parent.mkdir(parents=True, exist_ok=True);json_write(a.output, receipt)
    print("OROM_LR022_CACHE_SEED " + json.dumps({"manifest": str(a.output.absolute()), "sha256": sha(a.output),
          "files": len(receipt["files"]), "bytes": sum(r["bytes"] for r in receipt["files"].values()),
          "origin_technical_passed": receipt["origin_technical_passed"], "engine_launched": False}))
    return 0


def record_cache_final(receipt, directory, seed):
    # A changed/malformed consumer must still leave a failure receipt. Do not
    # conflate its output failure with mutation of the preserved original seed.
    try:
        receipt["cache_files_after"] = cache_inventory(directory)
    except (OSError, Refusal) as error:
        receipt["passed"] = False
        receipt["cache_output_failure"] = type(error).__name__ + ": " + str(error)
    try:
        check_seed_unchanged(seed)
        receipt["original_seed_unchanged"] = True
    except (OSError, Refusal) as error:
        receipt["original_seed_unchanged"] = False
        receipt["passed"] = False
        receipt["cache_failure"] = type(error).__name__ + ": " + str(error)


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


def run_case(project, source, args, case, directory, deadline, prepared_cache=None):
    identity = verify_project(project, source)
    helper = load_observer(project)
    if prepared_cache is None:
        directory.mkdir()
        cache_inputs = {"mode": "fresh", "ready": True, "inputs_before": {}}
        require(not (directory / "cache").exists() and not (directory / "user-data").exists(), "Fresh case must not inherit cache/userdata")
    else:
        require(directory.is_dir() and prepared_cache.get("ready") is True and not (directory / "engine.log").exists(),
                "Warm case was not freshly prepared")
        require(cache_inventory(directory, strict_consumer=True) == prepared_cache["inputs_before"],
                "Consumer changed before native launch")
        cache_inputs = prepared_cache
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
                          "cache_policy": ("Fresh consumer shader cache and userdata; imported input cache shared read-only and hashed before/after." if prepared_cache is None else
                                           "Explicit observed-warm shader caches copied identically to independent consumers; save/settings userdata starts empty. Original refused cold evidence remains unchanged."),
                          "cache_inputs": cache_inputs,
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
        if prepared_cache is not None:
            record_cache_final(receipt, directory, args.cache_seed)
        receipt["passed"] = receipt["passed"] and before == after and receipt["engine_sha256_after"] == ENGINE and receipt["backend_before"] == receipt["backend_after"]
        receipt["outputs"] = {p.name: {"sha256": sha(p), "bytes": p.stat().st_size} for p in directory.iterdir() if p.is_file() and p.name != "proof.json"}
        json_write(directory / "proof.json", receipt)
    print("OROM_LR022_CASE " + json.dumps({"source": source, "case": case, "passed": receipt["passed"], "wall_seconds": receipt["wall_seconds"], "directory": str(directory)}), flush=True)
    return receipt


def main(argv=None):
    if argv is None: argv = sys.argv[1:]
    if argv and argv[0] == "prepare-cache": return cache_manifest_main(argv[1:])
    p = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    p.add_argument("--baseline", type=Path, required=True);p.add_argument("--candidate", type=Path, required=True)
    p.add_argument("--godot", type=Path, required=True);p.add_argument("--output", type=Path, required=True)
    p.add_argument("--controller-commit", required=True, help="Published Git commit containing these exact controller bytes")
    p.add_argument("--cases", nargs="+", choices=("static-open", "static-village", "walk-village", "drive-stream"), default=["static-village", "walk-village", "drive-stream"])
    p.add_argument("--weather", choices=("fog", "clear"), default="fog")
    p.add_argument("--width", type=int, default=1280);p.add_argument("--height", type=int, default=720)
    p.add_argument("--wall-budget", type=float, default=600)
    p.add_argument("--cache-policy", choices=("fresh", "observed-warm"), default="fresh")
    p.add_argument("--cache-seed-root", type=Path)
    p.add_argument("--cache-seed-manifest", type=Path)
    p.add_argument("--cache-evidence-zip", type=Path)
    a = p.parse_args(argv)
    a.baseline=a.baseline.resolve();a.candidate=a.candidate.resolve();a.godot=a.godot.resolve();a.output=a.output.resolve()
    require(a.baseline != a.candidate and not a.output.exists(), "Independent source views and fresh output required")
    require((a.width,a.height) in ((1280,720),(2340,1080)) and 60 <= a.wall_budget <= 600, "Unapproved resolution/budget")
    require(len(set(a.cases)) == len(a.cases), "Duplicate scenario")
    verify_project(a.baseline,SOURCE16);verify_project(a.candidate,CAPSULE)
    controller=verify_controller(a.baseline,a.controller_commit)
    supplied = (a.cache_seed_root, a.cache_seed_manifest, a.cache_evidence_zip)
    a.cache_seed = None
    if a.cache_policy == "fresh":
        require(not any(supplied), "Fresh policy cannot silently accept cache seed arguments")
    else:
        require(all(supplied), "Observed-warm requires explicit seed root, manifest and origin ZIP")
        a.cache_seed = load_cache_seed(a.cache_seed_root, a.cache_seed_manifest, a.cache_evidence_zip, backend_proof())
        require(not a.output.is_relative_to(a.cache_seed["root"]) and not a.cache_seed["root"].is_relative_to(a.output),
                "Output must be independent of immutable cache seed")
    a.output.mkdir(parents=True)
    proof={"schema":"orom-mobile-quality-pair-v1","source16":SOURCE16,"capsule":CAPSULE,"observer":OBSERVER,
           "local_invocation":True,"workflow_run_id":None,"passed":False,"cases":[],"wall_budget_seconds":a.wall_budget,
           "cache_policy":a.cache_policy,"cache_seed_manifest_sha256":a.cache_seed["manifest_sha256"] if a.cache_seed else None}
    proof.update(controller)
    deadline=time.monotonic()+a.wall_budget
    try:
        for index,case in enumerate(a.cases):
            case_rows=[]
            first_receipt=None
            first_inputs=None
            warm = {}
            if a.cache_seed is not None:
                paths = [a.output/(f"{index:02d}-"+case+"-"+label) for label in ("source16", "capsule")]
                proof.setdefault("cache_preparations", []).append({"case": case, "directories": [x.name for x in paths]})
                warm = prepare_cache_pair(a.cache_seed, paths)
            for label,project,source in (("source16",a.baseline,SOURCE16),("capsule",a.candidate,CAPSULE)):
                directory=a.output/(f"{index:02d}-"+case+"-"+label)
                receipt=run_case(project,source,a,case,directory,deadline,warm.get(str(directory)));case_rows.append({"label":label,"directory":directory.name,"proof_sha256":sha(directory/"proof.json"),"passed":receipt["passed"]})
                proof["cases"].append(case_rows[-1]);json_write(a.output/"proof.json",proof)
                require(receipt["passed"],"Preserved failed case; stop before misleading comparison")
                inputs=json.loads((directory/"source-before.json").read_text())
                if first_receipt is None:
                    first_receipt=receipt;first_inputs=inputs
                else:
                    require(first_receipt["backend_before"]==receipt["backend_before"],"Backend changed between paired processes")
                    require(first_receipt["cache_inputs"]["inputs_before"]==receipt["cache_inputs"]["inputs_before"],
                            "Paired shader cache before-inputs differ")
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
        if a.cache_seed is not None:
            try:
                check_seed_unchanged(a.cache_seed);proof["original_seed_unchanged"] = True
            except (OSError, Refusal) as error:
                proof["original_seed_unchanged"] = False;proof["passed"] = False
                proof["cache_final_failure"] = type(error).__name__ + ": " + str(error)
        outputs = list(a.output.glob("*.json")) + list(a.output.glob("*/cache-inputs.json"))
        proof["outputs"]={str(x.relative_to(a.output)):{"sha256":sha(x),"bytes":x.stat().st_size} for x in outputs if x != a.output/"proof.json"}
        json_write(a.output/"proof.json",proof)
    print("OROM_LR022_PAIR_"+("OK" if proof["passed"] else "REFUSED")+" "+str(a.output))
    return 0 if proof["passed"] else 1


if __name__=="__main__":
    raise SystemExit(main())
