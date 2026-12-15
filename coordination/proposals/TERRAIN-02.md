# TERRAIN-02 — shared integration dependency

UTC: 2026-12-15 17:26 UTC. Candidate d964731b51d2ebe6df500731193ad194baf840f0 has143 passed native image checks/50 directly reviewed originals; original gameplay and cost remain pending. This source-list dependency is still proposed, not applied by the helper.

The new product file `shaders/terrain_quality_wet.gdshaderinc` must enter the lead-owned `tools/rural_assets.py` SOURCES list alongside the existing rural/coast/projection shader dependencies. Regenerate `assets/rural/manifest.json` from the actual reviewed combined tree, then run its unchanged original `--check` and combined native/render gates. The helper does not edit either shared file or copy a stale manifest. Existing C4 source-list additions remain retained.

Proposed incremental entry after the existing projection include:

```diff
  'shaders/terrain_quality_projection.gdshaderinc',
+ 'shaders/terrain_quality_wet.gdshaderinc',
```

The lead integration source list was directly read at blob `c577caec1aed4a3029f14812c0d9574e8cee4252`: it already contains both terrain shaders and the C4 projection include, so only this new wet include must be added. This is a source-list dependency fragment; reconcile against any later lead revision. Product shader include already resolves the dependency explicitly. No new texture/asset/legal notice is required: all existing images remain unchanged. The original OROM-authored shader helper uses no copied third-party implementation.

No shared atmosphere, sky, water, climate, world-stream, road/height, bridge, save/LAN or performance-control change is proposed by02. Lead owns the independently observed distant fog/atlas mismatch; fixing local wet highlights does not claim that problem solved.
