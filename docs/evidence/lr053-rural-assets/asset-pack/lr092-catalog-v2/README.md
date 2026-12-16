# OROM LR-092 / LR-093 / LR-094 · J2 source intake, revision 2

**Source only. Integration is held.** The complete matched building recipes
have reached static preflight, not placement or gameplay acceptance.
Reproduce the full catalog below before handing a proposed selection to J1.
A successful source comparison is not an export, release or APK permission.

## Offline replay

Use Python 3.10+ with these five reviewed delta files and the eight
unchanged v1 files at [bb500a5f](https://github.com/Khayom1/orom-game/commit/bb500a5ffd037e75d6883c19f6e38558999f7bb0)
in the sibling folder **lr092-catalog-v1**. Override that location with
`--base /path/to/lr092-catalog-v1` if necessary. Inputs must be stationary,
trusted, private snapshots, not a live working copy.

    python3 -IB check_delta.py --git /path/to/prepopulated/repo
    python3 -IB check_delta.py --git /path/to/prepopulated/repo --intake
    python3 -IB check_delta.py --git /path/to/prepopulated/repo --integration
    python3 -IB check_delta.py --git /path/to/prepopulated/repo --print-catalog
    python3 -B test_delta.py --git /path/to/prepopulated/repo

Alternatively use `--bundle DIRECTORY` instead of `--git PATH`. Supply the exact
v1 input union (including its three historical motion references) plus
the package files in [delta.lock.json](delta.lock.json), without unrelated
files, symlinks or executable files. The eight v1 verifier/metadata files
live separately, not in the union. In both revisions Git mode 100644 means
non-executable regular files. A private 0600 bundle file is valid.
Git mode reads local blobs by ID; unrelated Git objects are not inputs.
No network, game checkout, build or workflow is invoked. The delta checks
all eight v1 files before loading the pinned v1 checker. No code from
the asset union is executed. Tests use disposable copies.

Default exit 0 verifies identity and evidence only. Missing, modified,
unreviewed or malformed inputs fail with exit 1. The building-source
`--intake` check returns 0 for these exact assets only; a source hold
would return 2. The broader `--integration` check **returns 2** even
with intact inputs because six acceptance holds remain. Use
`--compare PLAN.json` with the **full** compiled JSON emitted by
`--print-catalog`. A partial delta, the older catalog, hidden duplicate keys,
unsupported combinations and fabricated placement, native or APK claims
are refused. [delta.json](delta.json) records only changed fields and
the digest of the complete result; do not merge its fields manually.

## Selection and boundaries

* All 453 v1 inputs are reverified before expanding to 497 inputs
  (22,253,972 bytes). The 44 additions are 6 school route files at
  8c710e18, 16 stock-index files at 5483668e, 13 threshold files at
  f737c298 and 9 composed-kit files at e8ee2e0b. Exact parents, trees, paths, modes, Git blob IDs, byte lengths
  and SHA-256 digests are locked. The v1 legacy placement holds, entrance
  geometry, shop and office corrections and fixed clinic pin carry forward.
* The school keeps its original two visual tiers and **replaces** its
  23-proxy contract once. Only the four desk-bank Z extents change.
  A 13-segment source sweep starts at +4.03 m, with at least 320 mm
  margin against modeled near geometry and 300 mm against proxies. It
  does not prove the +4.35 m external terrain join. Keep near on approach,
  occupancy, visibility or uncertainty; defer if unavailable. Preserve
  the parked leaves. The original 1.58 m square alone is not swept proof.
* All six old indexed GLBs are retained solely as comparison evidence.
  Their expanded 20,304 corners match **stock**, including its entrance
  defects. Their 80 overhead box references are stock-only. Never install
  that set with a corrected shell or count its storage savings as runtime.
* The threshold derivative crops 15 plinth solids and covers five entries
  using five ten-point hulls and three shared visual ramp meshes. Preserve
  stock support at the 70 mm change in level. Detached Ду ҳуҷра inward
  is −X. Its stock direction is not a fallback. The entrance-only bundle is retained
  as evidence, not a second runtime option.
* Per compound choose only the new **corrected indexed near** at e8ee2e0b
  or the original **unindexed far** at ec2a1e2b. Use one rigid transform,
  with one ramp mesh across both tiers from f737c298. Retain 114 stock
  boxes, plus five persistent entry hulls and 80 newly bound overhead
  solids across all three kits. The checker compares the entire ordered
  corrected stream with the new expansion and verifies every overhead
  packet byte for byte; 37 start IDs changed (19 Ду ҳуҷра, 18 Ҳавлии боғ).
  Do not reuse any stock selector, even if some numbers coincide.
  Keep near available for approach, occupancy, visibility, interaction or
  uncertainty. Defer a site if unavailable; never enable blocked stock art.
* Catalog totals are 20,558/5,688 near/far shell triangles, excluding the
  two separate shop door leaves and 80 persistent ramp triangles. They
  are not runtime draw calls, frame time, memory or physical A35 results.
* Historical profile aliases identify the exact bytes in three project
  trees: shops use one player, school and visitor office share the other,
  and project.godot bytes coincide across them. Never combine historical
  inputs as candidate code. Repeat all jumps, routes, LOD, camera, terrain,
  navigation, occupancy and performance checks on one exact J1 revision.
  No device, gameplay, release, build, APK or site authorization is implied.

## Storage and acceptance

Relative to the **corrected**, unindexed near meshes, vertex records drop
from 15,120 to 10,871 and raw near GLB bytes from 431,824 to 344,672.
The nine selected house GLBs (near, far and ramps) total 494,172 bytes.
These are **not archive savings**. Independent raw per-file DEFLATE
(level 6, Python zlib runtime 1.4, wbits = −15, fresh compressor per file)
grew from 33,598 to 54,837 bytes for the three near files. The actual
imported assets, package, transient memory, frame pacing and device load
remain unmeasured. Compare on a single J1 candidate before adopting
this optional source combination. Do not stack the two indexing estimates.

The 29-test suite covers both bundle and Git input modes. It includes a
deliberately stale triangle selector whose dependent hashes are recomputed
in memory: the geometry comparison still rejects it. All native/device,
legacy siting, external school join, packaging and release holds remain.
Full compiled catalog SHA-256:
`88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45`.
