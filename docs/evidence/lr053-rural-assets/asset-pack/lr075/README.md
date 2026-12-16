# Рангҳои Панҷ · LR-075 offline comparison gallery

**Open [index.html](index.html) in a browser from a local copy of this entire
folder.** Keep `gallery.js` and `media/` next to the page. GitHub's file viewer
shows the HTML source; no server, installed game, sign-in or internet is
required to **view** the gallery. No project scene is changed.

Three asset-only studies of a fictional lower-Panj district, inspired by
the [existing regional notes](../../references/README.md). The 1.70 m
staff is a diagram annotation with alternating 10 cm bands. The panels
show **near and far mesh detail at the same camera**, not two distances.
Rendered on the CPU, not captures from a phone or Godot.

| Orchard lane · blossom | Irrigation edge · summer | Working courtyard · wet |
|---|---|---|
| ![Trained blossom beside the fixed low control](media/orchard-apricot_blossom-0-near.webp) | ![Willow beside gravel and an irrigation study](media/bank-channel-1-near.webp) | ![Tea service and watering equipment](media/yard-wet-1-near.webp) |
| [Far](media/orchard-apricot_blossom-0-far.webp) | [Far](media/bank-channel-1-far.webp) | [Far](media/yard-wet-1-far.webp) |

Select **Field studies** to compare five orchard states, one irrigation
setup and two surface conditions at front and oblique angles. The **83 pairs**
tab lets you filter, search or sort by silhouette mismatch or triangle count.
**8 surfaces** shows albedo, +Y tangent normal and roughness for each tile.
The controls use only local files. With JavaScript disabled, view
[the near/far contact sheet](media/pairs.webp), [the map swatches](media/tiles.webp)
or individual `media/{study}-{state}-{0|1}-{near|far}.webp` files.

## Corrections and integration decisions for J1

- **Orchard.** The low-fork fruiting tree is a fixed left-hand control,
  **not** a planting recommendation for simultaneous blossom and fruit.
  A first test at X = −2.68 m put part of its near crown 0.139 m past
  the lane centre. The study now sets stems at X = ±4 m and checks all
  models against a 2 m lane at both tiers. Geometry clipped to Y = 0–2.15 m,
  including crossing triangle edges, leaves at least 0.1807 m outside
  each edge. Use the union of both LODs: the low tree's near radial reach
  is 2.910 m versus 0.119 m for the trained tree and its four seasonal
  alternatives. Hold the low tree away from traffic. Verify the moving
  character, a third-person camera and foliage motion before placement.
- **Irrigation.** This is the *supplementary* riverside willow, not the
  larger orchard bank willow. Its static near reach is 2.205 m in the same
  slab. X = −3 m leaves at least 0.366 m beyond the left edge of a
  1 m reserved centre channel. Keep it away from footpaths. The verge,
  shoal, sedge, reeds, two maize instances and turnout are a visual test;
  the blue strip is illustrative, with no water, grade or flow simulation.
  Check the two-sided maize tassels, new stone profile and pale sedge
  in motion at oblique angles. Do not infer working irrigation.
- **Courtyard.** The first 0.270 m placement left a 4 mm gap under the
  tea service. Measured the table's top at 0.266 m and seated the pot,
  bowls and bread at that height. Both tiers check each footprint against
  a conservative 0.425 m support radius and reject the old gap. Keep food
  raised. Inspect the jar opening and thumb loop, hose and can handle
  during transitions. Wet versus dry changes the lane material only.
  No interactions, friction, dynamic wetness, collision or save data.
- The **lowest six-view overlap** here is 0.7521 for honeysuckle. Review
  honeysuckle and gagea (0.7572) first under wind and camera movement;
  avoid an abrupt close-range switch. These smaller masks use different
  angles and raster rules than prior per-pack checks. Pixel overlap alone
  cannot establish an acceptable transition, authenticity or FPS.

## Measured costs

All selectable meshes, one copy of each form or alternative. This is not a
simultaneous load, a total for the game, or a scene draw-call estimate.

| Scope | Pairs | Vertices, near → far | Triangles, near → far | GLB bytes, near → far |
|---|---:|---:|---:|---:|
| Frozen #64 including #49 | 52 | 81,502 → 18,748 | 96,954 → 21,296 | 2,923,676 → 712,128 |
| LR-071–073 additions | 31 | 48,610 → 14,337 | 61,980 → 15,948 | 1,805,416 → 532,064 |
| **Catalogue** | **83** | **130,112 → 33,085** | **158,934 → 37,244** | **4,729,092 → 1,244,192** |

| Study | Instance triangles, near → far | Distinct GLB bytes, near → far |
|---|---:|---:|
| Orchard · blossom | 11,284 → 2,696 | 480,660 → 79,668 |
| Irrigation | 12,104 → 3,292 | 367,420 → 109,412 |
| Courtyard · either | 18,936 → 2,932 | 537,984 → 107,896 |

