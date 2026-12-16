# LR129 calibration verification

This sidecar verifies the exact released OROM J3 synthetic vehicle subtree without
editing it. [Read the human report](REPORT.md). The machine schema has 39 dispatch
metrics per released trim. All 24 driveable identities remain detached from stock.

A pass of a pinned configuration field is explicitly not a proven native, OEM
or road result. Nearby market, production month, body, engine variant, gearset,
limited secondary or unverified source rows are not silently accepted. The source
ledger bytes and JSON row locators are pinned; a verifier cannot certify the
truth of a publisher's evidence solely from that fingerprint. Native scenarios
and physical test conventions must both match. No indicated Vmax if a terminal
window is censored; no OEM cycle conclusion from a synthetic stationary roller;
no acoustic claim from RPM/load/overrun controls. Tolerances were declared
independently before revised measurements and are not safety limits or user rules.

## Portable replay

Use a local Git object store with the exact released commit; the script selects
only the named public synthetic subtree and verifies its tree and generated
mount. No old source registry, other branch, Android build or external site login
is needed. Provide the exact official Linux Godot 4.6.3 executable.

```sh
run="$(mktemp -d)"
python -BO verification/replay_published_baseline.py --git-dir "$RELEASED_GIT_STORE" \
  --godot "$GODOT_463" --receipt-dir "$run"
python -BO -m unittest discover -s verification/tests -p test_acceptance.py -v
python -BO verification/compare_calibration.py \
  --bundle verification/evidence/final-comparison-bundle.json --artifact-root . \
  --receipt "$run/comparison.json"
cmp "$run/comparison.json" verification/evidence/final-comparison-report.json
python -BO verification/render_report.py --evidence-dir verification/evidence --output "$run/report.md"
cmp "$run/report.md" verification/REPORT.md
```

A cold peer comparison can be regenerated with
`review_peer_measurements.py --help`: the named exact files and SHA-256 appear in
`evidence/peer-measurement-review.json`. The compact reference summary points to
both exact source ledgers; `audit_reference_ledgers.py` regenerates the bulky
human-oriented aggregate from those same source bytes. No raw historic owner,
home or save rows are included. Independent repeat/chassis matching, fuel control
and native powertrain mutation attestations are separate from the source matrix.
