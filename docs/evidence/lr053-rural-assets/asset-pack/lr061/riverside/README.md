# Panj: ground cover, crops and riparian planting

**LR-063: 12 plant forms, 4 optional clustered variants.** A narrow bank willow
is additional LR-061 artwork; it counts toward neither LR-062 nor LR-063.
This extension uses [PR #49](https://github.com/Khayom1/orom-game/pull/49) at
`a930c75f42c7c20c1b5058ff2200afbf2b640af3`. No scene or runtime integration.

[Inventory, dimensions and SHA-256](../../../../../../assets/rural/reference_pack_lr053/lr061/riverside/inventory.json)
· [Generator](grow.py) · [Verification](verify.py) · [Plate renderer](compare.py)

## Design and regional references

These are stylized, original meshes, not botanical reconstructions. The habitat
and genus choices below come from regional documents read on 2026-12-16. The
dimensions, color, crown shapes, placement suggestions and plant groupings
are art decisions, not field measurements. No photo, scanned geometry, map,
texture or shader code from a reference was used.

- **Grasses and sedge.** The [Pyanj River Basin updated environmental
  examination, October 2019, §§173–175](https://www.adb.org/sites/default/files/project-documents/47181/47181-002-iee-en.pdf#page=84)
  documents Carex near the gravel bank and Phragmites and Erianthus among
  the tall floodplain plants. Use the low rosettes on stable gravel; keep
  the nine-culm reed clump and pale, open Ravenna tussock by wetter banks.
  The [Tigrovaya Balka nomination, p. 30, Fig. 12](https://whc.unesco.org/document/192674#page=30)
  also documents dense reed margins at a canal. Avoid dense planting on
  bare, actively braided channels.
- **Wildflowers.** The [same examination, §§172–173](https://www.adb.org/sites/default/files/project-documents/47181/47181-002-iee-en.pdf#page=84)
  records Gagea and Papaver in a spring survey on Sayod Hill. Use the yellow
  stars and red cups for a loess patch. The report mentions crown imperial
  in the adjacent mountains; presence on the intake cliffs is uncertain.
  Reserve the pendant orange bells for a suitable upland edge, not a wetland.
- **Cultivation.** [§227](https://www.adb.org/sites/default/files/project-documents/47181/47181-002-iee-en.pdf#page=89)
  describe wheat, maize and cotton farming. Use grain ears, husked maize
  and cotton bolls as separate seasonal field accents. A ripening stalk
  is not evidence that all three crops mature together.
- **Scrub and supplemental tree.** [§175](https://www.adb.org/sites/default/files/project-documents/47181/47181-002-iee-en.pdf#page=84)
  lists Tamarix, Lycium, Lonicera and Salix in lower alluvial vegetation.
  The three shrubs have contrasting silhouettes: upright pink sprays, low
  fruiting twigs and paired pale blooms. The willow has a small, uneven
  six-limb scaffold and drooping tips. It is not a second fruit-tree variant.
- **License.** Original OROM JARVIS 2 artwork. Geometry and authored colors in
  these 34 GLBs follow the [rural art dedication](../../../../../../assets/rural/LICENSE.txt):
  [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) to the extent
  applicable. Generator and verification code retain the project code license.
  Reference documents retain their respective rights. This package is
  independently inventoried; it does not change shared import manifests.

## Geometry budget

One of each of the **12 ground forms**: 16,656 → 4,058 triangles (75.6% fewer).
The four clusters are alternatives, not extra species. They bake slightly
different rotations, spacings and scales into a single indexed primitive:
three sedges, one poppy group with two Gagea groups, 18 wheat culms and a
paired boxthorn/tamarisk stand. Use individual plants on uneven slopes.
The fixed groups cannot conform their individual roots to a heightfield.

| File stem | Triangles, near → far | GLB bytes, near → far | Near X × Y × Z (m) |
|---|---:|---:|---|
| `reedbed` | 1796 → 432 | 41800 → 12828 | 0.934 × 1.645 × 1.006 |
| `sedge` | 792 → 224 | 18320 → 6784 | 0.483 × 0.371 × 0.435 |
| `ravenna` | 1728 → 384 | 39088 → 10408 | 1.210 × 1.850 × 1.330 |
| `poppy` | 624 → 168 | 15128 → 6004 | 0.331 × 0.433 × 0.322 |
| `gagea` | 660 → 172 | 15988 → 6052 | 0.240 × 0.196 × 0.212 |
| `fritillary` | 892 → 242 | 26540 → 10172 | 0.344 × 0.882 × 0.344 |
| `wheat` | 1056 → 288 | 25980 → 8260 | 0.518 × 0.937 × 0.454 |
| `maize` | 764 → 224 | 17776 → 6688 | 1.023 × 1.994 × 0.646 |
| `cotton` | 1108 → 302 | 26504 → 9592 | 0.624 × 1.031 × 0.544 |
| `tamarisk` | 2464 → 578 | 56448 → 16480 | 0.850 × 1.799 × 0.799 |
| `boxthorn` | 2652 → 526 | 60768 → 15828 | 1.062 × 0.915 × 0.993 |
| `honeysuckle` | 2120 → 518 | 48564 → 14948 | 1.036 × 1.229 × 0.884 |
| `sedge_patch` | 2376 → 672 | 52736 → 18140 | 0.955 × 0.408 × 0.679 |
| `spring_patch` | 1944 → 512 | 44824 → 15836 | 0.565 × 0.408 × 0.524 |
| `wheat_row` | 3168 → 864 | 75628 → 22484 | 0.945 × 0.956 × 0.510 |
| `scrub_patch` | 5116 → 1104 | 116044 → 31148 | 1.539 × 1.553 × 1.068 |
| `willow` | 4708 → 1244 | 114192 → 32468 | 3.970 × 5.069 × 3.967 |
| **17 pairs** | **33,968 → 8,454** | **796,328 → 244,120** | |

Including all clusters and willow, the GLBs use **1,040,448 bytes** of a 1 MiB
source budget. Counts exclude documentation, imports, draw calls and device
buffers. Each file uses one opaque `OROM_orchard_matte` PBR definition, indexed
triangles, normalized linear RGBA8 colors, metres, +Y up and a ground pivot.
No texture, UV, billboard, animation channel or runtime LOD selector. Load
only one detail level per instance. A matching material definition does
not automatically mean a shared GPU resource.

[Godot 4.6 mesh LOD](https://docs.godotengine.org/en/4.6/tutorials/3d/mesh_lod.html)
informed hand-authored reductions that preserve the leaf bend and principal
stems. [Godot's 4.6 performance guide](https://docs.godotengine.org/en/4.6/tutorials/performance/optimizing_3d_performance.html)
explains why the mobile path should evaluate nearby MultiMesh groups rather
than assume automatic instancing. These are integration suggestions, not tests.
[Kharlamov, Cantlay and Stepanenko, GPU Gems 3, ch. 4](https://developer.nvidia.com/gpugems/gpugems3/part-i-geometry/chapter-4-next-generation-speedtree-rendering)
discuss silhouette detail and folded leaf lighting. Here solid, keeled forms
replace a shader-based treatment. No desktop geometry shader was ported.

**Placement gate.** Ground plants are decorative. Avoid obscuring paths,
doorways or sightlines, and do not allocate an always-active collider per
blade. Willow is for an exterior water edge, **not** a walk-under shade tree.
The 0.20 × 1.29 × 0.20 m box in the inventory is a trunk hint only. Clipping
all triangles to the 1.55–2.00 m head band yields 2.2054 m near / 2.1349 m
far radial reach. Keep routes outside the canopy plus player clearance.
No collider is installed.

## Reproduce and inspect

Run at repository root with the original PR #49 helpers present:

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/riverside
python3 -B "$d/verify.py"
# Optional: new preview directory; NumPy, Pillow and DejaVu fonts.
python3 -B "$d/compare.py" "$(mktemp -d)"
```

CPython 3.12.16: all 34 GLBs and inventory regenerated byte-for-byte;
three malformed inputs rejected. The original binary decoder checks index
coverage, closed edges, winding, unit normals and embedded arrays. This
package also checks identity, extents within 5%, material parity, origin,
per-file limits and at least 70% triangle reduction for each pair. Local
Khronos glTF Validator 2.0.0-dev.3.10 reported zero errors, warnings and
informational findings across 34 files.

The three plates are orthographic software inspections, not game captures.
Each pair shares pivot, scale and light; rows use different scales. IoU
compares occupied pixels without shadows at 27°, 117°, 207° and 297°
azimuth, eye height ratio 0.30. All 68 comparisons were unclipped and
at least .736 rounded. Retaining a second ridge on long maize leaves
improved the worst development comparison from .626 to .789 at the
248-pixel test height. Gagea and honeysuckle especially need a native
visual switch check. No performance, animation or phone acceptance claim.

![Grass, sedge and flower comparisons](flora.png)
![Field crop and shrub comparisons](field.png)
![Cluster alternatives and supplemental bank willow](groups.png)
