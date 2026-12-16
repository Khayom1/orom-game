#!/usr/bin/env python3
"""Emit a private Phase 1 OROM minibus script-layout treatment, never a game patch."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re

STOCK = "f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8"
BUS = "game/passenger_minibus.gd"
ART = "game/minibus_art.gd"
EXACT = {
    BUS: "e81866d67e0861abbdc520596c4a4f81409c2e03f9bff7afcdc7b0a422615f8d",
    ART: "d1b2f5c8e7020767dd1f74806b29de2b6640334ca2a42ea64cbcd47842d76a9d",
}
IMPORT = b'const Coach = preload("res://game/minibus_art.gd")\n'
COACH_ROOT = b"extends RefCounted\n"
NESTED = b"class Coach extends RefCounted:\n"
PRELOAD = re.compile(rb'\bpreload\("(res://[^"\r\n]+)"\)')


def h(data):
    return hashlib.sha256(data).hexdigest()


def read_pin(root, name):
    file = root / name
    if file.resolve() != file or not file.is_file() or file.stat().st_size > 65536:
        raise ValueError(f"not a bounded real source file: {name}")
    data = file.read_bytes()
    if h(data) != EXACT[name]:
        raise ValueError(f"stock source hash changed: {name}")
    return data


def nested_art(art):
    if not art.startswith(COACH_ROOT) or not art.endswith(b"\n") or b"\r" in art:
        raise ValueError("unexpected art declaration/newlines")
    # Blank lines stay blank. Prefix every other line, including comments,
    # with just one level. Preserve all byte contents beyond that prefix.
    body = art[len(COACH_ROOT):]
    indent = b"".join((b"\t" + line if line != b"\n" else line)
                      for line in body.splitlines(keepends=True))
    if b"".join(line[1:] if line != b"\n" else line
                for line in indent.splitlines(keepends=True)) != body:
        raise ValueError("art nesting does not invert exactly")
    return NESTED + indent + b"\n"


def transform(bus, art):
    if h(bus) != EXACT[BUS] or h(art) != EXACT[ART]:
        raise ValueError("stock source hash changed")
    if bus.count(IMPORT) != 1 or bus.count(b"res://game/minibus_art.gd") != 1:
        raise ValueError("not exactly one known edge to the art script")
    if NESTED in bus or b"\r" in bus:
        raise ValueError("unexpected stock bus layout")
    block = nested_art(art)
    before, after = bus.split(IMPORT)
    candidate = before + block + after
    if candidate.replace(block, IMPORT, 1) != bus:
        raise ValueError("transform does not reconstruct the complete stock class")
    declared = Counter(PRELOAD.findall(bus) + PRELOAD.findall(art))
    declared[b"res://game/minibus_art.gd"] -= 1
    if Counter(PRELOAD.findall(candidate)) != +declared or b"res://game/minibus_art.gd" in candidate:
        raise ValueError("new or eagerly shifted preload")
    return candidate


def emit(source, output):
    root = Path(source).resolve(strict=True)
    target = Path(output).absolute()
    # Reject symlinks, absolute traversal, nesting in the reference, or
    # an ancestor of the reference before doing any destination write.
    if target.resolve() != target or root == target or root in target.parents or target in root.parents:
        raise ValueError("output must be a fresh separate scratch path")
    if target.exists() or not target.parent.is_dir():
        raise ValueError("output exists or its scratch parent is missing")
    bus, art = read_pin(root, BUS), read_pin(root, ART)
    candidate = transform(bus, art)
    receipt = {
        "kind": "scratch_source_phase1_not_product",
        "source_base_for_exact_inputs": STOCK,
        "whole_checkout_verified_by_tool": False,
        "inputs_sha256": EXACT,
        "source_and_candidate_bytes": [len(bus), len(candidate)],
        "local_overlay_sha256": {BUS: h(candidate)},
        "retains_original_art_source": True,
        "removed_preload": "res://" + ART,
        "native_parity_verified": False,
        "packed_gdc_verified": False,
        "speedup_verified": False,
    }
    target.mkdir(mode=0o700, exist_ok=False)
    (target / "game").mkdir(mode=0o700)
    with (target / BUS).open("xb") as f:
        f.write(candidate)
    with (target / "source-receipt.json").open("x", encoding="utf-8") as f:
        f.write(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stock_source_root", type=Path)
    parser.add_argument("fresh_scratch_output", type=Path)
    args = parser.parse_args()
    try:
        receipt = emit(args.stock_source_root, args.fresh_scratch_output)
    except (ValueError, OSError) as exc:
        parser.exit(2, f"refused: {exc}\n")
    print(json.dumps(receipt, sort_keys=True))


if __name__ == "__main__":
    main()
