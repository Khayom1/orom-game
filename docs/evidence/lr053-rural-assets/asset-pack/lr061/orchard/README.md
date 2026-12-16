# LR-062 · Orchard, lane and riverbank

[Original paired GLBs and inventory](../../../../../../assets/rural/reference_pack_lr053/lr061/orchard/inventory.json)
· [Generator](orchard.py) · [Readback and clearance tests](inspect_orchard.py)

Eight different forms plus two seasonal alternatives. The seasonal files are
**not** counted as extra forms: the spring apple swaps fruiting spurs for
blossoms and a smaller crown; the autumn poplar thins and warms the canopy.
Use one season and one LOD per instance. The LR-061 subfolder identifies the
original work allocation. The parent is [draft #49 at a930c75](https://github.com/Khayom1/orom-game/tree/a930c75f42c7c20c1b5058ff2200afbf2b640af3);
none of that pack's files are replaced.

![Ten mesh pairs, same scale within each row. Software projection of the GLB geometry.](plate.png)

## Measured from the binaries

Metres, +Y up, ground-centred origin. The inventory gives full bounds,
hashes, bytes, vertex counts and suggested trunk boxes. The last column is
the **larger** near/far radial reach over the entire 1.55–2.00 m height
interval, rounded **up** to the next centimetre. It is not a safe distance
for an avatar or camera.

| Form | Near X × Y × Z (m) | Triangles near → far | Worst mask IoU | Reach (m) |
|---|---|---:|---:|---:|
| Young trained apricot | 2.615 × 4.400 × 2.656 | 3,836 → 490 | .847 | 0.09 |
| Courtyard mulberry | 6.994 × 6.807 × 6.565 | 6,594 → 930 | .921 | 0.37 |
| Fruiting apple | 4.843 × 3.707 × 5.043 | 2,488 → 560 | .896 | 2.61 |
| Central-leader pear | 3.515 × 5.426 × 3.152 | 2,094 → 564 | .917 | 1.90 |
| Seven-stem pomegranate | 2.783 × 2.703 × 2.819 | 2,604 → 630 | .900 | 1.54 |
| Forked walnut | 9.244 × 7.726 × 9.764 | 2,124 → 828 | .923 | 0.43 |
| Columnar poplar | 2.731 × 11.337 × 2.798 | 1,762 → 650 | .929 | 0.22 |
| Mature hanging willow | 6.605 × 4.943 × 6.632 | 2,060 → 756 | .892 | 4.12 |
| Apple · blossom | 4.524 × 3.707 × 4.713 | 3,128 → 560 | .900 | 2.50 |
| Poplar · autumn | 2.565 × 11.336 × 2.639 | 1,762 → 650 | .927 | 0.22 |

Eight base forms: 23,562 → 5,408 triangles. Counting **all ten pairs**
for budgeting: 28,452 → 6,618 triangles, 18,602 → 3,999 vertices,
703,244 → 163,252 GLB bytes. Total 866,496 GLB bytes (1 MiB cap).
All use the same opaque rough vertex-colour material definition as #49
via [the existing mesh exporter](../../build.py). One indexed primitive,
16-bit indices, normalized RGBA8, no textures, UVs or alpha cards. Actual
material resource sharing requires integration. These are not GPU or FPS figures.

### Why a separate high fork?

[Review #57](https://github.com/Khayom1/orom-game/pull/57) flagged the original
low apricot's different head-height profiles. Our **new trained apricot**
starts its three scaffolds above the pedestrian band. At Y = 1.80 m its
near/far maximum radii are 0.07479 / 0.07442 m. Across **all heights**
from 0 to 2.15 m the maximum is 0.119 m in both meshes, inside a 0.26 m
square centred at the trunk. The test clips every triangle to the Y slab,
including edge crossings even when no vertex lies inside. This result
applies only to the upright, unscaled trained apricot, not the existing
low tree or the other seven types.

Use the other forms only outside traversed areas pending route tests.
In particular, the willow is a broad, off-centre mature bank tree with
hanging fans, not the young riparian form. Its canopy intrudes into the
head band up to 4.12 m away. Trunk boxes do **not** bound foliage or roots.
Check terrain, seasonal union, player and camera clearance, wind deformation,
middle LOD, shadowing and real hardware before any placement. No scene,
collider, AI, runtime, signing or release change is included.

## Provenance

Original authored geometry and colours, [CC0-1.0 to the extent applicable](../../../../../../assets/rural/LICENSE.txt).
Code keeps the project code licence. No copied meshes, scans, textures,
photos or other third-party artwork. Regional references establish plausible
tree types, **not** the dimensions, training heights, cultivar, specific
season or exact local co-occurrence. Those are visual design choices.

- [Tajikistan plant genetic resources report, p. 18](https://www.fao.org/4/i1500e/Tajikistan.pdf#page=18):
  apricot, apple, pear, pomegranate and walnut. [FAO's Tajikistan profile](https://www.fao.org/one-country-one-priority-product/fao-regional-knowledge-platform-on-ocop-in-europe-and-central-asia/tajikistan/en)
  also documents apricot. [USU Extension](https://extension.usu.edu/yardandgarden/research/apricots-in-the-home-garden/)
  informs the three-arm vase only; the elevated fork is an intentional stylization.
- [UNDP, Khatlon production chains, p. 59](https://www.undp.org/sites/g/files/zskgke326/files/2025-03/final_report_development_of_production_chains_in_khatlon_region_eng.pdf#page=59)
  documents mulberry. [Oregon State University](https://landscapeplants.oregonstate.edu/plants/morus-alba)
  informed the rounded canopy and pendant clusters.
- [World Bank-hosted Tajikistan environmental study, p. 79](https://documents1.worldbank.org/curated/en/099100925173036983/pdf/P181029-25fa3d6e-1cac-471c-867f-ad41ecf1e10b.pdf#page=79):
  poplar and willow in riparian woodlands of southern Tajikistan. The lane
  and bank shapes are fictional, not species-level identifications.

## Reproduce

From the repository root, with the pinned parent helpers available:

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/orchard
python3 -B "$d/inspect_orchard.py"
# Optional, with NumPy, Pillow and DejaVu fonts; choose a fresh destination:
python3 -B "$d/inspect_orchard.py" --plate /tmp/orchard-check.png
```

CPython 3.12.16 reproduced 20/20 GLBs and inventory byte-for-byte. Three
malformed containers/indices were rejected. The checker also tests a triangle
spanning a height plane with no vertex on that plane. The optional renderer
uses NumPy 2.3.5 / Pillow 13.0.0 and the parent software depth rasterizer.
It compares 60 unclipped, same-camera silhouette pairs at 60° yaw intervals,
fixed elevation and 2× supersampling. Each near/far intersection divided by
union must be at least .82; this is **not** a live LOD-switch test.
Khronos glTF Validator 2.0.0-dev.3.10 reported zero errors, warnings or
informational findings across the 20 GLBs.
