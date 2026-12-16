# LR-065 · Harvest and courtyard

[Six prop pairs](../../../../../../assets/rural/reference_pack_lr053/lr061/props/) · [Hashes, bounds and budget](../../../../../../assets/rural/reference_pack_lr053/lr061/props/inventory.json) · [Geometry source](make_props.py) · [Readback](verify_props.py)

Built against PR #49 `a930c75f42c7c20c1b5058ff2200afbf2b640af3`.
These are original static OROM designs. Nothing here places objects, equips a
household, implements use or builds an APK. Use **one** file per instance.
The six pairs complement the existing full fruit crate and tied prunings.

![Actual GLB projections. Near and far share a camera, light and scale within each row.](plate.png)

## Budget

| Prop | Triangles near → far | GLB bytes near → far | Near X × Y × Z, metres | Box hint, metres | Min. mask IoU |
|---|---:|---:|---|---|---:|
| Harvest basket | 1,992 → 232 | 47,092 → 7,848 | .492 × .435 × .379 | .420 × .180 × .320 | .935 |
| Sorting stool | 1,116 → 128 | 55,688 → 8,236 | .382 × .334 × .353 | .340 × .330 × .310 | .955 |
| Clay jar | 2,012 → 292 | 47,908 → 9,460 | .408 × .423 × .348 | .290 × .315 × .290 | .952 |
| Grain sack | 1,456 → 140 | 36,472 → 5,672 | .461 × .656 × .334 | .370 × .500 × .286 | .932 |
| Drying tray | 2,016 → 468 | 80,412 → 29,788 | .538 × .074 × .348 | .510 × .070 × .330 | 1.000 |
| Water pail | 1,456 → 220 | 37,876 → 8,772 | .346 × .303 × .324 | .266 × .292 × .266 | .977 |
| **One each** | **10,048 → 1,480** | **305,448 → 69,776** | | | |

85.3% fewer triangles and 77.2% fewer file bytes at the far tier. Total GLB
storage: 375,224 bytes; excludes import caches, GPU resources and documentation.
One indexed primitive per GLB; all share the parent pack's opaque
`OROM_orchard_matte` definition and linear normalized RGBA8 colors. No textures,
UVs or double-sided materials. Matching material values do not make resources
shared automatically. These file budgets do not measure draw calls or FPS.

+Y up, pivots at the design centre on the ground. Box hints cover the core only;
they deliberately ignore the basket grip, jar ears, pail bail and other parts,
and are **not** fitted collision meshes. A low tray may need no player collision.
Solids intersect at joints and inserts. Check use, placement and clearance in
the target scene before adoption. The stool is not an interactive seat.

## Provenance and design choices

The JARVIS 2 props worker authored all profiles, dimensions, braces, patterns,
colors and fruit placements procedurally for OROM. The original mesh art follows
the [OROM rural artwork terms](../../../../../../assets/rural/LICENSE.txt)
([CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) where applicable).
Code retains the repository's code terms. The sources below are context only:
no scans, images, traced geometry, fonts as files or external textures are
redistributed in the models. Objects are fictional, not replicas of named
artefacts or assertions that any particular household owns them.

* [FAO, Tajikistan apricots](https://www.fao.org/one-country-one-priority-product/fao-regional-knowledge-platform-on-ocop-in-europe-and-central-asia/tajikistan/en)
  supports the orchard and dried-fruit context. The [FAO apricot processing section](https://www.fao.org/4/V5030E/V5030E0y.htm)
  informs the tray of halves. Twenty-four pieces and the slatted tray size are
  art choices. Far geometry preserves each piece but drops the recessed centres.
* [FAO, storage methods, ch. 4](https://www.fao.org/4/i0959e/i0959e00.pdf#page=58)
  documents bag storage. The gathered neck, faded red stripe and offset bulge
  are invented. [UNESCO, pottery, p. 5](https://es.unesco.org/silkroad/sites/default/files/knowledge-bank-article/vol_VI%20silk%20road_art%20of%20the%20northern%20regions%20of%20central%20asia%20BIS.pdf#page=5)
  discusses handmade pottery in Tajikistan. The ear loops, teal stripe and
  proportions are original, not a named regional ceramic style.
* The Museum of English Rural Life's [harvesting objects](https://merl.reading.ac.uk/collections/harvesting-objects/)
  and [domestic objects](https://merl.reading.ac.uk/collections/domestic-and-personal-objects/)
  are general functional analogies for the basket and three-legged stool,
  not sources of Tajik provenance. The pail is a generic original form.
  The basket's weave is embossed, not individual threads. Its grip stands
  upright; the pail's handle rests against its side to distinguish their profiles.

## Reproduce

From an isolated repository checkout with the original LR-053 helper files:

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/props
python3 -B "$d/verify_props.py"
# Optional 4-view comparison and a new PNG. Supply an unused output name.
python3 -B "$d/verify_props.py" --plate /tmp/orom-lr065-inspection.png
```

* CPython 3.12.16 rebuilt all 12 GLBs and the inventory byte-for-byte. The
  [parent decoder](../../check.py) reads the actual buffers, normals, vertex
  colors, face winding and edge closure. Further checks cover signed volume per
  shell, foot counts, 24 tray fruit pieces, bounds, proxy and material parity,
  per-LOD caps, ≤4% axis drift, ≥70% triangle savings per pair and 400 KiB total.
  This is not a self-intersection test or a physics simulation.
* Khronos glTF Validator 2.0.0-dev.3.10 on the twelve files: zero errors,
  warnings and informational findings. No validator dependency is vendored.
* NumPy 2.3.5 and Pillow 13.0.0 with DejaVu fonts: the [parent rasterizer](../../plate.py)
  compares unclipped orthographic masks from four directions at 2× sampling.
  The plate shows the first view. Minimum near/far silhouette intersection
  over union was .932; the tray's matching outer outline hides internal detail
  differences. No engine lighting, in-motion LOD switch or device test is implied.

