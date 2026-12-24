# Orchard and verge close detail
Source: [Poly Haven Tree Small 02](https://polyhaven.com/a/tree_small_02), Rico Cilliers, [CC0](https://polyhaven.com/license). This is a phototextured generic broadleaf reference (not a claim that the mapped Tajik species is Burkea africana). We use native LOD1 branch-spray meshes as transparent actual texture bakes, not the extremely expensive source entire tree. The original geometry source can be obtained without charge from the official endpoint https://api.polyhaven.com/files/tree_small_02 (Blend 1K, MD5 d602d9e4df77457454ac427fd37d0b53). Put required official 1k texture files in its textures/ subdirectory: leaves_diff (2c667193084725e8553062ddbdc73c7d), leaves_alpha (63199ba87a9e8928424bd8c3b8017bd0), trunk diffuse JPEG (a7287a3f4e7f0d4577cb949b245f5b14).

Rebuild at no cost:
1. `blender -b /path/to/tree_small_02_1k.blend -t 5 --python tools/foliage_photo/bake_cards.py -- /path/to/source`
2. `python tools/foliage_photo/compose_atlas.py /path/to/source` (Pillow, NumPy, SciPy).
3. Import the two resulting resources in Godot.

Original texture atlas, tree placements, leaf wind, near/far ranges and collision remain. Authentic photo leaf texture on orchard/shrubs; real bark strip; added fine branch geometry and modeled shrub blossoms only in near shared meshes. No new per-instance material, draw pass, collision, animation process or camera resolution change. Far silhouettes unchanged. Existing original geometry is preserved as a prefix with new details appended. The source tree's millions of triangles are not used in gameplay.

Native verification (Godot 4.6.3, desktop GL Compatibility/llvmpipe):
- Geometry/mipmap/placement baseline prefix audit: 246/246, original array prefix exact; orchard 328→592 triangles, shrub 58→118 triangles with 60 new flower triangles; poplar, willow, sedge and far geometry unchanged. Existing environment suite 1515/1515.
- Matched Solo tree close-up at (3040.95,16.335,5513.7), 1280×720 and 1.0 render scale: 153→153 draws, 81,674→90,182 visible primitives.
- Same Akbar Sharifi street: 272→272 draws, 205,997→211,601 visible primitives.
- Same highway: 230→230 draws, 253,464→255,528 visible primitives. No claim of Android frame rate; no change to screen-resolution configuration.
