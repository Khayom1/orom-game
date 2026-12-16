# OROM · Stone and riverbank forms (LR-064)

[Mesh inventory and scale presets](../../../../../../assets/rural/reference_pack_lr053/lr061/stone/inventory.json)
· [Original geometry source](make_stone.py) · [Inspection](verify_stone.py)

Eight new forms, each a separate near/far GLB pair. The clusters retain all
52 individual solids in each LOD; the far meshes simplify the same shapes
rather than deleting stones. The three scale presets for each form reference
the same geometry and do **not** count as extra models. The pack extends
`a930c75f42c7c20c1b5058ff2200afbf2b640af3` without changing the original wall.

![GLBs, near at left and far at right; a scale bar and four-view minimum overlap are shown per row](plate.png)

## Measured cost and silhouettes

One instance of each at nominal scale. Spans include the below-ground skirt.
The score is the minimum silhouette intersection/union among four projections.

| Form | Near X × Y × Z (m) | Triangles, near → far | GLB bytes, near → far | Min IoU |
|---|---|---:|---:|---:|
| Shoal | 0.763 × 0.130 × 0.352 | 1,160 → 248 | 24,964 → 6,704 | .900 |
| Verge | 1.766 × 0.531 × 0.586 | 1,008 → 168 | 39,792 → 9,528 | .924 |
| Gravel | 0.482 × 0.043 × 0.215 | 1,024 → 320 | 22,532 → 8,444 | .873 |
| Boulder | 1.705 × 0.881 × 1.159 | 480 → 80 | 10,796 → 2,780 | .932 |
| Cleft | 1.201 × 1.315 × 0.819 | 432 → 84 | 17,288 → 4,892 | .915 |
| Ford | 2.166 × 0.122 × 0.630 | 480 → 112 | 20,364 → 6,740 | .910 |
| Cairn | 0.592 × 0.589 × 0.499 | 700 → 210 | 15,416 → 5,608 | .941 |
| Border | 1.628 × 0.240 × 0.805 | 1,008 → 196 | 40,524 → 10,932 | .916 |
| **One of each** | | **6,292 → 1,418** | **191,676 → 55,628** | **.873** |

The far set uses 77.5% fewer triangles and 1,359 rather than 5,170 vertices.
Combined GLB storage: **247,304 bytes** (256 KiB cap, excluding source, JSON
and evidence). These are file and geometry counts, not GPU memory or FPS.

Every GLB has one indexed triangle primitive with unsigned 16-bit indices,
positions and normals in float32 and linear normalized RGBA8 vertex colors.
Each uses the same single-sided opaque `OROM_orchard_matte` definition as
the earlier pack, with no textures or UV dependency. Reuse the same material
resource when instancing; equal definitions are not automatic batching.

## Placement and collision hints

The nominal pivot is at grade, +Y up, in metres. Pick one LOD and one scale.
Apply `scale_variants[name].scale_xyz` once to the mesh **only**. Use that
variant's `boxes` as local, already-scaled sizes and centers under an unscaled
parent. Rotate and translate both together. Do **not** scale the boxes again
or change them when swapping LODs. The nominal `proxy_hint` and
`side_proxy_hints` fields describe those same boxes at 1×, not extras.

| Form | Small / nominal / large | Proposed static collision at 1×, X × Y × Z (m) |
|---|---|---|
| Shoal | 0.75 / 1 / 1.25 | No collider. Set in the bank outside walking lines. |
| Verge | 0.80 / 1 / 1.22 | Three separate cores: 0.36 × 0.13 × 0.26, 0.47 × 0.29 × 0.36, 0.36 × 0.41 × 0.32. Spalls are decorative. |
| Gravel | 0.66 / 1 / 1.30 | No collider. Ground supplies contact; no per-pebble bodies. |
| Boulder | 0.67 / 1 / 1.50 | Central 1.12 × 0.66 × 0.79 core. Keep the overhang out of traffic. |
| Cleft | 0.80 / 1 / 1.27 | Two cores, 0.36 × 0.96 × 0.48 and 0.28 × 0.60 × 0.42. Gap is not a route. |
| Ford | 0.83 / 1 / 1.19 | Four 0.37 × 0.08 × 0.34 supports. No invisible bridge between them. |
| Cairn | 0.70 / 1 / 1.18 | One 0.34 × 0.40 × 0.24 core, not a dynamic stack. |
| Border | 0.76 / 1 / 1.23 | Seven 0.16 × 0.12 × 0.15 cores. Do not block the open center. |

