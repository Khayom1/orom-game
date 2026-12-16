# LR-080 · Keep the ground-plant silhouette

Three **optional far meshes** alongside [the frozen #64 source](https://github.com/Khayom1/orom-game/tree/bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c).
Keep the exact #64 near model for each asset. No shared asset is overwritten,
no plants are moved, and nothing in the game switches to these files.

[Mesh inventory and frozen file pins](../../../../../../assets/rural/reference_pack_lr053/lr080/ground-lod/inventory.json)
· [Generator](build_lod.py) · [Readback](verify_lod.py) · [All scores](scores.csv)

![Pinned near, original far and repaired far for all three forms, from the weakest original historical angle](comparison.png)

## What changed

- **Gagea:** the lowest original match of the 17 riverside pairs in the
  historical six-angle check. The former distant mesh put one section in
  each of five curved basal leaves, flattening the bend and losing widths
  where the blades change direction. Three sections now follow those
  shoulders, without widening the original leaf. Closed diamond cross
  sections keep both sides. Three stems and all 18 tepals are unchanged.
- **Honeysuckle:** the #88 gallery flagged a different weak view of this
  bush. The original four-sided far tufts had only one latitude between
  their tips, leaving diamond-shaped gaps next to the rounder near crown.
  Five points and two latitudes retain the upper and lower shoulders
  without enlarging the authored radii or restoring the full near tier.
  Stems and paired flowers are unchanged. Small near-only leaves remain
  near-only.
- **Spring patch:** propagate the Gagea repair to both blossoms in the
  existing spring grouping. Poppy stays exact; no scale, pivot, rotation,
  layout or palette change.

Readback proves the unchanged pieces match the prior far meshes at face,
position, normal and vertex-colour level. The three authored replacements
use the [existing closed-mesh source](../../lr061/riverside/grow.py), opaque
vertex colours, one indexed primitive, no UVs/textures, metres and +Y up.
The original rural art dedication applies ([CC0 1.0](../../../../../../assets/rural/LICENSE.txt)
to the extent applicable). Code retains the repository licence. No new
third-party art. Regional provenance remains in the original riverside
documentation. These are stylized flower and shrub meshes, not new specimens.

## Before and after

| Form | Triangles, pinned near / original far → repaired far | GLB bytes, near / original far → repaired far | Six-view minimum IoU | Dense minimum IoU |
|---|---:|---:|---:|---:|
| Gagea | 660 / 172 → 252 | 15,988 / 6,052 → 7,672 | .72158 → .90291 | .70766 → .90039 |
| Honeysuckle | 2,120 / 518 → 686 | 48,564 / 14,948 → 18,324 | .79312 → .90403 | .70851 → .87899 |
| Spring patch | 1,944 / 512 → 672 | 44,824 / 15,836 → 19,056 | .81592 → .88530 | .80163 → .86565 |
| **One of each** | **4,724 / 1,202 → 1,610** | **109,376 / 36,836 → 45,052** | | |

The repair adds 408 far triangles and 8,216 GLB bytes for one of each,
still saving **65.9%** of triangles and **58.8%** of GLB bytes versus near.
The per-instance triangle counts scale with placement density; these file
sizes are not GPU memory or frame-time measurements. All three repaired
far models are within 5% of their near model in each bounding dimension.

For all 18 historical and 288 dense views, the new far mask overlaps the
unchanged near mask better than the old one. Historical views use 224×224,
12° pitch and azimuths 0°–150° every 30°. Dense views use 480×480, 24
azimuths around the subject and pitches 0°, 12°, 29°, 55°. Framing is fixed
from the old pair before measuring the new mesh; the dense field has a
wider margin. No mask is clipped. [CSV](scores.csv) reports both near pixels
retained and excess far pixels as fractions of the near mask. The average
dense-view excess decreased on Gagea (11.5% → 3.5%) and spring patch
(9.5% → 6.2%) and increases slightly on honeysuckle (0.5% → 1.9%) while
its missing near coverage drops from 21.3% to 7.6%. This separates the
repair from simply adding bulk.

## Reproduce and integrate

From the repository root (CPython 3.12.16; NumPy 2.3.5, Pillow 13.0.0
and DejaVu fonts are needed only for the preview and CSV):

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr080/ground-lod
python3 -B "$d/verify_lod.py"
out=$(mktemp -d)
OPENBLAS_NUM_THREADS=1 python3 -B "$d/verify_lod.py" --views "$out"
cmp "$out/comparison.png" "$d/comparison.png"
cmp "$out/scores.csv" "$d/scores.csv"
```

The verifier checks all six original blobs before use, confirms the
unaffected surfaces, rebuilds three GLBs and inventory byte-for-byte,
and rejects three corrupt inputs. Khronos Validator 2.0.0-dev.3.10
returned zero errors, warnings, info findings or hints for all three.

Keep only one LOD per existing instance. Check oblique mowing-height
views, bloom readability and motion at the actual swap distance.
Measure dense planting on a target phone before rolling the richer far
mesh out to every patch; retain the original far mesh for rollback. No
wind, shader, scene, collision, animation, handheld performance, APK or
production change is included.
