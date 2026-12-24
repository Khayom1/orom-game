# Photographic grass: source and native LODs

The close grass is the actual CC0 artist geometry from [Poly Haven Grass
Medium 01](https://polyhaven.com/a/grass_medium_01), Rico Cilliers (modeling)
and Rob Tuytel (photography), not a hand-waved triangle silhouette. Four
dimensioned variations retain the original vertex normals, leaf geometry
and UVs. All source file digests and author links are documented in
`assets/vegetation_photographic/sources.json`.

- Source geometry: tall_a, tall_c, small_b. Root anchors remain exactly at
  ground level; only render geometry changes. No grass, leaf or branch body.
- Author's two-kilopixel diffuse and alpha maps are combined losslessly;
  the 16-bit alpha is converted to 8-bit coverage. Native ASTC/BPTC imports
  retain mipmaps. A small material uses the real source image and a
  phase-coherent GPU breeze (no CPU plant stepping).
- The full models are 290, 340 or 653 triangles. At medium distance native
  simplified source indices reduce to 126, 96 or 141 triangles. At far
  distance 4 triangles use two orthographic portraits baked from the
  very same model (not unrelated painted boxes). The atlas is 512×1024;
  transparent pixels are unpremultiplied before resampling, and rectangles
  clipped to their source alpha bounds.
- Original route, meadow, positions, spatial batches and visibility ranges
  are preserved. Root collisions are separate. This is not a mobile FPS
  measurement. 1280×720 stock-vs-source native material/LOD views were
  tested at 1.8, 10, 20 and 40 metres; the source variant retained a
  fuller image at distance than deleting individual blades.

Offline rebuild: verify input digests, extract selected glTF accessors
with `extract.py`; set `GRASS_BAKE_JSON` to its local JSON output and run
`godot --headless --script tools/vegetation_photographic/bake_final.gd`.
Portraits are obtained with `bake_portraits.gd` in a native displayed
Godot editor/runtime offline fixture, with `GRASS_OUT` set to a scratch
directory. The shipped portrait atlas and alpha-bound table are retained
as reviewed data. Do not export an Android build in an asset-bake run.
