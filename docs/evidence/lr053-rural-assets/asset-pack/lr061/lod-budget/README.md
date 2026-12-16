# LR-066 · What changes when detail switches?

[Pair-level results and visual differences](report.md) · [All views](views.csv) · [Hashes and costs](costs.csv)

This study compares **56 near/far pairs in 448 matched views**. Five pairs
are the unmodified #49 reference (`a930c75f42c7c20c1b5058ff2200afbf2b640af3`).
The other 51 include 47 vertex-colored pairs and four textured studies.
These are files, not counts of unique species. No GLB or runtime logic is
changed here. The images come directly from these original OROM assets.

## Review findings

- **Big crowns, visible edge movement.** All ten orchard variants and the
  separate riverside willow exceed the illustrative 2 px span test at 40 m.
  The bank willow at 135° has 90.1% mask overlap yet a 31.1 cm p95 changed
  span. That projects to 14.54, 7.27 and 3.64 px at 20, 40 and 80 m.
  Old walnut and courtyard mulberry peak at 7.20 and 6.67 px at 40 m.
  A single hard cut across these trees needs a moving-camera review.
- **Small foliage, larger relative changes.** Honeysuckle, gagea, reedbed,
  sedge and spring patch fall below .80 mask overlap in at least one view.
  Honeysuckle is lowest at .730, though its worst p95 span at 40 m is only
  about 1.05 px. Test close and oblique swaps rather than using mask overlap
  as a distance rule.
- **Tone, not just shape.** The basket, pail and pottery retain at least
  .938 overlap but exceed the RGB review level. The basket peaks at 27.91
  per channel on the 0–255 scale. Compare the interior, rim and highlights
  under actual lighting. No stone or timber pair triggered these three
  review flags.
- **Texture storage.** The four textured studies reuse a single 256 × 256
  PNG and one material definition. All eight GLBs embed that same 22,603-byte
  PNG, so the copies account for 180,824 of 255,984 GLB bytes. Each decoded
  RGBA8 image would take 262,144 bytes without mip levels, or 2,097,152
  bytes for eight independent copies. Neither sharing nor a specific
  runtime texture format is assumed. [Material study](../materials/) owns
  the UV and texture inspection.
- **Geometry only.** Across the 47 new untextured pairs, taking one of each
  changes 85,800 → 19,346 triangles, 62,285 → 16,341 vertices and
  2,312,920 → 627,316 GLB bytes. The four textured studies add 1,904 → 340
  triangles separately. These totals are not scene budgets or benchmarks.

## How to read the evidence

1. Each view uses the two meshes in their original coordinates. One shared
   orthographic camera fits both to 360 samples on their longest projected
   axis in a 384² frame. Azimuth starts on +Z, turning toward +X. The four
   cardinal views use 15° elevation; the four diagonals use 30°. No clipping
   is allowed. The renderer is [the existing #49 software projector](../../plate.py).
2. **Shape:** occupied sample intersection divided by union, excluding
   shadows and labels. Flag if any view is below .80. Corners and interior
   gaps both count. The plate shows the lowest-overlap view per set.
3. **Span:** for each sample occupied by only one LOD, measure the Euclidean
   distance to the nearest occupied sample of the other LOD, in either
   direction. Take the 95th percentile of those changed samples only;
   identical masks score zero. Also report the maximum and changed area.
   This is neither vertical height change nor vertex displacement.
4. **Sensitivity:** convert the orthographic result in metres using
   `540 / tan(30°) / distance` pixels per metre, and its square for area.
   The illustrative camera has 1,080 vertical pixels and a 60° vertical
   field of view. Flag if the p95 estimate exceeds 2 px at 40 m. Distances
   of 20/40/80 m give scale comparisons, **not recommended thresholds**.
   Perspective within a deep object, temporal effects, aliasing at actual
   screen resolution, animation and lighting changes are not simulated.
5. **RGB:** mean absolute difference across the three channels on jointly
   occupied pixels, shaded from the shared light and local normals, with
   equal origin, exposure and scale. Flag if any view exceeds 18/255.
   Textured studies use neutral grey for coverage here; their RGB is omitted,
   not counted as zero. A flag is a local diagnostic, not a release criterion.
6. **Costs:** one row per GLB. The image column is the compressed embedded PNG
   size; the RGBA8 estimate is per row. Deduplicate by image SHA-256 before
   summing distinct texture cost. Material hashes identify sorted JSON
   definitions, not GPU resources. An external authoring copy of the atlas,
   documentation and engine import caches are excluded from GLB totals.

## Reproduce

Run from the repository root with CPython 3.12.16, NumPy 2.3.5, SciPy 1.17.0,
Pillow 13.0.0 and DejaVu fonts. Use a fresh empty output directory.

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr061/lod-budget
out=$(mktemp -d)
python3 -B "$d/evaluate.py" "$out" --workers 2
for file in report.md views.csv costs.csv changes.png; do
  cmp "$out/$file" "$d/$file" || exit 1
done
```

The evaluator checks identity and a known 10 cm translation of a square,
then verifies pairing, inventory hashes, per-pair material continuity and
embedded image identity before comparison. It does not evaluate gameplay,
collision, UV bleeding, device FPS, import settings or release readiness.
