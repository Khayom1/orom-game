#!/usr/bin/env python3
"""Run the unchanged render-budget observer on a source-bound public CI checkout.

The local donor/ICD-pinned controller is retained verbatim. This separate adapter
uses actual fresh CI imports and records the hosted lavapipe implementation. It
does not represent those observations as the old local backend or as phone FPS.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

import host_focus_inputs as inputs
import render_budget_probe as probe

BASE = "ecb3a8d438dae6a98a5faa086573f52f3b5a7345"
PINS = {
    "assets/rural/manifest.json": "af4edb931b8f659c7475e508b669d06b1b57256f1b1ad46d24aa98b5d33688cc",
    "game/world_stream.gd": "1e494fc4f4c94f7c012308ad70665f85c3c13d9c2cdea9819dc5f60c3c9a550b",
    "game/main.gd": "0d83f3eb3ddaa2878ac1b92aaf397ac685c2e826dfb1fcc9078c22ed892941d8",
    "game/render_budget.gd": "ca198e45e23856f0ca65bde8dee7114d9099349eadc6062744349cb41378f01f",
    "qa/render_budget_capture.gd": "703fe600e605fe0f61f0e813bfcdbf068f6a5d6aaf10650ac5c47a7499ddd9d7",
    "tools/render_budget_probe.py": "2dd4185d217efbde1841c4c2f3bb7d98e9888ba34efe8de2e5472609e3ed41f1",
    "tools/host_focus_inputs.py": "afc0c397b942f36cf6c4e0b2d57ee48be9eec9bb762fc76ad8d8f8611cd48968",
}
SUPPORT = {
    "tools/render_budget_probe.py",
    "assets/rural/manifest.json",
    ".github/workflows/render-budget-verification.yml",
    "tools/run_render_budget_ci.py", "tools/host_focus_inputs.py",
    "tools/restore_verified_raw_assets.py", "tests/test_verified_raw_assets.py",
    "tests/test_render_budget_ci.py", "docs/RENDER_BUDGET_ACTIONS_17.md",
}
SCOPE = (probe.SCOPE + " Separate public hosted runner, fresh local imports and "
         "fingerprinted system lavapipe; not comparable to a different machine "
         "as a controlled performance pair. Old local failed attempts remain.")


class Interrupted(probe.Refusal):
    """An actual outer signal; incomplete final checks cannot be accepted."""


def phase_receipt(path, value):
    """A signal must not reuse a temporary file opened by the interrupted write."""
    data = json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True, allow_nan=False) + "\n"
    descriptor, temporary = tempfile.mkstemp(prefix=".phase-", suffix=".tmp", dir=path.parent)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
            stream.write(data)
            stream.flush()
        os.replace(temporary, path)
    finally:
        try:
            Path(temporary).unlink(missing_ok=True)
        except OSError:
            pass


def source(project, commit, tree):
    row = probe.source_snapshot(project, commit, tree, base=BASE)
    changed = set(probe.git(project, "diff", "--name-only", BASE, commit).decode().splitlines())
    probe.require(changed and changed <= SUPPORT, "Unexpected runtime or observer change in CI adapter")
    for name, expected in PINS.items():
        probe.require(row["files"][name]["sha256"] == expected, "Immutable observed input changed: " + name)
    for name, path in (("tools/run_render_budget_ci.py", Path(__file__)),
                       ("tools/host_focus_inputs.py", Path(inputs.__file__))):
        probe.require(probe.sha(path) == row["files"][name]["sha256"], "Running CI module differs from source")
    return row


def elf64_x86(path):
    with Path(path).open("rb") as stream:
        header = stream.read(64)
    probe.require(len(header) == 64 and header[:6] == b"\x7fELF\x02\x01" and
                  int.from_bytes(header[18:20], "little") == 62,
                  "Expected actual little-endian ELF64 x86-64 Vulkan library")


def resolve_library(original, value, ldconfig):
    name = Path(value["ICD"]["library_path"])
    if name.is_absolute():
        library = name
    elif (original.parent / name).is_file():
        library = original.parent / name
    else:
        matches = set()
        for line in ldconfig.splitlines():
            fields = line.strip().split()
            if fields and fields[0] == name.name and "x86-64" in line and "=>" in line:
                matches.add(Path(line.rsplit("=>", 1)[1].strip()))
        probe.require(len(matches) == 1, "Ambiguous or missing system lavapipe library")
        library = matches.pop()
    library = library.resolve(strict=True)
    probe.require(library.is_file() and library.name.startswith("libvulkan_lvp.so"), "Unexpected Vulkan implementation")
    elf64_x86(library)
    return library


def select_backend(output, directory=Path("/usr/share/vulkan/icd.d")):
    """Record the real distribution ICD, resolving only its library path."""
    probe.require(not output.exists(), "Fresh backend selection directory required")
    candidates = sorted(directory.glob("*lvp*.json"))
    explicit = [path for path in candidates if "x86_64" in path.name]
    candidates = explicit or candidates
    probe.require(len(candidates) == 1, "Ambiguous system lavapipe ICD")
    original = candidates[0].resolve(strict=True)
    raw = probe.read(original)
    value = probe.json_data(raw)
    library = resolve_library(original, value, subprocess.check_output(["ldconfig", "-p"], text=True, timeout=10))
    normalized = json.loads(json.dumps(value))
    normalized["ICD"]["library_path"] = str(library)
    output.mkdir(parents=True, mode=0o700)
    (output / "original-icd.json").write_bytes(raw)
    probe.write(output / "runner-lavapipe.json", normalized)
    record = {
        "schema": "orom-render-budget-system-backend-v1",
        "original_icd": {"path": str(original), **probe.record(raw)},
        "icd": {"path": str(output / "runner-lavapipe.json"), **probe.record(probe.read(output / "runner-lavapipe.json"))},
        "library": {"path": str(library), "bytes": library.stat().st_size, "sha256": probe.sha(library)},
        "scope": "Actual distribution lavapipe. Only ICD.library_path is normalized; not the previous local private backend.",
    }
    probe.write(output / "selection.json", record)
    return record


def backend_snapshot(godot, selection):
    data = probe.read(selection)
    record = probe.json_data(data)
    probe.require(record.get("schema") == "orom-render-budget-system-backend-v1", "Invalid backend receipt")
    probe.require(probe.sha(godot) == probe.ENGINE, "Official engine executable pin mismatch")
    for key in ("original_icd", "icd", "library"):
        row = record[key]
        path = Path(row["path"])
        probe.require(path.is_absolute() and path.is_file() and path.stat().st_size == row["bytes"] and
                      probe.sha(path) == row["sha256"], "Backend selection bytes changed: " + key)
    original = probe.json_data(probe.read(record["original_icd"]["path"]))
    normalized = probe.json_data(probe.read(record["icd"]["path"]))
    copied = dict(original)
    copied["ICD"] = dict(original["ICD"], library_path=record["library"]["path"])
    probe.require(copied == normalized, "Backend normalization changed more than library_path")
    library = Path(record["library"]["path"])
    probe.require(library.name.startswith("libvulkan_lvp.so"), "Non-lavapipe driver supplied")
    elf64_x86(library)
    return {"engine": {"path": str(godot), "sha256": probe.ENGINE},
            **{key: record[key] for key in ("original_icd", "icd", "library")},
            "selection": {"path": str(selection), **probe.record(data)}, "scope": record["scope"]}


def run(args):
    start = time.monotonic()
    deadline = start + probe.OUTER_SECONDS
    probe.require(not args.output.exists() and not args.output.is_relative_to(args.project), "Fresh external evidence directory required")
    args.output.mkdir(parents=True, mode=0o700)
    proof = {"schema": "orom-render-budget-ci-v1", "passed": False, "engine_launched": False,
             "source_commit": args.source_commit, "source_tree": args.source_tree,
             "started_utc": datetime.now(timezone.utc).isoformat(), "scope": SCOPE,
             "host_wide_isolation_verified": False, "phase": "preflight",
             "final_checks_complete": False, "output_inventory_complete": False,
             "cleanup_pending": False}
    before = prepared = backend = identity = None
    native_validated = False
    receipt = args.output / "proof.json"
    handlers = {}
    def interrupted(signum, _frame):
        if proof.get("interrupted"):
            return  # A repeated signal must not interrupt the owned cleanup already unwinding.
        proof.update(passed=False, interrupted=True, interruption_signal=int(signum),
                     interrupted_utc=datetime.now(timezone.utc).isoformat(),
                     interrupted_phase=proof["phase"],
                     cleanup_pending=proof["cleanup_pending"] or proof["phase"] == "native_running",
                     failure="Outer invocation interrupted by signal " + str(signum))
        try:
            phase_receipt(receipt, proof)
        except OSError as error:
            proof["interruption_receipt_error"] = type(error).__name__ + ": " + str(error)[:240]
        raise Interrupted(proof["failure"])

    def retain_launch():
        launch_path = args.output / "launch.json"
        if launch_path.is_file():
            proof["launch"] = probe.json_data(probe.read(launch_path, 256 * 1024))
        launch = proof.get("launch", {})
        proof["engine_launched"] = launch.get("native_started") is True
        if proof.get("launch_requested"):
            released = (launch.get("child_cleanup", {}).get("reaped") is True and
                        launch.get("display_cleanup", {}).get("reaped") is True and
                        launch.get("authority_removed") is True)
            proof["cleanup_pending"] = not released

    def finish_interrupted():
        # run_native owns release in its finally. Only read its small receipt here;
        # never spend the outer five-second grace on the full input inventory.
        try:
            retain_launch()
        except (OSError, ValueError, KeyError, TypeError) as error:
            proof["launch_receipt_error"] = type(error).__name__ + ": " + str(error)[:240]
        proof.update(passed=False, phase="interrupted",
                     final_validation_incomplete=True,
                     final_validation_skipped="Outer interruption; no acceptance without all final checks",
                     finished_utc=datetime.now(timezone.utc).isoformat(),
                     wall_seconds=time.monotonic() - start)
        phase_receipt(receipt, proof)
        print("OROM_RENDER_BUDGET_CI_FAILED " + str(args.output))
        return 1

    for signum in (signal.SIGTERM, signal.SIGINT):
        handlers[signum] = signal.signal(signum, interrupted)
    try:
        phase_receipt(receipt, proof)
        try:
            identity = inputs.ci_identity(args.project, args.source_commit, Path(__file__).resolve().parents[1], os.environ)
            proof["ci"] = identity
            before = source(args.project, args.source_commit, args.source_tree)
            prepared = inputs.snapshot(args.project, before, identity)
            backend = backend_snapshot(args.godot, args.backend_selection)
            args.icd = Path(backend["icd"]["path"])
            probe.write(args.output / "source-before.json", before)
            probe.write(args.output / "prepared-before.json", prepared)
            proof["backend_before"] = backend
            source_hashes = {name: before["files"][name]["sha256"] for name in
                             probe.declared_sources(probe.read(args.project / probe.QA).decode())}
            proof["plan"] = {"native_seconds": probe.NATIVE_SECONDS, "outer_seconds": probe.OUTER_SECONDS,
                             "kill_grace_seconds": 5, "capture": probe.QA,
                             "capture_sha256": PINS[probe.QA], "declared_source_hashes": source_hashes,
                             "xorg_config_sha256": probe.digest(probe.XORG_CONFIG.encode()),
                             "output_size": list(probe.SIZE), "readiness_deadline_seconds": 90,
                             "controller_sha256": PINS["tools/render_budget_probe.py"],
                             "previous_controller_sha256": "2694f030dcaa78c0c0d0170c5959b84b219d00c776e93370bb36d26d399c0025",
                             "controller_change_scope": "Authenticated display startup only, within the same15s deadline"}
            if args.stage == "run":
                proof.update(launch_requested=True, phase="native_running", cleanup_pending=True)
                phase_receipt(receipt, proof)
                proof["launch"] = probe.run_native(args, args.output, backend, deadline)
                retain_launch()
                proof["phase"] = "native_observation_validation"
                raw_log = probe.read(args.output / "engine.log")
                probe.validate_log(raw_log.decode(errors="replace"))
                proof["validated_log"] = probe.record(raw_log)
                raw_report = probe.read(args.output / "native" / probe.REPORT)
                report = probe.json_data(raw_report)
                proof["validated_report"] = probe.record(raw_report)
                proof["result"] = probe.validate_report(report, args.output / "native", source_hashes)
                probe.require(report["elapsed_wall_seconds"] <= proof["launch"]["wall_seconds"] + 1,
                              "Native report duration exceeds actual child")
                native_validated = True
            else:
                proof["status"] = "prepared_only_not_executed"
        except Interrupted:
            raise
        except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
            proof["failure"] = type(error).__name__ + ": " + str(error)[:2000]
        retain_launch()
        proof["phase"] = "final_validation"
        phase_receipt(receipt, proof)  # Remains failed until every expensive after-check finishes.
        try:
            if before is not None:
                after = source(args.project, args.source_commit, args.source_tree)
                probe.write(args.output / "source-after.json", after)
                probe.require(before == after, "Source mutated during CI observation")
                proof["source_unchanged"] = True
            if prepared is not None:
                after = inputs.snapshot(args.project, before, identity)
                probe.write(args.output / "prepared-after.json", after)
                probe.require(prepared == after, "Fresh CI raw/import/resource input mutated")
                proof["prepared_unchanged"] = True
            if backend is not None:
                proof["backend_after"] = backend_snapshot(args.godot, args.backend_selection)
                probe.require(backend == proof["backend_after"], "Engine/backend changed")
            for field, path in (("validated_log", args.output / "engine.log"),
                                ("validated_report", args.output / "native" / probe.REPORT)):
                if field in proof:
                    probe.require(probe.record(probe.read(path)) == proof[field], "Validated evidence mutated")
            for row in proof.get("result", {}).get("images", []):
                probe.require(probe.record(probe.read(args.output / "native" / row["path"])) ==
                              {key: row[key] for key in ("bytes", "sha256")}, "Original PNG mutated")
            proof["final_checks_complete"] = all(value is not None for value in (before, prepared, backend))
        except Interrupted:
            raise
        except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
            proof["integrity_failure"] = type(error).__name__ + ": " + str(error)[:2000]
        proof["phase"] = "output_inventory"
        phase_receipt(receipt, proof)
        proof["outputs"] = {p.relative_to(args.output).as_posix(): {"bytes": p.stat().st_size, "sha256": probe.sha(p)}
                            for p in sorted(args.output.rglob("*")) if p.is_file() and p != receipt and
                            not p.name.startswith(".phase-") and
                            not any(part in ("cache", "user-data", "user-config") for part in p.relative_to(args.output).parts)}
        proof["output_inventory_complete"] = True
        proof.update(finished_utc=datetime.now(timezone.utc).isoformat(), wall_seconds=time.monotonic() - start)
        if proof["wall_seconds"] > probe.OUTER_SECONDS:
            proof["outer_deadline_exceeded"] = True
        complete = (proof["final_checks_complete"] and proof["output_inventory_complete"] and
                    not any(key in proof for key in ("failure", "integrity_failure", "interrupted", "outer_deadline_exceeded")))
        proof.update(phase="complete", passed=bool(native_validated and complete))
        phase_receipt(receipt, proof)
        accepted = proof["passed"] or (args.stage == "plan" and complete)
        print(("OROM_RENDER_BUDGET_CI_OK" if proof["passed"] else "OROM_RENDER_BUDGET_CI_PLAN_OK" if accepted else
               "OROM_RENDER_BUDGET_CI_FAILED") + " " + str(args.output))
        return 0 if accepted else 1
    except Interrupted:
        return finish_interrupted()
    finally:
        for signum, handler in handlers.items():
            signal.signal(signum, handler)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--stage", choices=("source", "backend", "plan", "run"), required=True)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--source-commit", default=os.environ.get("OROM_CHECKOUT_SOURCE"))
    parser.add_argument("--source-tree")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--backend-selection", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(argv)
    args.project = args.project.resolve(strict=True)
    args.output = args.output.absolute()
    if args.stage == "backend":
        select_backend(args.output)
        print("OROM_RENDER_BUDGET_SYSTEM_BACKEND_OK " + str(args.output))
        return 0
    if not args.source_tree:
        args.source_tree = probe.git(args.project, "rev-parse", "HEAD^{tree}").decode().strip()
    if args.stage == "source":
        row = source(args.project, args.source_commit, args.source_tree)
        probe.require(not args.output.exists(), "Fresh source receipt required")
        args.output.parent.mkdir(parents=True, exist_ok=True)
        probe.write(args.output, row)
        print("OROM_RENDER_BUDGET_CI_SOURCE_OK " + args.source_commit)
        return 0
    executable = shutil.which(args.godot)
    probe.require(executable and args.backend_selection is not None, "Engine and backend selection required")
    args.godot = Path(executable).resolve(strict=True)
    args.backend_selection = args.backend_selection.resolve(strict=True)
    return run(args)


if __name__ == "__main__":
    raise SystemExit(main())
