# OROM · Orchard & hearth | LR-065 timber

Six visual props, [twelve GLBs, dimensions, hashes and proxy hints](../../../../../../assets/rural/reference_pack_lr053/lr061/timber/inventory.json).
This is the timber half of LR-065, not the whole courtyard collection.
It extends draft #49 at `a930c75f42c7c20c1b5058ff2200afbf2b640af3`
with new files only. No interaction code, placement or shelter is included.

![Six original timber forms in matching near and far views](plate.png)

## Design and provenance

- **Split firewood.** Twenty-nine split pieces lie in staggered courses, with
  irregular cut ends and a dark bark perimeter on the close model. This is
  processed firewood, not a copy of #49's tied pruning bundle.
  [FAO's Bartang Valley account](https://www.fao.org/mountain-partnership/news/newsroom/news-detail/Energy-poverty-in-the-mountains-of-Tajikistan/en)
  describes household fuel use, not a prescription for harvesting timber.
- **Orchard hurdle and gate.** The first has uneven pole heights, open gaps
  and diagonal bindings; the second has a cambered top, braced slats and
  dark hinge straps. [Conder's Muminabad study, p. 120 of the PDF](https://wocat.net/documents/362/Conder2014.pdf#page=120)
  documents a field entrance and a separate orchard boundary.
- **Plank stack and trestle.** Unequal board lengths and air gaps distinguish
  sawn stock from firewood. The trestle has a pale cap and splayed legs.
  [The Sughd workshop notice](https://tajikistan.un.org/en/272703-tender-supply-construction-materials-tools-and%C2%A0goods%C2%A0-carpentry-and-welding%C2%A0workshops)
  establishes carpentry context. The **orchard ladder** is an original
  tripod silhouette for the same fruit-growing setting, not a reconstruction
  of equipment documented on a particular farm.

The references establish context only. Geometry, colors and joinery are
original OROM work by the J2 timber worker, authored in [timber.py](timber.py).
No source imagery, scans, downloaded models, fonts or textures are embedded
in the GLBs. Original art follows the [rural CC0 1.0 dedication](../../../../../../assets/rural/LICENSE.txt)
to the extent applicable; code and references retain their respective terms.
The GLB generator metadata identifies the reused [LR-053 writer](../../build.py).

## Geometry budget

Each model is a single indexed primitive using #49's opaque matte definition,
linear RGBA8 vertex colors, no texture and no UV dependency. Use one LOD per
instance. Matching material parameters do not automatically batch imports.
Both LODs use metres, +Y up and a ground pivot. Proxies are **optional box
hints** at X/Z zero, not solid geometry or implemented collision. The ladder
hint covers open space between legs; do not treat it as a climbable surface.
The gate is a static panel, not a functional door.

| Prop | Triangles, near → far | GLB bytes, near → far | Suggested box X × Y × Z (m) | Minimum mask IoU¹ |
|---|---:|---:|---|---:|
| Split firewood | 1,276 → 348 | 56,932 → 28,568 | 1.23 × 0.48 × 0.42 | .967 |
| Orchard hurdle | 2,076 → 260 | 54,956 → 11,960 | 2.04 × 0.98 × 0.13 | .939 |
| Plank stack | 1,276 → 348 | 70,884 → 22,692 | 1.92 × 0.38 × 0.65 | .993 |
| Courtyard gate | 1,100 → 180 | 54,960 → 12,248 | 1.30 × 1.24 × 0.10 | .977 |
| Orchard ladder | 764 → 132 | 43,188 → 10,012 | 0.69 × 1.79 × 0.72 | .933 |
| Trestle | 548 → 108 | 35,304 → 9,060 | 1.14 × 0.76 × 0.48 | .951 |
| **One of each** | **7,040 → 1,376** | **316,224 → 94,540** | | |

¹ The minimum of four views, rounded to .001. The optional plate test
projects the decoded geometry at 0°, 30°, −38° and 78° azimuth with matched
scale and origin within each pair. It divides occupied pixel intersection by
union, excluding projected shadows and labels. The plate shows 30° only.
This checks silhouettes, not moving transitions, lighting or material fidelity.

## Reproduction

From the repository root, use a fresh output path for the optional PNG:

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/timber
python3 -B "$d/verify.py"
python3 -B "$d/verify.py" --plate /tmp/orom-timber-review.png
```

- The standard-library check uses [the existing independent GLB decoder](../../check.py),
  verifies index coverage, face orientation, paired edges, material parity,
  bounds, contact, proxy extents, LOD dimensions and triangle and byte limits.
  It rebuilds all 12 GLBs and the inventory exactly in temporary storage.
- Local results: CPython 3.12.16, 410,764 combined GLB bytes, 80.5% fewer
  triangles at distance. All 24 mask comparisons passed with NumPy 2.3.5,
  Pillow 13.0.0 and DejaVu fonts. Khronos glTF Validator 2.0.0-dev.3.10
  reported zero errors, warnings and informational findings across the 12
  files using `validateBytes` on each GLB.
- Separate closed pieces can intersect at joints. These checks are not
  a self-intersection analysis or proof of load-bearing construction,
  safe walk clearance, runtime integration, handset frame rate or release.