These are authoring hints, not runtime shapes. Core boxes underfit rounded
surfaces. Test foot clearance, slopes, traversal and obstacle avoidance at
the chosen scale before placement. No gameplay crossing is implied by Ford.

## Checks and reproduction

Use the exact earlier [GLB writer](../../build.py), [decoder](../../check.py)
and [software rasterizer](../../plate.py) from the base above. From the repo root:

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/stone
python3 -B "$d/verify_stone.py"
# Optional on an isolated copy: writes plate.png in the evidence folder.
python3 -B "$d/stone_plate.py"
# Optional with the Khronos gltf-validator package already installed:
node "$d/validate_stone.cjs"
```

- CPython 3.12.16 rebuilt all 16 GLBs and the inventory byte-for-byte in
  temporary storage. Independent readback checks indices, winding, normalized
  normals, edge incidence, signed component volume, bounds, material equality,
  budgets, 24 transform presets and ground-aligned proxy boxes in both bounds.
  Nonstacked pieces have disjoint convex XZ footprints. Cairn has coincident
  contact heights with a common interior point on each pair of mating caps.
  These tests do not solve arbitrary self-intersections or contact physics.
- A first shoal failed the .82 overhead mask gate (.783). Expanding the far
  outline compensated for its fewer sides. A projected hull check also exposed
  overlap between two stones; moving the left cobble 3 cm cleared it. The final
  shoal overhead score is .915. All 32 comparisons passed, including the bank
  view shown, near-vertical, front and side. The mask excludes shadows and text.
  NumPy 2.3.5 and Pillow 13.0.0; fixed camera, scale and light for each pair.
- Khronos glTF Validator 2.0.0-dev.3.10 under Node 24.24.0: all 16 GLBs report
  zero errors, warnings and informational findings. No validator is bundled.

## Sources and license

JARVIS 2's stone worker authored these fictional forms and colors from scratch
for OROM. Geometry and colors follow the [project rural art dedication](../../../../../../assets/rural/LICENSE.txt)
(CC0 1.0 to the extent applicable). Code retains the repository code license.
No photos, scan data, models, textures, external code or quotations from the
sources below are included. References are context only; their own terms apply.

- BETS Consulting Services Ltd and Panasia Ltd, [Pyanj River Basin Project,
  October 2019, paragraphs 174–175](https://www.adb.org/sites/default/files/project-documents/47181/47181-002-iee-en.pdf#page=84):
  the Hamadoni gravel banks informed the exposed shoal and gravel drift.
  The other dry-laid forms and stratification are art direction, not a survey
  or assertions about local geology, customs or surviving structures.
- Godot contributors, [4.6 mesh LOD](https://docs.godotengine.org/en/4.6/tutorials/3d/mesh_lod.html)
  and [4.6 visibility ranges](https://docs.godotengine.org/en/4.6/tutorials/3d/visibility_ranges.html),
  consulted 2026-12-16: artist-made pairs require explicit selection, distinct
  from automatically imported simplifications. No import settings are changed.
- Android Developers, [Geometry](https://developer.android.com/games/optimize/geometry),
  updated 2026-02-26: keep 16-bit indices and spend detail on contours. Far
  geometry preserves each component while simplifying the cross-sections.
- Arseny Kapoulkine, [Fine-grained backface culling](https://zeux.io/2023/04/28/triangle-backface-culling/),
  2023-04-28: retain outward winding for single-sided faces. No mesh shader,
  platform-specific speedup or editor, handset or release acceptance is claimed.
