# Panj: a street-facing trade sign at two existing commercial frontages

The two existing shops have readable Tajik signs when seen from the front, but those boards become edge-on when walking along the same pavement. The grocery now has a two-sided enamel panel with a **round stamped non**; the pharmacy has its own **mortar and pestle**. They are not duplicate businesses, map pins, floating labels or a new UI. A short bracket is attached at the existing street canopy; the sign bottoms remain at 2.125 m, more than 3.5 m to the side of the accessible two-metre doorway. These are original game designs, not claims about a particular real shop or municipal signage.

The warm grocery, green pharmacy, original front lettering and hours board, interior, glass, staff and public routes remain. No transaction, medicine, opening-time or NPC logic was altered. The small signs use the existing opaque materials and their own vertex colors; the stores retain their unique palettes. Image filtering, resolution, mesh streaming thresholds (33/42 m), lights, colliders, node count, texture count and surface count do not change.

## What was actually checked

- [Two storefronts, same daylight before/after](evidence/merchant-frontages.webp), plus [original-pixel crops from the opposite pavement directions](evidence/both-directions.webp). These are isolated native Godot 4.6.3 shop **fixtures**, not a screenshot of a shipping Android build. No imagery from another game is included.
- 16 matched native captures, 832×468. At both shop types each street/other-side/front view has respectively 6/10/10 visible draws both before and after; at the distant optical view both have 3. Close grocery 20,691 → 20,861 submitted triangles, pharmacy 15,573 → 15,689. Far 618 → 654 and 504 → 536. The distant plate is a coloured cue, **not a claim that someone can read a 7-pixel emblem from across the district**.
- Each original automatic mesh LOD retains its existing vertices/indices, edge lengths and thresholds. There are 3+3 grocery and 2+3 pharmacy optical levels in addition to the main mesh, and the corresponding original shadow levels. A simple closed 12-triangle shadow per shop replaces drawing decorative details into the new silhouette. Godot-native positions, normals/tangents, old colours/UVs, opaque and window material maps and glazed geometry were checked byte-for-byte against the accepted version; original compression envelopes retained.
- 176 independent structural checks. The original two store resource suites passed cold load including mipmaps, and the original player, collision, floor, obstacle and near/far/camera suite passed **130/130** on its matching shopping-street test layout (7,084 stock physics ticks, no airborne ticks, no wall contacts). This is not a new stock-game screenshot or the phone's frame rate.
- Four combined self-contained resources grow **1,771,184 → 1,777,873 bytes (+6,689 bytes)**. No new external files, per-frame code, extra draw surface or extra textures. Rather than discarding specialized shadow meshes or publishing a spurious compression saving, the author preserves all original shadow geometry and adds only the small silhouette. No physical Galaxy A35 FPS or heat claim.

[Verification outputs and exact source/revision hashes](evidence/native.json) · [per-view capture hashes and difference masks](evidence/frames.json). The prior [links-only original Android visual rubric](https://github.com/Khayom1/orom-game/blob/1724d792a435325159af639ffc870d0dfedd33b8/qa/civilian_visual_review/classic-mobile.md) informed distance, legibility and camera controls, not a whole-game parity claim.

## Reproduction

1. Use the four unchanged, self-contained source scenes `assets/storefronts/{grocery,pharmacy}_{near,far}.scn` from base commit `80ef1df2712631eec31e283a66966926c00de37d`. Hash them against `evidence/native.json`. Run the author with Godot **4.6.3**. It is an offline transformer using that native resource layout, not a runtime script.
2. Put originals in `res://qa-original/` and generated scenes in `res://qa-revised/` in a disposable project. Run `native_gate.gd` there. To rerun the stock walk-in suite, place only the generated four scenes at their unchanged asset paths in a disposable checkout, then run the original three tests.
3. Use an isolated native display for `fixture.gd`, with an existing `OROM_CLINIC_OUT` directory (name retained from the capture harness). For documentation run `compare.py <frame-dir> <output-dir>`.

```sh
OROM_COMMERCE_OUT=/absolute/existing/output godot --headless --path . --script tools/panj_shop_wayfinding/author.gd
godot --headless --path . --script qa/panj_shop_wayfinding/native_gate.gd
godot --headless --path . --script qa/grocery_pack_test.gd
godot --headless --path . --script qa/pharmacy_pack_test.gd
godot --headless --fixed-fps 60 --path . --script qa/storefronts_test.gd
```
