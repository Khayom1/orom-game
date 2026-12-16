#!/usr/bin/env python3
"""Offline adversarial checks. Invoke with the same ledger and optional witness files."""
import argparse
from copy import deepcopy
import importlib.util
import io
import json
from contextlib import redirect_stdout
from pathlib import Path
import sys
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("check_trace", ROOT / "check_trace.py")
verifier = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verifier)


def expect_refusal(name, action):
    try:
        action()
    except ValueError:
        return
    raise AssertionError("bad input was accepted: " + name)


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ledger", type=Path, required=True)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--witness-json", type=Path)
    source.add_argument("--witness-dir", type=Path)
    args = parser.parse_args()
    raw = verifier.read(args.ledger)
    model_raw = verifier.read(ROOT / "reconciliation.json")
    model = verifier.snapshot(model_raw)
    rows = verifier.check(model, raw)
    if len(rows) != 92:
        raise AssertionError("coverage")
    refused = []
    def reject(name, action):
        expect_refusal(name, action)
        refused.append(name)
    reject("edited matrix digest", lambda: verifier.snapshot(model_raw+b" "))
    reject("edited ledger digest", lambda: verifier.check(model, raw+b"\n"))
    reject("duplicate object keys", lambda: verifier.decode('{"k":0,"k":1}'))
    reject("nonfinite number", lambda: verifier.decode('{"k":NaN}'))
    reject("ambiguous section", lambda: verifier.declarations(raw+b"\n## Requests\n"))
    reject("bad heading", lambda: verifier.declarations(raw.replace(b"### LR-092",b"### LR-92")))
    changes = {
        "missing requirement":lambda x:x["rows"].pop(),
        "duplicate request":lambda x:x["rows"].__setitem__(7, x["rows"][8]),
        "history versus declaration":lambda x:x["rows"][61].update(declared="COMPLETED"),
        "fabricated candidate":lambda x:x["rows"][91].update(classification="complete"),
        "asset becomes runtime":lambda x:x["rows"][61].update(level="native"),
        "physical baseline as acceptance":lambda x:x["rows"][21].update(level="native"),
        "stale staffing":lambda x:x["rows"][89].update(by=89),
        "blocked event made standing":lambda x:x["rows"][82].update(classification="standing"),
        "remove no-APK guard":lambda x:x["rows"][84].update(classification="partial"),
        "handoff loses evidence":lambda x:x["rows"][86].update(evidence=[1110]),
        "pin swap":lambda x:x["witnesses"]["hinge"].update(commit="b"*40),
        "pin path escape":lambda x:x["witnesses"]["school"].update(path="../foo"),
        "false readiness":lambda x:x["holds"][0].update(passed=True),
        "remove canopy gate":lambda x:x["holds"].pop(2),
        "remove owner gate":lambda x:x["holds"].pop(-2),
    }
    for name, change in changes.items():
        trial = deepcopy(model)
        change(trial)
        reject(name, lambda: verifier.check(trial, raw))
    if args.witness_json or args.witness_dir:
        if args.witness_json:
            data = {k:v.encode() for k,v in verifier.decode(verifier.read(args.witness_json)).items()}
        else:
            data = {k:verifier.read(args.witness_dir/k) for k in model["witnesses"]}
        verified = verifier.inspect_witnesses(model["witnesses"],data)
        if verifier.assessment(rows,verified) != verifier.decode(verifier.read(ROOT / "receipt.json")):
            raise AssertionError("witness receipt drift")
        reject("missing witness", lambda: verifier.inspect_witnesses(model["witnesses"],{}))
        # Check every source, not just a single favorable sample.
        for name in data:
            modified = {**data, name: data[name]+b"\n"}
            reject("byte drift: "+name, lambda: verifier.inspect_witnesses(model["witnesses"],modified))
    # Repeat the actual CLI path with a simulated new ledger and check distinct statuses.
    for options, expected in [([],0),(["--require-ready"],2),
                              (["--current-ledger",str(ROOT/"README.md")],3)]:
        with patch.object(sys, "argv", ["check_trace.py","--ledger",str(args.ledger),*options]):
            with redirect_stdout(io.StringIO()) as capture:
                result = verifier.main()
        report = json.loads(capture.getvalue())
        if (result != expected or report["consolidated_test_ready"] or report["apk_authorized"]
                or report["release_authorized"] or report["observed_source_witnesses"]["verified"]):
            raise AssertionError("wrong CLI disposition")
    print(json.dumps({"expected_refusals":len(refused),"cli_exit_codes":[0,2,3],
                      "witness_inputs":bool(args.witness_json or args.witness_dir),
                      "rows":len(rows),"result":"PASS"},sort_keys=True))


if __name__ == "__main__":
    run()
