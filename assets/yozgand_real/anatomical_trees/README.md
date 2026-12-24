# Shared real-geometry broadleaf landscape
Source: Rico Cilliers' [Tree Small 02](https://polyhaven.com/a/tree_small_02),
[CC0 1.0](https://polyhaven.com/license). Official source is Burkea africana:
these adaptations evoke the local tall poplar, narrow-leaf willow and broad
orchard silhouettes, not botanical identifications or scans of specific
Tajik trees. Source native LOD1: 626,249 vertices and 495,533 triangles
(94,814 branch, 386,574 leaf, 14,145 trunk). Real, original individual leaf
components and actual source branch mesh topology are retained after
deterministic reduction. Close geometry contains no crossed whole-tree
card, canopy blob, or branch-spray card.

Original public source from the [official API](https://api.polyhaven.com/files/tree_small_02);
1K blend MD5 d602d9e4df77457454ac427fd37d0b53, SHA256
af3fef6da3eb97057d9d4d3c4281c5944696b8d518715deddd8500482d30b1bd.
Leaf alpha/diffuse, bark/trunk and twig diffuse are original images.
The existing CC0-derived bark strip and authentic intermediate spray
bakes are from this same source (tools/foliage_photo/README.md). The 2K
atlas retains all 11 mip levels, stored losslessly and shared.

| Form | Original leaf components | Close triangles | Medium triangles (old) |
|---|---:|---:|---:|
| Tall poplar-like | 7400 | 39197 | 255 (264) |
| Willow-like | 8500 | 43578 | 351 (352) |
| Orchard | 8100 | 41760 | 403 (592) |

The shared landscape bank uses inexpensive same-source medium geometry.
Two cropped orthogonal distant portraits were rendered directly from those
medium meshes: four triangles per tree. All planted poses, land, road,
electric clearances, distance ranges, and the lower-stem-only collision
registry remain. Lower stem center/radius match the inherited contact
core; the bark tapers into measured source upper-trunk anatomy. Upper
branches and leaves are visual only. Wind remains 0.036m max in world space.

At most two actual stems within 6m of the camera (7.5m exit hysteresis)
activate close geometry. Batch registration uses authored CPU transforms
and colors, never reads back GPU transforms. A 12m spatial index queries
only the 3x3 local bins as the camera moves; the corresponding medium
instances are alpha-clipped and original colors restored on departure.
Streamed removal releases registration and immediately hides high art.
No new physics body, global per-stem timer, or screen resolution change.

Native Godot 4.6.3 displayed QA: 104452/104452, including genuine
individual leaf triangles and UVs, actual medium alpha switch/restore,
stream removal, two-stem limit and a 400-tree fixture examining only six
local entries. No APK built; desktop GL Compatibility does not establish
Galaxy A35 FPS or thermal performance.
