# LR-072 · An orchard through the seasons

**12 new states of four existing plants.** Each state is a separate pair of
static meshes. Choose one state and one detail level per instance. The four
plants, not the 12 alternatives, determine the species count.

[GLB inventory, exact bounds and SHA-256](../../../../../assets/rural/reference_pack_lr053/lr072/inventory.json)
· [Generator](seasons.py) · [Readback and visual comparison](verify.py)
· [Frozen #64 source](https://github.com/Khayom1/orom-game/tree/bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c)

## Orchard

The trained apricot retains its three high scaffolds and 12 shoot anchors.
Open rosettes and smaller buds give way to leafy fruiting branches, then
ochre fans with gaps and finally fine bare forks. The apple keeps its low
crooked leader. Its post-picking and winter meshes complement the existing
spring and summer forms without replacing either. Copper leaves and muted
olive greens repeat across the orchard. Pale blossom, yellow fruit and
scarlet flowers remain distinct accents.

![Apricot and apple states in near and far detail](orchard.png)

## Courtyard and field

The young pomegranate has three shoots, not a scaled-down adult. Its adult
alternatives use the seven-stem stool from #64: orange-red bells on green
tips or leafless forks. The fruiting form remains in #64. Maize progresses
from a five-blade plant to a mature crop, with an **optional** stress state
and cut stubble. The stressed plant uses narrow, deeply keeled blades with
brown tips and a shorter stalk. This is an illustration, not a diagnosis or
an inevitable stage. Use #64's healthy mature maize when appropriate.

![Pomegranate age and seasonal forms, maize growth, stress and stubble](field.png)

## Budget and placement

| State | Near → far triangles | Near → far GLB bytes | Near X × Y × Z, m | Worst IoU |
|---|---:|---:|---:|---:|
| `apricot_blossom` | 3,892 → 1,516 | 100,236 → 38,428 | 2.483 × 4.398 × 2.455 | .865 |
| `apricot_fruit` | 4,204 → 1,492 | 99,748 → 39,284 | 2.597 × 4.500 × 2.584 | .912 |
| `apricot_autumn` | 2,784 → 992 | 67,320 → 26,040 | 2.523 × 4.449 × 2.347 | .880 |
| `apricot_dormant` | 2,380 → 868 | 57,896 → 23,448 | 2.434 × 4.472 × 2.367 | .867 |
| `apple_autumn` | 2,668 → 972 | 62,940 → 25,764 | 4.395 × 3.754 × 4.692 | .875 |
| `apple_dormant` | 2,264 → 848 | 53,516 → 23,172 | 4.369 × 3.711 × 4.576 | .878 |
| `pomegranate_juvenile` | 1,500 → 534 | 36,072 → 14,724 | 0.814 × 1.129 × 0.749 | .910 |
| `pomegranate_flowering` | 5,796 → 1,694 | 139,464 → 44,876 | 2.862 × 2.807 × 2.931 | .943 |
| `pomegranate_dormant` | 2,604 → 966 | 61,508 → 26,388 | 2.509 × 2.756 × 2.536 | .886 |
| `maize_juvenile` | 730 → 200 | 16,116 → 5,512 | 0.503 × 0.527 × 0.194 | .860 |
| `maize_stress` | 1,646 → 456 | 35,052 → 11,244 | 0.838 × 1.776 × 0.499 | .825 |
| `maize_stubble` | 558 → 168 | 14,020 → 5,376 | 0.188 × 0.229 × 0.214 | .864 |
| **All 12 pairs** | **31,026 → 10,706** | **743,888 → 284,256** | | |

A complete set at each level uses 19,413 → 7,355 vertices and 65.5% fewer
triangles. All 24 GLBs total **1,028,144 bytes**, below the 1 MiB mesh cap.
Each uses one opaque `OROM_orchard_matte` indexed primitive, linear normalized
RGBA8 vertex colours and 16-bit indices. No textures, UVs or alpha cards.
A matching definition does not guarantee a shared material in the engine.

- Metres, +Y up, ground pivot. Keep the same origin and rotation between
  states. Use the union of seasonal extents including #64 for placement.
  Tree inventory boxes are trunk hints only. Do not give every blade a collider.
- For every upright, unscaled trained apricot here, the greatest distance
  from the stem axis through Y = 0–2.15 m is 0.119 m at both levels.
  This does not apply to the original low-fork apricot or prove safe passage.
  Keep the lower apple and pomegranate canopies away from paths.
- Check thin dormant twigs for shimmer and the angular distant crowns for
  visible switches. Test the rolled maize in oblique views first. Density,
  player and camera clearance, actual wind deformation, transition distances,
  loading cost and frame times require integration. No runtime, crop calendar,
  field placement, game capture, phone or release is part of this pack.

## Sources and rights

Original mesh and colour additions to the reviewed OROM forms. Stem and
scaffold coordinates follow the [orchard generator](../lr061/orchard/orchard.py);
the crop shares its axis and planting origin with [riverside](../lr061/riverside/grow.py).
The [existing exporter](../build.py) provides indexed GLB output. The original
artwork follows the [rural asset dedication](../../../../../assets/rural/LICENSE.txt),
CC0-1.0 to the extent applicable. Code retains the project licence. No
third-party artwork, scans, textures or photos are included.

- [Tajikistan plant genetic resources report, pp. 14 and 18](https://www.fao.org/4/i1500e/Tajikistan.pdf#page=18)
  and the [Pyanj River Basin examination, §227](https://www.adb.org/sites/default/files/project-documents/47181/47181-002-iee-en.pdf#page=89)
  support the regional crop choices.
- [Utah State University](https://extension.usu.edu/treebrowser/catalog/apricot)
  informed the pale deciduous apricot. [University of Georgia](https://extension.uga.edu/publications/files/pdf/C%20997_4.PDF#page=1)
  informed the pomegranate flowers and clustered stems. [University of Minnesota](https://blog-crop-news.extension.umn.edu/2021/06/early-season-drought-effects-on-corn.html)
  describes leaf rolling in stressed maize.
- Geometry, oversized blossom clusters, colour accents and crop stages are
  art direction, not a regional planting timetable, survey or cultivar claim.

## Reproduce from the repository root

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr072
python3 -B "$d/verify.py"
# Optional: NumPy, Pillow, DejaVu fonts; generate comparison plates outside the checkout.
out=$(mktemp -d)
OPENBLAS_NUM_THREADS=1 python3 -B "$d/verify.py" --plates "$out"
cmp "$out/field.png" "$d/field.png"
cmp "$out/orchard.png" "$d/orchard.png"
```

CPython 3.12.16 reproduced 24 GLBs and the inventory byte-for-byte. The
checker verifies the two frozen inventory blob IDs and eight original host
files. It rejects duplicate position sets after normalization for translation,
axis scaling and vertex order, even with new colours. All pairs saved at
least 60% of triangles and matched within 5% on each bounding dimension.
The shared decoder checks winding, closed edges, normals and indices; three
corrupt inputs were rejected. Khronos glTF Validator 2.0.0-dev.3.10 returned
zero errors, warnings, informational findings or hints on the 24 files.

NumPy 2.3.5 and Pillow 13.0.0 produced the plates. The optional check uses
the same orthographic framing and lighting within each pair, with six
azimuths starting at 0.47 radians in 60° steps and eye-height ratio 0.17.
Each comparison uses 2× supersampled foreground masks without shadows.
All 72 were unclipped and exceeded 0.80 intersection over union. Scale
changes between rows; use the rulers, not apparent image heights.
