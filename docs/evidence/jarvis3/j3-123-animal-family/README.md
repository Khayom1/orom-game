# LR-123 C6 · Cattle & Goat

Two original per-part colored models with idle, four-beat walk, feed and drink
poses. Geometry is constructed from inspectable meter-based recipes inside
Godot 4.6.3. The short curved cattle horns, dewlap, long tail and earth-brown
coat differ from the compact goat, upswept horns, short tail and dark coat.

![CPU projection of the actual mesh geometry and four native poses](poses.svg)

The small cattle proportions use the 1.096 m historic Tajik-local withers
reference in [FAO's zebus and zeboids chapter](https://www.fao.org/4/ah759e/ah759e09.htm).
The goat takes cues from the compact and commonly horned local type in
[FAO's coarse-haired goats chapter](https://www.fao.org/4/ah759e/AH759E14.htm);
0.726 m is an authored stylized scale, not a reported local mean. Neither model
claims taxonomic conformance. Mesh, colors and motions are original OROM
contributions. No source imagery, texture, external library or character asset
was copied.

| Visual | Withers | LOD0 | LOD1 |
|---|---:|---:|---:|
| Cattle | 1.100 m | 1,220 triangles | 408 triangles |
| Goat | 0.726 m | 1,148 triangles | 424 triangles |

Both budgets use seven opaque active surfaces, one shared material, zero
textures and no cast shadows in the fixture. Paired front and hind legs
reuse source meshes: ten unique meshes across two LODs per animal, with
seven parts drawn in the selected LOD only. These are geometry/resource
counts, not measured mobile frame time or draw calls in OROM's scene.

## Visual contract for later J2 review

- Construct `animal_visual.gd` and call `configure("cattle")` or
  `configure("goat")` once. Meter scale, Y-up, −Z forward. Only the caller
  owns root motion, local/terrain origin, state authority, visibility range,
  location and LOD choice; pose calls cannot move the root.
- Call `set_visual_lod(0 or 1)` and `pose(name, signed_microseconds)` or
  `blend_pose(from, from_us, to, to_us, weight)`. Invalid requests return
  false without altering a valid pose. The loop periods, node paths, and far
  budgets are in [contract.json](../../../../prototypes/jarvis3/j3-123-animal-family/contract.json).
- `Head/Nose` is a visual attachment marker, not a collider or food/water
  query. Foot-ground stabilization is only on the local Y=0 plane and
  computes the lowest heel/toe corner after rotation. No foot world locks,
  root travel, terrain IK, anatomical deformation, intelligent behavior,
  herd/feeding/placement logic, navmesh, physics or game-save integration is
  provided. The binary and XDG fixtures run in a disposable project.
- Retain the pre-existing [bird/sheep geometry](https://github.com/Khayom1/orom-game/commit/2ef22cd0b9fc7843c207ddf705ee0c94f5574318)
  and [bird/sheep motion](https://github.com/Khayom1/orom-game/commit/264c35647a05261055d39e76447516677fc0a1d7)
  unchanged. Their independent entry point and tests still apply. No producer
  files are copied or modified here. **Remaining new species:** horse, dog,
  cat, chicken. They are not shipped or marked tested.

## Reproduce

From this branch root, with Python 3.11+ and the SHA-256-pinned official
Godot 4.6.3 desktop executable:

```sh
s=j3-123-animal-family
python -B "tests/jarvis3/$s/replay.py" --godot "$GODOT"
python -BO "tests/jarvis3/$s/replay.py" --godot "$GODOT"
python -B "tests/jarvis3/$s/test_receipt.py"
python -BO "tests/jarvis3/$s/test_receipt.py"
```

The runner uses a verified binary and two fresh headless editor/project/probe
process sequences for comparison. It checks 824 native pose samples total,
11,872 projected AABB endpoints inside a 960×620 viewport, reentrant loop
endpoints and signed clock wrap, blending, budget and winding, inactive LOD
visibility, and at least two walk supports. Cattle hoof lifts peak near 69 mm,
goat near 46 mm; the feed and drink muzzle ranges are genuinely separated.
Six distinct mutations are rejected: overlapping LODs, stopped walk,
synchronized swing, sunken feet, missing feed dip and camera crop. Two
unaltered captures reproduce the quantized measurements and 2,428-face SVG.
The sheet was also rasterized via local librsvg/Cairo for visual inspection.
It is a CPU painter diagram, not a GPU screenshot, occlusion/shadow test,
stock world acceptance, Android, A35 or performance evidence.

On a graphical desktop, opening the standalone scene shows both moving
animals: Space cycles pose and L switches the LOD. No GUI or hardware input
was required or tested in the headless evidence.
