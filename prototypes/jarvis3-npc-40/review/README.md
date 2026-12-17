# Visual evidence, one actor at a time

`rubric.json` defines ten explicit PASS/HOLD decisions. This companion checker validates receipt completeness, not artistic quality. Never substitute a complete packet for visual approval. Keep private images out of the package and the tool. The R7E baseline is a *negative control* from an older review, not a delivered character.

For a single standalone, skinned metre/Y-up GLB with one **Face**, **Dermis** or **Skin** material primitive:

```sh
python3 quality_gate.py actor.glb --template F01M01 --images captures >actor.review.json
# Inspect real frames, fill reviewer and each observation, change only demonstrated checks to PASS.
python3 quality_gate.py actor.glb --review actor.review.json --roster roster.json --images captures --peer sibling.glb --peer other.glb
```

Use full Godot capture including neutral identity views. Expected `captures/result.json` has `glb_sha256`, `frames` keyed by filenames, and `godot` with a non-headless `display`, `walk_deforms_skin` and `captures` listing each `file`. The measured `captures/device.json` requires the same `glb_sha256`, `phone`, `os`, `renderer`, `build`, `resident_actors`, `seconds`, `p95_ms`, `peak_resident_bytes`, `package_bytes`. Include real device logs for human review. The checker does not certify costs, image provenance, targets or subjective fidelity.

Missing evidence means HOLD (exit 1). Offline comparisons may use `--prefix cycles_` to inventory frames and will stay on HOLD. Camera-matched identity review remains essential: head hashes only flag exact or normalized copies, not every near-copy, resculpt, retopology or visual look-alike. Give the intended peer set, not another LOD of the same actor. Do not count variants, pilot renders or visual controls against the roster.

`control-holds.json` records two rejected controls. The changed-clothes comparison caught a scaled copy even though its GLB hash and absolute 3D head coordinates changed.

