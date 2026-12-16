# LR-093/094 · Ҳавлиҳои Панҷ / indexed entry kit

Optional **corrected-source** asset combination. This replaces the three
near render files in the [reviewed entrance kit](https://github.com/Khayom1/orom-game/tree/f737c298592d4a77d4ff2b44c18de1a3699f26aa/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1)
with exact indexed reproductions. It also gives the overhead solids their
correct source triangle IDs after the door trim edits. No game code, placement,
navigation, physics settings, paid tools or release changes. Not a native pass.

## Select as one unit per compound

* [Binding](entry-index-v2.json): use the named indexed **near** here OR
  the original [far](../houses) at the recorded Git blob, never both. Keep
  the [original inventory](../houses/inventory.json), lot and existing fixed
  proxies. Use the same rigid, unmirrored transform on every local part.
* Keep **one** corresponding ramp mesh across both tiers. Use one exact
  ten-point convex hull per entry and the explicit inward directions in
  [threshold-contract.json](https://github.com/Khayom1/orom-game/blob/f737c298592d4a77d4ff2b44c18de1a3699f26aa/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1/threshold-contract.json),
  including −X instead of +X for the detached Ду ҳуҷра entry. The ramp
  file paths and entry references resolve at that external kit, not here.
* Append the [new overheads](entry-overhead-v2.json) once. Their
  `first_triangle` is zero-based in the expanded **new near compound**
  primitive; `stock_first_triangle` is historical only. Do not reuse
  [v1](../houses-index-v1) selectors, shapes or indexed files, even for
  far. Keep near available before approach, interaction, occupancy or
  uncertain visibility. No far-only contact and no swapping static shapes.
* Reject any pin mismatch or incomplete pair. To undo indexing only, restore
  the exact reviewed corrected near, whose expanded triangle IDs match the
  new near, **but do not reuse this hash-bound selector**. Restore its own
  approved configuration and native holds. Full rollback removes the entire
  optional combination, including ramps/hulls, direction override and
  overheads, and restores the previous approved pair with all its holds.

## Exact replay and cost

The threshold source already shortened the trim. All savings below compare
against **that corrected source**, not against the older uncorrected art.
Do not add them to the independent v1 savings.

| Near compound | GLB bytes before → after | Vertex rows before → after | Triangles | New start IDs |
| --- | ---: | ---: | ---: | ---: |
| Ҳавлии сафед | 85,172 → 67,912 | 2,958 → 2,115 | 986 | 0 / 12 |
| Ҳавлии боғ | 172,244 → 136,940 | 6,042 → 4,329 | 2,014 | 18 / 36 |
| Ду ҳуҷра, як ҳавлӣ | 174,408 → 139,820 | 6,120 → 4,427 | 2,040 | 19 / 32 |
| Total | 431,824 → 344,672 | 15,120 → 10,871 | 5,040 | 37 / 80 |

Three near GLBs save **87,152 bytes (20.18%)** and **4,249 rows (28.10%)**.
Their binary payload including uint16 indices drops from 423,360 to 334,628
bytes. All 11 primitives, materials, separate gate and leaf objects, winding,
float32 positions and normals, and normalized RGBA8 tints remain identical
in the ordered 15,120-corner expansion. Primitive-local LRU simulations
give 11,076 / 11,000 misses at 16 / 32 slots versus 15,120 before.
These are source counts, **not** GPU or Galaxy A35 results.

The three unchanged stock far files add 139,996 bytes and 1,632 triangles.
Three separate ramp files add 9,504 bytes, 80 triangles and three primitives.
The nine selected GLBs total 581,324 → 494,172 bytes (14.99% less), not
a resident scene estimate. Documentation, evidence and physics are excluded.
Budget 114 retained proxies, 80 extra exact overhead boxes and five new
convex hulls across the three kits. Measure their real cost before placement.

## Compatibility checks

* An independent triangle-to-box separating-axis test includes all mesh
  objects. Five centered 640 mm-wide, 550 mm-deep witness boxes run from
  Y=0.002 to 1.90 m. All five uncorrected nears had 22 or 32 touching
  triangles per doorway. All corrected indexed nears and exact original
  fars have zero. These are static aperture witnesses, not a traversal test.
* All 80 overhead solids match the old closed cuboids one to one, including
  all 36 ordered position/normal/tint records per box. **37** references
  would be stale without rebinding. All four jumping witnesses retain
  support clear of even the projected ramp bounds. The global minimum
  overhead Y is 2.130 m; maximum ramp Y is 0. Static walking headroom here
  is not approval for unrestricted jumping or moving door interactions.
* Native verification must still exercise actual imported collision margins,
  jump and head contacts, slope and seam transitions in both directions,
  moving leaves, player/NPC/camera, site support, and LOD transitions.
  Do not silently suppress jumps, change clearances or treat this as placement
  approval. No APK, runtime or device result is represented here.

## Reproduce

Keep the stock and v1 siblings from [5483668e](https://github.com/Khayom1/orom-game/commit/5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab).
Use a separate checkout of the entrance kit at
[f737c298](https://github.com/Khayom1/orom-game/commit/f737c298592d4a77d4ff2b44c18de1a3699f26aa).
From this directory (Python 3.10+ standard library):

```sh
TH=/path/to/entrance-checkout/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1
python3 -I -B rebind.py --threshold-root "$TH"
# Optional: also verify exact historical player/project source pins.
python3 -I -B rebind.py --threshold-root "$TH" --motion-root /path/to/1cefb799-checkout
# Generate the three GLBs and two documents only into an absent path.
python3 -I -B rebind.py --threshold-root "$TH" --output /tmp/orom-entry-new
# Optional desktop import comparison, merging off, fresh Blender background only.
blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 --python rebind.py -- --threshold-root "$TH" --blender
```

Replays compare every generated file byte for byte and exercise 71 negative
controls for mismatched sources, corner and index changes, stale collision
records, incorrect selections, ramp points, aperture obstruction and wrong
directions. Blender 4.3.2 imported six files with matching object names,
transforms, materials, corner positions and colors; maximum corner-normal
component delta was 5.96 × 10⁻⁸. No third-party art. The original and
derived asset files retain [CC0-1.0](../houses/LICENSE.txt) as in the
[pinned threshold license](https://github.com/Khayom1/orom-game/blob/f737c298592d4a77d4ff2b44c18de1a3699f26aa/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1/LICENSE.txt).
