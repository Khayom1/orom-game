# J2 independent review · rural LOD studies

**Asset checks passed; no gameplay acceptance.** This review covers the files
added on top of [#49 at a930c75](https://github.com/Khayom1/orom-game/tree/a930c75f42c7c20c1b5058ff2200afbf2b640af3).
The five existing pairs stay unchanged and are not counted again. For the
separate eight-view diagnostic, which does include those five, see the
[swap study](../lod-budget/report.md).

| New set | Pairs | Triangles near → far | GLB bytes near → far | Lowest six-view IoU |
|---|---:|---:|---:|---:|
| [Orchard](../orchard/) | 10 | 28,452 → 6,618 | 703,244 → 163,252 | .8451 |
| [Ground cover and bank](../riverside/) | 17 | 33,968 → 8,454 | 796,328 → 244,120 | .7216 |
| [Stone](../stone/) | 8 | 6,292 → 1,418 | 191,676 → 55,628 | .8708 |
| [Timber](../timber/) | 6 | 7,040 → 1,376 | 316,224 → 94,540 | .8994 |
| [Courtyard](../props/) | 6 | 10,048 → 1,480 | 305,448 → 69,776 | .9304 |
| [Atlas studies](../materials/) | 4 | 1,904 → 340 | 148,408 → 107,576 | .8956 |
| **All new pairs** | **51** | **87,704 → 19,686** | **2,461,328 → 734,892** | **.7216** |

These are inventories, not a proposed scene. The first 47 pairs represent
40 core forms (8 trees, 12 ground plants, 8 stone forms, 12 timber and yard
props), two seasonal alternatives, four clusters and a separate bank willow.
The four atlas studies test a single texture on four reusable shapes. They
do not replace the 47 vertex-colored pairs or count toward the core targets.
The GLBs total 3,196,220 bytes including eight copies of the same 22,603-byte
atlas. Standalone PNG, documentation, inventories and engine caches are extra.

## Findings that affect placement

1. **Tree clearance.** Direct triangle slicing of the unmodified low apricot
   confirmed [#57](https://github.com/Khayom1/orom-game/pull/57): radius
   2.560241 m near and .902675 m far at 1.80 m. In the original near mesh
   a hanging fruit extends the envelope; a trunk-only box cannot establish
   clearance. The separate trained apricot measures .074790 / .074420 m at
   1.80 m; maximum radius .119 m across 0–2.15 m at both tiers. This is
   upright static geometry, not a guarantee for slopes, wind or movement.
   The hanging bank willow reaches 4.117278 m from the pivot in the
   1.55–2.00 m band. Keep it away from routes.
2. **Switches.** A preliminary maize model scored .6417 in the least
   favorable of the six views. The revised leaf profile scores .7986. Gagea
   remains relatively sensitive (.7216); inspect close and oblique views.
   For timber, revising the hurdle bindings brought the far/near depth
   ratio from .744 back inside the .82–1.18 extent gate. These are geometry
   diagnostics. They do not establish invisible transitions or a distance
   threshold. Check crown edge movement, thin plants and the basket, jar
   and pail under real lighting before integration.
3. **Material reuse.** The 94 untextured GLBs have the same opaque matte
   definition; the eight UV studies have a second common definition.
   Every proof contains a byte-identical copy of the 256² PNG. UV faces have
   nonzero area and stay inside the assigned core. Eight-pixel extrusion and
   bilinear footprints were checked at 1×, 2×, 4× and 8× aligned reductions;
   no claim about arbitrary filters, automatic GPU sharing or mip policy.
4. **Scale.** Independent checks cover 24 scaled stone presets and both LOD
   bounds. Eighteen nominal core boxes across six forms transform consistently.
   Shoal and gravel are decorative. No physical collision, route or placement
   was created or tested.

## Reproduction

From the repository root in Bash, with Python 3.12.16, NumPy 2.3.5 and Pillow
13.0.0. The optional Node step requires an existing local
`gltf-validator` 2.0.0-dev.3.10 installation. No dependency is vendored.

```bash
set -euo pipefail
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/review
groups=(assets/rural/reference_pack_lr053/lr061/{orchard,riverside,stone,timber,props,materials})
python3 -B "$d/inspect_pairs.py" "${groups[@]}" | cmp - "$d/checks.json"
node "$d/validate.cjs" "${groups[@]}"
```

The [independent reader](inspect_pairs.py) checks the constrained GLB layout,
buffer bounds, finite positions, unit normals, winding, edge balance, triangle
caps, inventory hashes, LOD extents and costs, proxy dimensions, texture
identity, UVs and atlas extrusion. It uses no generator or parent decoder.
It rejects truncated data, wrong magic and a corrupted index in one near
file per group; the atlas also rejects a cross-cell UV, collapsed UV face
and altered embedded image. A separate Khronos pass reported no findings
for 102/102 GLBs. Review also regenerated those 102 models, six inventories
and the atlas byte-for-byte from the package sources; each package documents
its own rebuild command and provenance.

In [checks.json](checks.json), paired arrays list near then far. `sha` uses
SHA-256. `slabs` records the largest radial and absolute-axis extents (m)
of triangles clipped to each Y interval for objects taller than 1.55 m.
`iou` gives six mask overlaps at 0°, 30°, 60°, 90°, 120° and 150° azimuth,
12° elevation. Each pair shares a 212 px fit on a 224² canvas; triangles
are rounded to integer pixel coordinates and unioned without lighting,
depth or backface culling. The worker plates and the separate swap study
use different cameras and rasterizers, so their scores need not match.
No Godot run, Android export, FPS measurement or release is implied.