Each trial counts repeated instances for geometry and each distinct file
once for bytes. Staff, floor, flat water strip and markers are excluded.
The 128 × 64 atlas is one unique **7,160 B** PNG, embedded in three
near GLBs (**21,480 B already included** above), nowhere in far GLBs.
Its separate source file duplicates that data. LR-074 adds **1,944,766 B**
in 24 unique external PNGs; unique source texture payload including the
atlas = **1,951,926 B**. GPU deduplication is not assumed. LR-066's separate
reference samples are not included. For terrain, the ETC2/EAC three-channel
set model totals 1,398,528 B across eight complete mip chains versus 349,632 B
with only albedo resident. See [surface assumptions](https://github.com/Khayom1/orom-game/blob/84f0351d5660b36647df14403fac173de78c8b2e/docs/evidence/lr053-rural-assets/asset-pack/lr074/README.md).
No hardware import, physical handset, timing, APK, merge or integration claim.

## Exact inputs and reproducibility

This review folder is **docs-only** on #64. Rebuilding the generated media
requires the following separate checkouts or exports, retaining repository
paths. The 192 input SHA-256s, 34 proof SHA-256s, six overlap samples per
pair, positions, cameras, source paths and budgets are in [media/data.js](media/data.js).
The 32 WebP plates and two sprites are lossy previews, not copies of the GLBs.

| Rebuild root | Source commit |
|---|---|
| P64 | [#64](https://github.com/Khayom1/orom-game/pull/64) · [bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c](https://github.com/Khayom1/orom-game/commit/bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c) |
| P71 | [#79](https://github.com/Khayom1/orom-game/pull/79) · [3326a10c2b3ff097ca40914fe65e2530f0be4c43](https://github.com/Khayom1/orom-game/commit/3326a10c2b3ff097ca40914fe65e2530f0be4c43) |
| P72 | [#80](https://github.com/Khayom1/orom-game/pull/80) · [0a66d68c8b4996fe18590a38d97293a530b661fa](https://github.com/Khayom1/orom-game/commit/0a66d68c8b4996fe18590a38d97293a530b661fa) |
| P73 (both subdirectories) | [#82](https://github.com/Khayom1/orom-game/pull/82) · [2f0d20e7989f784fe4de96360f6ca62eda44be57](https://github.com/Khayom1/orom-game/commit/2f0d20e7989f784fe4de96360f6ca62eda44be57) |
| P74 | [#76](https://github.com/Khayom1/orom-game/pull/76) · [84f0351d5660b36647df14403fac173de78c8b2e](https://github.com/Khayom1/orom-game/commit/84f0351d5660b36647df14403fac173de78c8b2e) |

From the folder containing this README, set P64, P71, P72, P73 and P74 to the
five directories above. Rebuilds require Python 3.12.16, NumPy 2.3.5, Pillow
13.0.0 with WebP and SciPy 1.17.0 for the recorded run. Other codec/platform
versions can produce different bytes.

```sh
python3 -B check_gallery.py
# Optional local UI test, requires Playwright plus a working browser executable:
python3 -B check_gallery.py --chromium "$CHROMIUM"
out=$(mktemp -d)
OPENBLAS_NUM_THREADS=1 python3 -B build.py "$out/media" \
  --p64 "$P64" --p71 "$P71" --p72 "$P72" --p73c "$P73" --p73u "$P73" --p74 "$P74"
diff -qr media "$out/media"
```

- Independent rebuild: all **35 media files** byte-identical. Offline
  Chromium 143.0.7499.0, 360 and 1,280 CSS px: all 32 views selected and
  decoded at both sizes, both sprite sheets decoded, group/search/sort
  and empty results checked, no console errors, remote requests or
  horizontal overflow in the tested controls. Independent offline Chromium
  checks also passed at 320 × 640, 390 × 844, 768 × 1,024 and 1,366 × 768.
  This is not a phone playtest.
- GLB checks cover a deliberately limited single-mesh format: index,
  scale, ground plane, normal length, channel and atlas identity checks.
  UV samples are normalized; the three textured models require noncollapsed
  triangle UVs. Only archleaf maize is double-sided. All 163 GLBs
  outside the three near LR-071 alternatives use untextured vertex colors
  and do not need UVs.
- Orthographic CPU rasterization, common directional light, projected ground
  shadows, fixed framing across tiers and states per study and angle.
  Materials are diagnostic approximations, not an engine BRDF. Filled
  240² binary masks check overlap (intersection over union) at six angles,
  498 comparisons. Tile checks compare wrap steps with interior steps,
  not visible seams in imported or compressed textures.
- Original diagnostic artwork follows the [rural art dedication](../../../../../assets/rural/LICENSE.txt)
  to the extent applicable. Code retains the project code license. No
  third-party images, inline external scripts or bundled rendering libraries.
