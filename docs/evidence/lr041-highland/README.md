# LR-041 / LR-042 · Highland footway and shepherd shelter

An isolated product slice stacked on [PR #20](https://github.com/Khayom1/orom-game/pull/20).
It keeps the corrected ridge shoulder and opens the seasonal upland beyond the
old boundary. **The whole world is not proven traversable and this is not a release.**

- Old extent: x = −768…768 m, z = −24…2024 m. Candidate adds two ordinary 64 m
  rows, with the same west, east and near edges; z ends at 2152 m.
  The bounding rectangle adds 196,608 m² (+6.25%). This is **envelope area**,
  not square metres of traversable surface.
- The existing ridge road joins a separate 155.462 m surveyed footway. The
  old approach retains its actual heights, prior procedural planting, and
  established gravel roads; only the narrow trail surface changes. The terrain
  beyond z=2024 follows the same landform with a zero-displacement tie-in and
  a small level pasture stop. The new landmark is 92 m beyond the former edge.
- The fictional **Паноҳи чӯпон** has a signed entrance, open approach, sheltered
  bench with two ordinary sit/stand slots, dry stone walls and an empty fodder
  trough. Reuses existing materials and the same resident-landmark streaming.
  No new asset dependencies, simulated animals, sound samples, rigid props,
  mobile presets, camera/radius/culling policy, house or save-schema changes.
- Coverage grows only from 24×32 to 24×34 texels (768→816 bytes in the R8
  image). Existing detail/collision/decoration caps remain unchanged. A
  slightly larger coarse backdrop and additional places to stream are real
  work; no FPS improvement or A35 acceptance is claimed.

## Reproduce the source and normal-input tests

Use Godot 4.6.3 in a disposable imported checkout and a separate synthetic
home directory. Check out the exact prior source in a second disposable
checkout. Use the identical walker on each revision.

```sh
mkdir -p build
git show 10f6bbcbea465be4383da8cf70651940a00d3f6c:game/rural_layout.gd >build/lr042_review_layout.gd
git show 1cefb799ad4b6519b02ead0aded31d546c5cdf31:game/rural_layout.gd >build/old_layout.gd
godot --headless --path . --script res://tools/bake_settlements.gd
godot --headless --path . --script res://qa/highland_layout_test.gd
godot --headless --path . --script res://qa/rural_layout_test.gd
godot --headless --path . --script res://qa/rural_sampling_test.gd
godot --headless --path . --script res://qa/upper_watershed_layout_test.gd -- --base=res://build/old_layout.gd
python3 -B tools/rural_assets.py --check
godot --headless --fixed-fps 24 --path . --script res://qa/highland_walk_test.gd
mkdir -p "$PR20_CHECKOUT/build"
cp qa/highland_walk_test.gd "$PR20_CHECKOUT/build/highland_walk_test.gd"
godot --headless --fixed-fps 24 --path "$PR20_CHECKOUT" --script res://build/highland_walk_test.gd -- --expect-legacy-wall
```

A native test can attest the walked route and usable stop, not all slopes or
performance. Preserve exact signed source16 and run the
[LR-042 independent comparator](https://github.com/Khayom1/orom-game/pull/21)
with **fresh** candidate bakes, the private original ZIP, the pinned apksig
helper and `--require-expansion`. The comparator checks provenance and
connected geometry; it doesn't substitute for walking, render/audio or
physical device acceptance. Integrate after #20 and independently preserved
save recovery, then repeat combined seams, streaming, saves, LAN and
device evidence before promotion. Regenerate combined provenance. Rollback:
omit/revert this isolated product slice, **not** #20's bank repair.

## Design references and provenance

- International Fund for Agricultural Development,
  [Management of Livestock Using Rotational Grazing](https://www.ifad.org/en/w/publications/management-of-livestock-using-rotational-grazing),
  Tajikistan rangeland background, checked 2026-12-16 UTC. This informs a
  plausible *seasonal pasture function*, not a claim that the geometry copies
  a measured Tajik shelter or represents one real site.
- Godot Engine contributors, [StaticBody3D 4.6](https://docs.godotengine.org/en/4.6/classes/class_staticbody3d.html)
  and [3D collision shapes 4.6](https://docs.godotengine.org/en/4.6/tutorials/physics/collision_shapes_3d.html),
  checked 2026-12-16 UTC. Simple aggregated static shapes match the walls,
  timber, roof and furniture without per-stone simulation; detail stays in
  the existing material batching path. All dimensions and meshes added here
  are original procedural work with existing licensed project materials.
