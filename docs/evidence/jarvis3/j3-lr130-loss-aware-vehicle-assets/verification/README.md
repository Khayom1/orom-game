# LR130 verification lane

[Human report](REPORT.md). The final compact evidence bundle binds separately
frozen artifact, loading, physical, rigid-animation and experimental texture
receipts. The shipped synthetic predecessor is immutable. The final pass is
static transport and the **suffix-only eager physical yard**, not a combined
progressive-loader playable path.

From the LR130 artifact root, check exact provided receipts and negative controls:

```sh
out="$(mktemp -d)"
python -BO verification/final_compatibility.py --root . \
  --bundle verification/evidence/evidence-bundle.json --receipt "$out/combined.json"
cmp "$out/combined.json" verification/evidence/combined-compatibility-receipt.json
python -B -m unittest discover -s verification/tests -p 'test_*.py' -v
python -BO -m unittest discover -s verification/tests -p 'test_*.py' -v
```

To repeat independent cold editor import, runtime CPU resource metrics and
native geometry/material reads, use the exact already staged public predecessor
as `BASE` and materialize the frozen revision using the separate author's tool
in fresh scratch. The original assets remain unchanged. Use the exact Linux
Godot 4.6.3 executable; no A35, external display or stock setup is required.

```sh
python -BO packed_art/repack.py --source "$BASE" --output "$out/packed"
python -BO verification/replay.py --godot "$GODOT_463" \
  --before "$BASE" --after "$out/packed" \
  --after-manifest-sha256 fd2d09f7f1987a096c462e0eb659f58ba43c62ac9d506652689417455cb51d20 \
  --receipt "$out/measurement.json"
python -BO verification/build_isolated_glb_yard.py \
  --before "$BASE" --packed "$out/packed" \
  --packed-sha256 fd2d09f7f1987a096c462e0eb659f58ba43c62ac9d506652689417455cb51d20 \
  --output "$out/yard" --receipt "$out/yard-pin.json"
cmp "$out/yard-pin.json" verification/evidence/packed-physical-stage-pin.json
```

Timing and shared PSS naturally vary. `review_stats.py` separates transport,
cache bytes, CPU-process categories and cold/warm times. No rendered-frame,
physical GPU/device profiling, real stock, remote write, purchase, or export
is part of the workflow. Intermediate asset copies, import caches, and
machine-local probes are not included in this source/evidence lane.
