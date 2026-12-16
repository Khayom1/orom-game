#!/usr/bin/env python3
"""Opt-in hosted coast/village readiness diagnosis; never a full ABBA gate."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import os
from pathlib import Path
import signal
from types import SimpleNamespace
import subprocess
import time

import host_focus_inputs as inputs
import render_budget_probe as probe
import run_render_budget_ci as frozen_ci

BASE = "98a8c93876a6880c9ee018287be726134de4fced"
BRANCH = "refs/heads/verification/orom-village-readiness-opt-in"
WORKFLOW = ".github/workflows/orom-village-readiness.yml"
CAPTURE = "qa/render_readiness_hosted.gd"
WRAPPER = "tools/run_render_readiness_ci.py"
REPORT = "render-readiness-native.json"
ADDITIONS = {WORKFLOW, CAPTURE, WRAPPER}
SOURCE_PINS = {
    **frozen_ci.PINS,
    "qa/render_budget_capture.gd": "cad264e00f408fe634e23c6d475b0fe0b0b4b51c280c185ba3ec7e5a7b958406",
    CAPTURE: "1c332e34cee2d747c6cb203d4729c80f2a3e49f1233d3602acb5d63050c59fc0",
}
NATIVE_SECONDS, OUTER_SECONDS = 300, 345
SCOPE = "Genuine Mobile/Vulkan readiness-only diagnostic. No ABBA, install, APK or device FPS acceptance."


def exact_source(project, commit, tree):
    changed = set(probe.git(project, "diff", "--name-only", BASE, commit).decode().splitlines())
    probe.require(changed == ADDITIONS, "Unexpected source change in the isolated readiness diagnostic")
    row = probe.source_snapshot(project, commit, tree, base=BASE)
    for name, expected in SOURCE_PINS.items():
        probe.require(row["files"][name]["sha256"] == expected, "Pinned diagnostic input changed: " + name)
    probe.require(row["files"][WRAPPER]["sha256"] == probe.sha(Path(__file__)), "Working controller differs")
    return row


def validate_native(report, source):
    probe.require(report.get("schema") == "orom-mobile-readiness-diagnostic-v1"
                  and report.get("passed") is True, "Native diagnostic gates did not pass")
    probe.require(report.get("display") not in (None, "", "headless")
                  and report.get("method") == "mobile" and report.get("driver") == "vulkan"
                  and any(x in report.get("adapter", "").lower() for x in ("llvmpipe", "lavapipe")),
                  "Actual hosted software Mobile/Vulkan display required")
    probe.require(report["engine"]["hash"] == probe.BUILD, "Native engine build differs")
    observed = report["output_observations"]
    probe.require(len(observed) == 1 and observed[0]["readback"] == [2340, 1080]
                  and observed[0]["window"] == [2340, 1080], "Persisted real viewport witness missing")
    expected = {key: source["files"][key]["sha256"] for key in
                probe.declared_sources(probe.read(Path.cwd() / "qa/render_budget_capture.gd").decode())}
    probe.require(report["source_before"] == expected == report["source_after"],
                  "Native declared source hashes differ")
    gates = report["gates"]
    probe.require([row["scenario"] for row in gates] == ["coast-day", "village-fog"],
                  "Missing original readiness sequence")
    for row in gates:
        dt = row["detail"]
        stream, content = dt["stream"], dt["content"]
        probe.require(row["passed"] is True and 1500 <= dt["wall_ms"] <= 90000
                      and stream["backdrop_ready"] and not stream["worker_active"]
                      and not stream["finalizing"] and stream["queued_cells"] == 0
                      and stream["queued_unloads"] == 0 and not content["decor_pending"]
                      and not content["sites_building"], "Missing/failed ready-state witness")
    return {"native_readiness_only": True, "wall_ms": {r["scenario"]: r["detail"]["wall_ms"] for r in gates}}


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--stage", required=True, choices=("source", "run"))
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--godot", type=Path)
    parser.add_argument("--backend-selection", type=Path)
    args = parser.parse_args()
    project = Path.cwd()
    commit = os.environ.get("GITHUB_SHA", "")
    tree = probe.git(project, "rev-parse", "HEAD^{tree}").decode().strip()
    probe.require(os.environ.get("GITHUB_REF") == BRANCH
                  and os.environ.get("GITHUB_EVENT_NAME") == "push"
                  and os.environ.get("GITHUB_WORKFLOW_REF") == "Khayom1/orom-game/" + WORKFLOW + "@" + BRANCH,
                  "Run only on the dedicated reviewed diagnostic reference")
    identity = inputs.ci_identity(project, commit, Path(__file__).resolve().parents[1], os.environ)
    source = exact_source(project, commit, tree)
    if args.stage == "source":
        probe.write(args.output, source)
        return 0

    proof = {"scope": SCOPE, "ci": identity, "source_tree": tree, "passed": False,
             "started_utc": datetime.now(timezone.utc).isoformat()}
    output = args.output.resolve()
    probe.require(not output.is_relative_to(project), "A fresh external output directory is required")
    output.mkdir(parents=True, mode=0o700)
    receipt = output / "readiness-proof.json"
    frozen_ci.phase_receipt(receipt, proof)
    deadline = time.monotonic() + OUTER_SECONDS

    # Reuse the frozen, authenticated Xorg startup, sampling and owned cleanup.
    # These constants change only in this separate process. The full ABBA
    # controller, source, workflow and pass criteria remain untouched.
    probe.QA, probe.REPORT = CAPTURE, REPORT
    probe.NATIVE_SECONDS, probe.OUTER_SECONDS = NATIVE_SECONDS, OUTER_SECONDS
    prepared_before = backend_before = None
    def interrupted(*_):
        raise probe.Refusal("Outer diagnostic deadline interrupted the run")
    old_term = signal.signal(signal.SIGTERM, interrupted)
    try:
        probe.require(args.godot is not None and args.backend_selection is not None, "Engine and backend receipt required")
        prepared_before = inputs.snapshot(project, source, identity)
        engine = args.godot.resolve()
        backend_before = frozen_ci.backend_snapshot(engine, args.backend_selection)
        files = SimpleNamespace(project=project, godot=engine, icd=Path(backend_before["icd"]["path"]))
        probe.write(output / "prepared-before.json", prepared_before)
        probe.write(output / "backend-before.json", backend_before)
        probe.run_native(files, output, backend_before, deadline)
        logs = probe.read(output / "engine.log").decode(errors="replace")
        probe.require("OROM_MOBILE_READINESS_DIAGNOSTIC_OK" in logs and not any(
            word in logs.lower() for word in ("error:", "resource leak", "resources still in use",
                                                "objectdb instances leaked", "failed to load")),
                      "Native log did not pass readiness/cleanup checks")
        report_data = probe.read(output / "native" / REPORT)
        proof["native_report"] = probe.record(report_data)
        proof["observation"] = validate_native(probe.json_data(report_data), source)
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        proof["failure"] = type(error).__name__ + ": " + str(error)[:600]
    finally:
        signal.signal(signal.SIGTERM, old_term)
        try:
            launch_file = output / "launch.json"
            if launch_file.is_file():
                launch = probe.json_data(probe.read(launch_file, 256 * 1024))
                proof["launch"] = launch
                proof["native_child_scope"] = "Readiness-only coast then village; frozen controller's launch cache-policy label is generic."
            proof["source_unchanged"] = source == exact_source(project, commit, tree)
            if prepared_before is not None:
                proof["prepared_unchanged"] = prepared_before == inputs.snapshot(project, source, identity)
            if backend_before is not None:
                proof["backend_unchanged"] = backend_before == frozen_ci.backend_snapshot(engine, args.backend_selection)
            if "native_report" in proof:
                probe.require(proof["native_report"] == probe.record(probe.read(output / "native" / REPORT)),
                              "Native report changed while validating the evidence")
        except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
            proof["integrity_failure"] = type(error).__name__ + ": " + str(error)[:600]
        proof["finished_utc"] = datetime.now(timezone.utc).isoformat()
        proof["passed"] = (bool(proof.get("observation")) and time.monotonic() <= deadline
                           and all(proof.get(k) is True for k in ("source_unchanged", "prepared_unchanged",
                                                                 "backend_unchanged"))
                           and "failure" not in proof and "integrity_failure" not in proof)
        frozen_ci.phase_receipt(receipt, proof)
    print("OROM_MOBILE_READINESS_CI_OK" if proof["passed"] else "OROM_MOBILE_READINESS_CI_FAILED")
    return 0 if proof["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
