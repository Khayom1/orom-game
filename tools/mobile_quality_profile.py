#!/usr/bin/env python3
"""Source-bound LR022 observer runner and raw-data validator; never estimates GPU time."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import time

ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
SOURCE16 = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
CASES = {"static-open": ("static", "open"), "static-village": ("static", "village"),
         "walk-village": ("walk", "village"), "drive-stream": ("drive", "road")}


class Refusal(ValueError):
    pass


def require(value, message):
    if not value:
        raise Refusal(message)


def digest(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def finite(value, label, positive=False):
    require(type(value) in (int, float) and math.isfinite(value), label + ": finite numeric value required")
    require(value > 0 if positive else value >= 0, label + ": invalid sign")
    return float(value)


def percentile(values, q):
    """Nearest-rank percentile; do not drop startup spikes or sort the saved raw rows."""
    require(values and 0 < q <= 1, "Empty sample or invalid percentile")
    ordered = sorted(finite(v, "interval", True) for v in values)
    return ordered[max(0, math.ceil(q * len(ordered)) - 1)]


def distribution(values):
    return {"n": len(values), "minimum": min(values), "mean": sum(values) / len(values),
            "p50": percentile(values, .50), "p95": percentile(values, .95),
            "p99": percentile(values, .99), "maximum": max(values)}


def optional_timing(row, name):
    raw = finite(row[name + "_raw_ms"], name + " raw")
    value = row[name + "_ms"]
    if not row["active"] or raw == 0:
        require(value is None, "Unavailable/inactive timing must remain null")
        return None
    require(value == raw and raw > 0, "Timing must equal its actual native positive observation")
    return float(raw)


def validate_system_snapshots(report):
    """Keep measured lifecycle state distinct from the deliberate final shutdown."""
    snapshots = report.get("system_snapshots", {})
    require(isinstance(snapshots, dict), "Missing ordinary-system snapshots")
    for phase in ("before_sample", "before_teardown", "after_teardown"):
        row = snapshots.get(phase, {})
        require(isinstance(row, dict) and row.get("inspection") is False and
                row.get("world_save_enabled") is True, "Ordinary main systems missing at " + phase)
        require(row.get("time_scale") == 1 and row.get("physics_ticks_per_second") == 60,
                "Simulation changed at " + phase)
        finite(row.get("at_usec"), "Snapshot timestamp " + phase, True)
        require(row.get("soundscape_enabled") is (phase != "after_teardown"),
                "Live soundscape and explicit shutdown are distinct at " + phase)
    before, final, after = (snapshots[p] for p in ("before_sample", "before_teardown", "after_teardown"))
    retirement = report.get("audio_retirement", {})
    require(isinstance(retirement, dict) and retirement.get("retired") is True,
            "Actual native audio retirement must complete")
    started = finite(retirement.get("started_usec"), "Retirement started", True)
    finished = finite(retirement.get("finished_usec"), "Retirement finished", True)
    count = finite(retirement.get("requested_native_playbacks"), "Requested native playbacks")
    require(count == int(count), "Native playback count must be integral")
    blocks = report.get("blocks", [])
    require(isinstance(blocks, list) and blocks and all(isinstance(b, dict) for b in blocks),
            "No sampled lifecycle interval")
    first_sample = finite(blocks[0].get("started_usec"), "First sample timestamp", True)
    last_sample = finite(blocks[-1].get("post_sampling_usec"), "Last sample timestamp", True)
    require(before["at_usec"] <= first_sample and
            final["at_usec"] >= last_sample and
            before["at_usec"] <= final["at_usec"] <= started <= finished <= after["at_usec"],
            "Lifecycle snapshots do not bracket the actual samples and shutdown")
    for field in ("inspection", "world_save_enabled", "soundscape_enabled"):
        require(report.get(field) is after[field], "Final live state differs from after-teardown snapshot: " + field)
    checks = report.get("checks", [])
    ordinary = [c for c in checks if c.get("test") == "ordinary source16 systems active"]
    retired = [c for c in checks if c.get("test") == "ambient native playback retirement"]
    require(len(ordinary) == 1 and ordinary[0].get("passed") is True and ordinary[0].get("detail") == before,
            "Original pre-sample ordinary-system assertion is missing or mismatched")
    require(len(retired) == 1 and retired[0].get("passed") is True and retired[0].get("detail") == count,
            "Original native retirement assertion is missing or mismatched")


def validate_pipeline_observations(report):
    rows = report.get("pipeline_compilation_observations", [])
    require(isinstance(rows, list), "Invalid native compilation observation list")
    previous_time = 0
    previous_counts = {name: 0 for name in ("canvas", "mesh", "surface", "draw", "specialization")}
    for row in rows:
        require(isinstance(row, dict), "Invalid native compilation row")
        started = finite(row.get("at_usec"), "Compilation observation start", True)
        ended = finite(row.get("finished_usec"), "Compilation observation end", True)
        cost = finite(row.get("query_cost_us"), "Compilation getter overhead")
        frame = finite(row.get("frame"), "Compilation observed frame")
        require(previous_time <= started <= ended and ended - started == cost and frame == int(frame),
                "Compilation observation timestamp/cost mismatch")
        require(ended <= report["system_snapshots"]["before_sample"]["at_usec"],
                "Preparation-only compilation counters entered measured samples")
        for name, prior in previous_counts.items():
            value = finite(row.get(name), "Native compilation count " + name)
            require(value == int(value) and value >= prior, "Native compilation counter decreased or is fractional")
            previous_counts[name] = value
        previous_time = ended


def validate_report(report, expected_case, expected_frames, resolution):
    require(report.get("schema") == "orom-mobile-quality-profile-v2", "Unexpected report schema")
    require(report.get("complete") is True and report.get("passed") is True, "Incomplete or failed actual observation")
    require(report.get("checks") and all(c.get("passed") is True for c in report["checks"]), "A gameplay/readiness assertion failed")
    require(report.get("renderer") == "mobile" and report.get("driver") == "vulkan", "Actual Mobile/Vulkan required")
    require(report.get("display") != "headless" and report.get("resolution") == list(resolution), "Actual requested window required")
    require(report.get("window_size") == list(resolution), "Display/window size mismatch")
    require(report.get("engine", {}).get("hash") == "7d41c59c4f2762e707da2cbd0c386c186294d15f1" or
            str(report.get("engine", {}).get("hash", "")).startswith("7d41c59c4"), "Unexpected engine build")
    validate_system_snapshots(report)
    validate_pipeline_observations(report)
    require(report.get("time_scale") == 1 and report.get("physics_ticks_per_second") == 60, "Simulation time changed")
    preparation = report.get("preparation", {})
    stream = preparation.get("stream", {})
    require(finite(preparation.get("wall_ms"), "Readiness wall time", True) < 90000,
            "Actual readiness exceeded the original90s wall-time limit")
    require(preparation.get("render_loop_disabled") is True and preparation.get("stable_turns", 0) >= 6, "Undisclosed or incomplete static preconditioning")
    require(stream.get("backdrop_ready") is True and stream.get("queued_cells") == 0 and stream.get("worker_active") is False and stream.get("finalizing") is False, "Steady-state sample includes unfinished terrain")
    require(preparation.get("world", {}).get("decor_pending") is False and preparation.get("world", {}).get("sites_building") == [], "Steady-state sample includes unfinished scene content")
    require(report["settings"].get("quality") == 1 and report["settings"].get("adaptive") is False and report.get("max_fps") == 30, "Unmatched quality/cap")
    mode, place = CASES[expected_case]
    require(report["case"].get("mode") == mode and report["case"].get("place") == place, "Wrong case")
    blocks = report.get("blocks", [])
    require(len(blocks) == (4 if mode == "static" else 1), "Missing actual blocks")
    if mode == "static":
        require([b.get("fog_enabled") for b in blocks] == [False, True, True, False], "Static comparison must retain ABBA order")
        require(all(b["camera_position"] == blocks[0]["camera_position"] and b["camera_basis"] == blocks[0]["camera_basis"] for b in blocks), "Static camera changed")
        require(all(b["fog_density"] == blocks[0]["fog_density"] and b["shadow_distance"] == blocks[0]["shadow_distance"] for b in blocks), "Static authored fog or lighting changed")
    results = []
    for block in blocks:
        rows = block.get("raw", [])
        require(len(rows) >= expected_frames and block.get("warmup_draws") == 24, "Incomplete raw sample")
        previous = block["started_usec"]
        frame = block["first_frame"]
        intervals = []
        viewport_timings = {"cpu_ms": [], "gpu_ms": []}
        for row in rows:
            require(row["at_usec"] > previous and row["frame"] == frame + 1 and row["frame_delta"] == 1, "Missing, duplicate or unordered draw")
            require(abs(row["interval_ms"] - (row["at_usec"] - previous) / 1000) < 1e-7, "Raw clock and interval disagree")
            intervals.append(finite(row["interval_ms"], "interval", True))
            previous, frame = row["at_usec"], row["frame"]
            require(abs(row["render_scale"] - .85) < 1e-6, "Adaptive/resolution scale changed")
            require(len(row["viewports"]) == 3, "Expected root and both phone viewport observations")
            for index, viewport in enumerate(row["viewports"]):
                require(viewport["active"] is (index == 0), "Pocketed phone rendered unexpectedly")
                for field in ("cpu", "gpu"):
                    value = optional_timing(viewport, field)
                    if index == 0 and value is not None:
                        viewport_timings[field + "_ms"].append(value)
                if index == 0:
                    require(set(viewport["passes"]) == {"visible", "shadow", "canvas"}, "Missing pass statistics")
                    for render_pass in viewport["passes"].values():
                        for value in render_pass.values():
                            finite(value, "render pass counter")
        require(previous == block["last_draw_usec"] and frame == block["last_frame"], "Terminal frame receipt mismatch")
        fps = len(intervals) * 1000 / sum(intervals)
        require(abs(fps - block["observed_fps"]) < .00001, "Reported FPS is not actual wall intervals")
        summary = {"label": block["label"], "wall_frame_ms": distribution(intervals), "observed_fps": fps,
                   "frames_over_33_333_ms": sum(x > 1000 / 30 for x in intervals),
                   "frames_over_50_ms": sum(x > 50 for x in intervals),
                   "renderer_timing": {k: distribution(v) if v else None for k, v in viewport_timings.items()},
                   "timing_availability": {k: len(v) for k, v in viewport_timings.items()},
                   "static_process_monitors_are_not_shipping_cpu": mode == "static"}
        for field in ("process_monitor_ms", "physics_monitor_ms", "render_setup_cpu_ms", "draw_calls", "primitives", "nodes",
                      "static_memory_bytes", "video_memory_bytes", "texture_memory_bytes", "buffer_memory_bytes", "sampling_cost_us"):
            data = [finite(r[field], field) for r in rows]
            summary[field] = {"minimum": min(data), "mean": sum(data) / len(data), "maximum": max(data)}
        summary["passes"] = {p: {k: sum(r["viewports"][0]["passes"][p][k] for r in rows) / len(rows)
                                     for k in ("draw_calls", "primitives", "objects")} for p in ("visible", "shadow", "canvas")}
        results.append(summary)
    return results


def inventory(project):
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=project).decode().split("\0")
    source = {name: digest(project / name) for name in tracked if name}
    instrumentation = {str(p.relative_to(project)): digest(p) for prefix in ("qa", "tools", "tests", "docs")
                       for p in (project / prefix).glob("mobile_quality_profile*") if p.is_file()}
    instrumentation.update({str(p.relative_to(project)): digest(p) for p in (project / "tests").glob("test_mobile_quality_profile*") if p.is_file()})
    instrumentation.update({str(p.relative_to(project)): digest(p) for p in (project / "docs").glob("PERFORMANCE_LR022*") if p.is_file()})
    assets = {str(p.relative_to(project)): digest(p) for p in (project / "assets").rglob("*") if p.is_file()}
    cache = {str(p.relative_to(project)): digest(p) for p in (project / ".godot/imported").glob("*") if p.is_file()}
    return {"source": source, "instrumentation": instrumentation, "assets_and_import_sidecars": assets, "imported_cache": cache}


def write(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--case", choices=CASES, required=True)
    parser.add_argument("--weather", choices=("clear", "fog"), default="fog")
    parser.add_argument("--frames", type=int, default=60)
    parser.add_argument("--seconds", type=float, default=20)
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--height", type=int, default=720)
    parser.add_argument("--timeout", type=float, default=360)
    parser.add_argument("--shader-cache", type=Path, help="Explicit warm shader cache; original failed-run cache must first be copied, never mutated")
    args = parser.parse_args(argv)
    require(30 <= args.frames <= 240 and 8 <= args.seconds <= 60 and 60 <= args.timeout <= 900, "Unbounded sample")
    require((args.width, args.height) in ((1280, 720), (2340, 1080)), "Unspecified resolution comparison")
    project, output = args.project.resolve(), args.output.resolve()
    require(not output.exists(), "Preserve previous output; choose a fresh directory")
    require(digest(args.godot) == ENGINE_SHA256, "Official engine hash mismatch")
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=project).decode().strip() == SOURCE16, "This first diagnosis must use exact source16")
    require(subprocess.run(["git", "diff", "--quiet", SOURCE16, "--", "game", "shaders", "project.godot", "assets"], cwd=project).returncode == 0, "Production source/assets differ from source16")
    require(os.environ.get("DISPLAY"), "Owned actual display required")
    icd = Path(os.environ.get("VK_ICD_FILENAMES", ""))
    require(icd.is_file(), "Explicit Vulkan ICD required")
    driver = Path(json.loads(icd.read_text())["ICD"]["library_path"])
    require(driver.is_file(), "Actual Vulkan driver library required")
    output.mkdir(parents=True)
    before = inventory(project)
    write(output / "source-before.json", before)
    mode, place = CASES[args.case]
    report_path = output / "raw.json"
    command = [str(args.godot.resolve()), "--path", str(project), "--rendering-method", "mobile", "--rendering-driver", "vulkan", "--audio-driver", "Dummy",
               "--script", "res://qa/mobile_quality_profile.gd", "--", "--mq-mode=" + mode, "--mq-place=" + place,
               "--mq-weather=" + args.weather, "--mq-frames=" + str(args.frames), "--mq-seconds=" + str(args.seconds),
               "--mq-width=" + str(args.width), "--mq-height=" + str(args.height), "--mq-output=" + str(report_path)]
    cache_path = args.shader_cache.resolve() if args.shader_cache else output / "cache"
    cache_before = {str(p.relative_to(cache_path)): digest(p) for p in cache_path.rglob("*") if p.is_file()} if cache_path.exists() else {}
    env = dict(os.environ, XDG_DATA_HOME=str(output / "user-data"), XDG_CACHE_HOME=str(cache_path))
    proof = {"source_commit": SOURCE16, "engine_sha256_before": ENGINE_SHA256, "icd": {"path": str(icd), "sha256": digest(icd), "library": str(driver), "library_sha256": digest(driver)},
             "command": command, "source_before": "source-before.json", "shader_cache": {"path": str(cache_path), "files_before": cache_before, "mode": "explicit_warm_seed" if cache_before else "fresh_cold"}, "sampling_configuration": vars(args) | {"project": str(project), "godot": str(args.godot), "output": str(output), "shader_cache": str(cache_path)},
             "passed": False, "local_invocation": True, "workflow_run_id": None}
    started = time.monotonic()
    try:
        with (output / "engine.log").open("wb") as handle:
            run = subprocess.run(command, cwd=project, env=env, stdout=handle, stderr=subprocess.STDOUT, timeout=args.timeout)
        proof["exit_code"] = run.returncode
        raw_log = (output / "engine.log").read_text(errors="replace")
        require(run.returncode == 0 and "OROM_MOBILE_QUALITY_OK" in raw_log, "Engine observation did not finish successfully")
        require(not any(s in raw_log for s in ("ERROR:", "SCRIPT ERROR:", "Parse Error:", "ObjectDB instances leaked", "resources still in use")), "Native error or resource lifetime failure")
        report = json.loads(report_path.read_text())
        summaries = validate_report(report, args.case, args.frames, (args.width, args.height))
        for block in report["blocks"]:
            picture = Path(block["image"]["path"])
            require(picture.parent == output and picture.is_file(), "Missing original screenshot")
            block["image"]["sha256"] = digest(picture)
        write(output / "summary.json", {"case": args.case, "weather": args.weather, "adapter": report["adapter"], "resolution": report["resolution"], "scaled_3d_size_estimate": report["scaled_3d_size_estimate"], "blocks": summaries, "images": [b["image"] for b in report["blocks"]], "scope": report["scope"]})
        proof["passed"] = True
    except (Refusal, subprocess.TimeoutExpired, OSError, ValueError) as exc:
        proof["failure"] = type(exc).__name__ + ": " + str(exc)
    finally:
        proof["wall_seconds"] = time.monotonic() - started
        after = inventory(project)
        write(output / "source-after.json", after)
        proof["source_unchanged"] = before == after
        proof["engine_sha256_after"] = digest(args.godot)
        proof["passed"] = proof["passed"] and proof["source_unchanged"] and proof["engine_sha256_after"] == ENGINE_SHA256
        proof["outputs"] = {str(p.relative_to(output)): {"sha256": digest(p), "bytes": p.stat().st_size} for p in output.iterdir() if p.is_file() and p.name != "proof.json"}
        write(output / "proof.json", proof)
    print(("OROM_MOBILE_QUALITY_VERIFIED " if proof["passed"] else "OROM_MOBILE_QUALITY_REFUSED ") + str(output))
    return 0 if proof["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
