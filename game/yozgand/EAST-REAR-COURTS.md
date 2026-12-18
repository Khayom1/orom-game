# Eastern Yozgand / rear and side courtyards

Baseline is GitHub commit 003fa1769e01efaee5df92990df34118d0832371. Source `assets/yozgand_real/exterior_kit.gd` baseline Git object f50172b4725331de5f9a3104370ad9a9a9cfa881. The only runtime change is an isolated patch to that file. The exact route corridor script, vehicle clearance data, visit and household placement source objects were checked against the published commit.

Scope: 7 existing game envelopes in the eastern neighbourhood around x/z 321–406 and −143..−75: five selected dwelling envelopes and two auxiliary envelopes, matched to designated sides/rears and four existing adobe/masonry frontage segments (the six existing rail segments stay unchanged). Existing gate approaches informed orientation. No new lot, source outline, known real resident or business, authored interior, or civic facility is invented.

### Architectural choices

- A few walled work yards get one shallow overhang above a pair of secured cabinets; brackets attach to the existing wall. Corrugation, painted metal fascia, and closed timber panels reuse existing texture/material tags.
- Three narrow side/rear bays use braced shelving below the windows rather than randomly scattered decorations. Long aligned windows and blank loft frontage remain different from the publicly facing façade.
- Utility silhouettes get small projecting rain hoods and opaque slats, with no modelled interior. Weathered lime below existing coping adds depth on boundaries.
- Early art was rejected because one visual access door was partly obscured despite physics being unchanged. The art was moved to the closed side first and any entry-facing motif is rejected by an explicit runtime guard. All projects in this review are game art, not certified conditions at real homes.

No extra materials, imported textures, dynamic actors, ground fixtures, collision bodies, footing, or route alterations. All work is grouped with the original near-detail shell blocks. The 20 house interiors and separate household content were not changed. This pass and the west/south passes together touch a small named subset of the 279 closed envelopes; the overall acceptance target of 90+ is not asserted.

### QA
```sh
godot --headless --path . --script res://qa/yozgand_all_sides_frontage_test.gd
godot --headless --path . --script res://qa/yozgand_shell_collision_hash.gd
```
Native playable Yozgand scene is sampled through identical 768×480 fixed cameras in Godot 4.6.3 Forward Mobile (software desktop Vulkan/llvmpipe, not Android phone). Camera positions remain independent of resident occupancy, navigation, or any real parcel claims.

### Verified final results
- 145/145 existing wall rays and 40/40 home/road approach-support tests pass, 20 authored homes unchanged. All 127 collision batches match the baseline SHA-256 `36cc9e1bced8f068b4dce575d1ad145f83124a11843da571098a89f579c958db`. 16,519 collision triangles and 21,443 base render triangles unchanged.
- Near-only render triangles: 131,658 → 132,370 (+712). Exterior mesh vertices +1,424, and 249 surfaces unchanged. The actual camera comparison adds 542 / 492 / 354 visible primitives; visible draws remain 40 / 32 / 33. These are workload metrics, not hardware FPS.
- Raw matched engine captures: `evidence/release-before/` and `evidence/release-after/`. Tajik-labeled A/B sheet: `evidence/orom-yozgand-east-yard-ab.jpg`. Lab appearance still simplified; no region-level acceptance is implied.
