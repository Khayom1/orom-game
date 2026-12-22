# OROM visual quality and mobile acceptance

The benchmark is above **80/100** per asset, judged against the owner's AAA-quality reference. A previous evaluation at 70–79 is not approval under this standard. The number is a documented art judgment, not an objective similarity measurement. Character quality must not be achieved by copying the reference person's identity.

## Every change has two separate gates

1. **Appearance.** Review the exact asset inside OROM against the previous exact asset at matched camera, lighting, renderer and resolution. Assess close materials and edges, spatial plausibility and human scale, visual variety and authored detail, and continuity across ordinary gameplay and distance transitions. See a person in motion as well as close up; examine eyelids, skin and hairline without making everyone look alike. See a building at street level, from both public approaches, and in visitor-facing rooms. An asset with only a packer result is not upgraded art.
2. **Cost and playability.** Report resource bytes, materials/surfaces, triangle counts, texture dimensions and observed render calls/primitives. Keep stable collision, world coordinates and routes. A smaller source file is not evidence of better FPS or reduced render load. A Godot Mobile desktop Vulkan run is not physical Android profiling. Capture exact before/after screenshots plus a reproducible test or inventory.

Keep results separate per model and revision. Never promote an unreviewed family, neighboring building or entire roster because one benchmark passed. Treat untested and below-80 assets as unfinished. Leave the established playable branch intact until a candidate passes; do not send below-gate preview art as a finished result.

## Checking a staged building update

`tools/model_inventory/promotion_gate.py` checks a human-entered receipt, not the visual rating itself. It rejects an exact 80, an incomplete or larger near/far pair, changed bytes, duplicate screenshots, and edits to the accepted bazaar or release workflows.

```sh
python3 tools/model_inventory/promotion_gate.py --repo . \
  --receipt /path/to/review.json --proof-root /path/to/native-proof
python3 -B -m unittest discover -s tools/model_inventory -p test_promotion_gate.py
```

The receipt uses the exact parent commit in `base` and keys its `assets` object by `school`, `hospital`, `reception`, `grocery`, or `pharmacy`. Each row binds the five rubric scores, sum (`score`), independent reviewer, `surface: "stock_game"`, and `renderer: "godot_mobile"`. Add a `models` map from runtime path to exact `bytes` and `sha256`, and three separate local proof records (`native_report`, `screen_a`, `screen_b`) with relative path, length and SHA-256. For packed scenes, stage removal of the old GLBs as well.

Record site/door and path regression separately. A renderer that runs on the cloud computer is not proof of a physical phone's FPS or memory envelope.

The optional `town` receipt row covers the exact staged procedural streetscape inputs instead of a model pair. It requires comparable district and quarter camera measurements `viewport: {"district": {"before": N, "after": M}, "quarter": {"before": N, "after": M}}` with smaller visible triangle counts in both; use the same native renderer, resolution and camera. Accompany this with field geometry, route and LOD regression. A targeted public-realm review does not approve old terrain, buildings or people by association.

If scene streaming differs between the two takes, record `controlled_grove` instead, with the matching `town-district` viewpoint, `tree_count: 45`, and distinct `before` and `after` counts for those trees only. Do not report this as a whole-scene, GPU-time, or Android speed increase.
