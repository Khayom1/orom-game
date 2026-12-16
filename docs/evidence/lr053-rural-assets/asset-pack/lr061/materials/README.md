# LR-066 · Field atlas 01

[Atlas and eight proofs](../../../../../../assets/rural/reference_pack_lr053/lr061/materials/) · [Inventory](../../../../../../assets/rural/reference_pack_lr053/lr061/materials/inventory.json) · [Source](make_atlas.py) · [Readback](verify_atlas.py)

A reusable surface study for PR #49 at `a930c75f42c7c20c1b5058ff2200afbf2b640af3`.
Four original surface treatments use one opaque PBR definition. Near and far
examples show the same texels on distinct geometry. The standalone examples
do **not** modify or silently retexture existing vertex-colored packs. They
are material proofs, not extra tree, vegetation, stone or prop counts.

![Core texels and matched software projections of the actual near and far GLBs](plate.png)

## Reuse contract

[atlas.png](../../../../../../assets/rural/reference_pack_lr053/lr061/materials/atlas.png)
is an opaque 256 × 256 RGB8 sRGB base-color image. No normal map, opacity,
emissive map or external image fetch is needed. The reference material
`OROM_field_atlas_01` sets metallic to 0 and roughness to .94, with a
single bilinear clamped sampler, no mip filter and no vertex-color multiplier.

| Cell origin (px) | Core inclusive (x, y) | Original pattern | Candidate uses |
|---|---|---|---|
| (0, 0) | 8–119, 8–119 | Warm stone, narrow mineral vein and speckles | Gravel or cut blocks |
| (128, 0) | 136–247, 8–119 | Brown grain wrapping around a knot | Plank, gate or orchard support; grain along U |
| (0, 128) | 8–119, 136–247 | Olive blade, midrib and diagonal veins | Broad leaves, including orchard foliage; tip at V=0 |
| (128, 128) | 136–247, 136–247 | Over-under weave with rust and teal bands | Baskets and bound storage props |

Origin is top left. For each axis, map local coordinates in [0,1] with
`(cell_origin_px + 8.5 + 111 * local_coordinate) / 256`. Split seams in the
mesh rather than crossing tile boundaries. The eight-pixel gutters on all sides
copy the nearest core texel, including corners. Texture coordinates can repeat
**within** one cell for separate faces, mirrored blade sides and cap islands;
these are not unique lightmap charts. No zero-area UV faces are allowed.
This is a small palette, not a full UV unwrap of every existing asset.

The checker bounds each bilinear footprint at 1:1, 2:1, 4:1 and 8:1 scale for
aligned box downsampling. The GLBs themselves request level-zero filtering.
Check import overrides before integration: coarser mip levels, anisotropic
filtering or different kernels can mix tiles. For high minification, use
per-cell mip preparation and a verified clamp, or dedicated textures; do
not assume this proof guarantees shimmer-free motion.

## Measured budgets and comparison

| Study | Near dimensions X × Y × Z (m) | Triangles N → F | Geometry bytes N → F | GLB bytes N → F | Min IoU | Max color error |
|---|---|---:|---:|---:|---:|---:|
| River stone | .647 × .176 × .440 | 288 → 48 | 8,128 → 1,728 | 32,124 → 25,696 | .884 | .045 |
| Cut timber | .860 × .084 × .208 | 144 → 16 | 6,048 → 928 | 29,988 → 24,856 | .904 | .035 |
| Leaf fan | .373 × .405 × .423 | 720 → 160 | 18,720 → 5,120 | 42,732 → 29,124 | .884 | .047 |
| Woven tub | .418 × .285 × .418 | 752 → 116 | 19,616 → 3,960 | 43,564 → 27,900 | .949 | .054 |
| **One of each** | | **1,904 → 340** | **52,512 → 11,736** | **148,408 → 107,576** | | |

* The far set uses **82.1% fewer triangles** and **77.7% fewer geometry bytes**.
  A vertex is 32 bytes (float position, normal, UV); a triangle uses three
  uint16 indices. File bytes fall only **27.5%** because each portable GLB
  embeds the same 22,603-byte PNG. Eight copies total 180,824 bytes inside
  255,984 GLB bytes. Including the standalone PNG gives 278,587 bytes before
  documentation, inventory or import caches.
* One decoded level-zero RGBA8 atlas would need 262,144 bytes. Four independent
  copies would need 1,048,576 bytes for one tier; eight would need 2,097,152.
  Deduplicate by image hash and use a single shared material at integration.
  Equal filenames or material values do not establish resource sharing.
* One primitive per GLB, four primitives for one of each at either tier.
  Budget four submissions for one opaque pass without batching; shadow passes,
  instancing and scheduling are not measured. No FPS, engine integration,
  collision proxy, gameplay or handset claim is made.
* The [software proof](atlas_plate.py) decodes sRGB to linear before bilinear
  filtering and applies matched diffuse illumination. Each pair is compared
  under four common views. IoU is silhouette intersection divided by union;
  color error is mean absolute RGB-channel difference on shared foreground
  pixels, normalized by 255, then maximized across views. These quantify
  potential switch differences, not animated transitions or physical materials.

## Reproduction and checks

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/materials
python3 -B "$d/verify_atlas.py"
# Optional plate generation, choose a new path.
python3 -B "$d/verify_atlas.py" --plate /tmp/orom-field-atlas-proof.png
```

CPython 3.12.16 rebuilt all 8 GLBs, PNG and inventory byte-for-byte. The
stdlib checker verifies actual geometry and UV areas, winding and closure,
finite attributes, core boundaries, all gutters, embedded image equality,
grounded bounds, per-tier geometry and file limits and the common material.
It rejected three in-memory mutations: cross-cell UV, collapsed UV triangle,
and damaged embedded image. The optional plate uses NumPy 2.3.5, Pillow
13.0.0 and DejaVu fonts. Khronos glTF Validator 2.0.0-dev.3.10 reported
zero errors, warnings or informational findings across all eight GLBs.

## Provenance

The JARVIS 2 props/materials worker authored all four reference shapes,
grains, veins, weave and palette formulas in [make_atlas.py](make_atlas.py).
No photographs, external texture samples, downloaded models or brand assets
are embedded. These are stylized studies, not identified local artifacts,
botanical species or claims about geology. For project context see
[the original pack references](../../../references/README.md) and
[the harvest prop notes](../props/README.md). The original geometry and
image follow [OROM rural art terms](../../../../../../assets/rural/LICENSE.txt)
([CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) where applicable).
The code retains the repository's code terms.

