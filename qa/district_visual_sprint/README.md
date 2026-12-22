# Panj: native district art review (High)

[Matched OROM gameplay](evidence/r2-panj.webp) · [per-shot render traces](evidence/r2-native.json).
The board contains **only original OROM gameplay**. Godot 4.6.3, real title → Android High → Solo, real district and resident director, fixed 61° review cameras, native 1280×720 at scale 1.0, software GL (Mesa llvmpipe). Android-shaped resources are pinned to `64e4647`, with the exact fleet before and after; baseline replay SHA-256 `c6af69f7b658fc8375` (prefix). No postprocessing added to the captured frames. Panel images are scaled only for layout; PNGs were measured before layout.

## What changed and why

* Original Panj market fasciae now identify the **live** town on both approaches and inside the gate. The original near and far market models, vendor stock, trim and collisions remain in place. One opaque, mipmapped, non-emissive mesh (three faces / six triangles / one surface, 33,743 bytes) stands on the three actual signboards; this does not create a new public facility. The Panj shelter and guide use the live place name; the original Chashmasor scene retains its own.
* In 45 existing civic trees, the first fine sprays now grow from a fork instead of forming isolated rosettes at an unsupported tip. A curved compound leaf branch replaces the radial stamp; diffuse normals follow the leaf volume rather than a uniformly lit flat card. Each walk-up leaflet has four rib triangles, previously six. Same rooted tree count, placements, bark collision hull, three LODs, frustum logic, shadow policy, material count and atlas dimensions.
* The first far-geometry trial clipped the padded hospital interior by two leaf triangles and was rejected. R2 retains the original far vertex envelope. Final native clearance tests: **270/270** tree/LOD/room intersections clear; **14/14** close/mid/far and camera-culling tests. Near mesh **6,882 → 5,482** triangles (−20.3%); mid **480** and far **172** unchanged. This is not a GPU-time estimate.

## Matched stock views

| View | Visible draw calls before → after | Visible primitive submissions before → after |
|---|---:|---:|
| Market entrance | 136 → 137 | 100,371 → 97,577 |
| School | 168 → 168 | 144,553 → 136,153 |
| Shelter | 105 → 105 | 82,661 → 77,045 |
| Civic plaza | 134 → 135 | 136,363 → 129,369 |

At the **same physical market title strip**, sampled scene-linear luminance contrast (90th and 10th percentiles with 0.05 floor) was 3.97 before; the first light-enamel trial was 3.90 and was rejected; final 4.88. This is a per-shot diagnostic, **not** a user-interface standard or whole-game score.

## External comparison and limits

We reviewed the publisher's [original Android San Andreas screenshots](https://play.google.com/store/apps/details?id=com.rockstargames.gtasa) (not the Definitive Edition) and [Rockstar's 2013 mobile release notes](https://www.rockstargames.com/newswire/article/o349k55252497o/grand-theft-auto-san-andreas-mobile-coming-this-december.html). Practical criteria: separate a moving silhouette from its background, keep civic landmarks legible in shade, preserve distinct near/middle/distant layers. The original Android images and animated gameplay are not equivalent measurement setups; no percentage grade, gameplay parity, sustained Android performance, thermal or multiplayer result is inferred from these stills. No Rockstar images, models, audio or game files are bundled. Panj's exposed civic edge and shaded market stock remain visible limitations that lettering alone cannot fix.

Reproduce: use `capture.gd` with a fresh data home, `OROM_VIEWPOINTS=bazaar,school,shelter,plaza`, `OROM_COMPARE_PROFILE=high`, absolute `OROM_CAPTURE_DIR`, and `-- --android-safe-profile`; run the same engine, pack profile and poses on both revisions. `compare.py BEFORE AFTER OUTPUT` rejects mismatched pose, renderer, profile or resolution. `structure.gd`, `qa/chashmasor_clinical_tree_clearance_test.gd` and `qa/chashmasor_grove_test.gd` are independent structure/clearance tests.
