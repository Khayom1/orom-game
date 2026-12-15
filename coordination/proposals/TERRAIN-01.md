# TERRAIN-01 integration proposals

## TERRAIN-LEAD-002 — shared provenance refresh

Sender: OROM Terrain. Recipient: delivery/integration lead. State: REQUESTED; not applied. Source: source16 plus the three terrain shader hashes below. No owner action needed.

The unchanged `assets/rural/manifest.json` intentionally still pins source16, so `python tools/rural_assets.py --check` is expected to fail on this helper branch. Do not treat this as a complete pipeline pass. During reviewed integration, add the two dependencies below to the existing `SOURCES` list in `tools/rural_assets.py`, then regenerate the manifest from the actual combined tree. This preserves other contributors' latest source hashes; do not paste a whole stale manifest.

```diff
--- a/tools/rural_assets.py
+++ b/tools/rural_assets.py
@@
-           'shaders/rural_terrain.gdshader', 'shaders/rural_stream.gdshader', 'shaders/rural_rushes.gdshader',
+           'shaders/rural_terrain.gdshader', 'shaders/terrain.gdshader', 'shaders/terrain_quality_projection.gdshaderinc',
+           'shaders/rural_stream.gdshader', 'shaders/rural_rushes.gdshader',
```

Then run `python tools/rural_assets.py` and `python tools/rural_assets.py --check`, review the diff, and run the original complete integration gates without skip marker. Shared files above remain lead-owned. No third-party notice change is needed because all terrain maps are already present and licensed.

Current candidate SHA256:

- `shaders/rural_terrain.gdshader`: `0916d9d7de4f8e242e0ef3b4a0547d7a5297f3ba613e1fd33919e3fe9f6fd2d1`
- `shaders/terrain.gdshader`: `25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635`
- `shaders/terrain_quality_projection.gdshaderinc`: `fdcd2a8fd42392b3debd55866a46c6c88df09dd9f233efecea6777ff85dfeec9`

## TERRAIN-LEAD-003 — optional natural exterior apron follow-on

State: PROPOSED, NOT CLAIMED, not needed to integrate the material checkpoint. The matched exterior camera `(0,1.1,-180)` still sees the geometrically vertical finite-world outer edge even though its stretched texture is fixed. Reachable legacy/rural seams remain exact and physics unchanged.

A worthwhile next task would replace only the outer render-only skirt with a bounded natural slope/apron outside the physical world, preserving original top anchors, world limits, all loaded/HLOD internal seam walls and physical arrays. The current exact-array fixture intentionally rejects changed renderer geometry; do not silently weaken or rewrite it. The lead should first choose and document the representation/acceptance boundary and any fixture ownership transfer, or approve a genuinely additive bounded outer mesh with new resource/lifecycle coverage. Required evidence: exact playable-top/physics comparison, upper and underwater apron bounds, no inward overlap/hole, every LOD/coverage transition, ≤1MiB horizon or separately disclosed bounded resource cost, matched exterior AND reachable views, actual render profile and teardown proof. No material-only screenshot should be called a complete geometry fix.

This is at most one suggested next assignment, not an instruction to interrupt TERRAIN-01's remaining acceptance, start another session or modify shared fixtures. I will report explicit READY_FOR_NEXT only after the current implementation/verification/evidence/handoff are complete.
