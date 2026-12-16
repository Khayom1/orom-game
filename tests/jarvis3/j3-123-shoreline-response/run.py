#!/usr/bin/env python3
"""Replay the smoke fixture in two fresh Godot processes and compare exact bytes."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "prototypes" / "jarvis3" / HERE.name))
from prepare import AUTHORED, DOCS, ENGINE, ENGINE_SHA, HERE as SRC, INPUTS, check, engine, godot, reads, sha, stage


def fresh(binary, files):
    with tempfile.TemporaryDirectory(prefix="j3-123-shore-") as tmp:
        scratch = Path(tmp)
        stage(scratch, files)
        engine(binary, scratch)
        godot(binary, scratch, ["--editor", "--import"], timeout=60)
        data = []
        for _ in range(2):
            godot(binary, scratch, ["--fixed-fps","120","-s","res://probe.gd"], timeout=35)
            data.append((scratch/"fixture.json").read_bytes())
        check(data[0] == data[1], "non-reproducible Godot results")
        return data[0]


def summary(raw, files):
    parsed = json.loads(raw)
    check(parsed["schema"] == "orom.j3.shoreline.trace.v1" and parsed["sim_hz"] == 60
          and parsed["checks"] >= 3100, "short, wrong or missing native test")
    return {
        "schema":"orom.j3.shoreline.receipt.v1",
        "engine":ENGINE, "engine_sha256":ENGINE_SHA, "fresh_processes":2,
        "evidence_kind":"Godot headless native nodes, resources and physics raycasts; not a GPU framebuffer",
        "native_check_count":parsed["checks"],
        "input_pins":{name:{"commit": INPUTS[name][0], "sha256":sha(files[name])} for name in INPUTS},
        "source_sha256":{**{name:sha((SRC/name).read_bytes()) for name in (*AUTHORED,"prepare.py")},
                         **{name:sha((HERE/name).read_bytes()) for name in ("run.py","probe.gd","preview.py","test_evidence.py")}},
        "trace_sha256":sha(raw), "trace_bytes":len(raw),
        "resolutions":{k:{"foot_classes":parsed[k]["by_material"], "skip_sink_events":
                          [v["kind"] for v in parsed[k]["stone"]], "budget":parsed[k]["budgets"]}
                       for k in ("calm","raised")},
        "overload_controls":parsed["controls"],
        "cpu_preview_sha256":{name:sha((DOCS/name).read_bytes()) for name in ("cpu-calm.png","cpu-raised.png")},
    }


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--git-dir",required=True,type=Path)
    args.add_argument("--godot",type=Path)
    args.add_argument("--emit",action="store_true")
    a = args.parse_args()
    if a.emit and not a.godot:
        args.error("--emit requires --godot")
    files = reads(a.git_dir.resolve())
    trace = DOCS/"fixture.json"
    receipt = DOCS/"receipt.json"
    raw = fresh(a.godot.resolve(),files) if a.godot else trace.read_bytes()
    proof = (json.dumps(summary(raw,files), indent=2, sort_keys=True)+"\n").encode()
    if a.emit:
        trace.write_bytes(raw)
        receipt.write_bytes(proof)
    check(raw == trace.read_bytes() and proof == receipt.read_bytes(),"evidence byte mismatch")
    print("PASS", json.loads(raw)["checks"], "checks", sha(raw))


if __name__ == "__main__":
    main()
