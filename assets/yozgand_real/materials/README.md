# Yozgand material studies

- Rough plaster: [White Plaster Rough 02](https://polyhaven.com/a/white_plaster_rough_02), Rob Tuytel, Poly Haven, CC0.
- Dry earth: [Dry Ground Rocks](https://polyhaven.com/a/dry_ground_rocks), Poly Haven, CC0. Exact input map URLs, byte lengths and SHA-256 are in `source_maps.json`. The game has no network or paid dependency for these materials.
- `bake_yozgand_material_studies.py` accepts the source maps in an explicit offline directory, verifies their pinned digests and creates two original packed shader studies. Red is normalized measured luminance, green/blue are real normal-map components, and alpha combines local AO and roughness. Weathering and pigments are integrated with the existing authored finish; no blend past the original walkable surface or change to collision.
- `bake_yozgand_ground_contacts.py` makes original edge wear/contact masks from the village mesh footprints, existing apron data and paths. Existing OSM-derived source placement retains its own documented attribution. The art mask does not imply legal boundaries, property, or land use.
- `bake_yozgand_leaf_detail.py` creates original branch/foliage cards for the existing poplar, willow and orchard positions. It uses no downloaded leaf images and preserves the shader's fourth solid UV tile.

## Paved road and shoulder photographic PBR (Code33)
- [Asphalt 06](https://polyhaven.com/a/asphalt_06) and [Gravel Ground 01](https://polyhaven.com/a/gravel_ground_01), [Poly Haven CC0](https://polyhaven.com/license). These are generic physically scanned surfaces used as game art, not a claim about the actual surveyed pavement in Panj.
- `road_photo_sources.json` pins the original 2K diffuse, OpenGL normal, and roughness map URLs, SHA-256, MD5, byte size and 3 m physical repeat. Reproduce offline with `python tools/bake_road_photo_materials.py <verified-source-directory>`. Both shipped textures remain 2048×2048. The measured luminance (R) and normal XY (GB) are losslessly packed; A is roughness data, not opacity. Asphalt roughness remains original 8 bit; gravel roughness uses 64 scalar levels (maximum error 2/255 to avoid an oversized source blob). All 2K RGB detail is unchanged.
- Texture import requests high-quality BPTC/ASTC GPU blocks, mipmaps, no alpha-border/premultiply or colour conversion. The two assets are shared per resource, not copied per road. The asphalt was actually imported to 5.4 MiB BPTC/ASTC including mip chain. The bounded gravel ASTC import was not completed under current CPU contention; exact full-2K lossless gravel was used for headless material/support validation. No physical Android device benchmark was run.
- The same metric photograph, normal map and roughness are bound to the original batched mapped streets, native Panj arrival, painted highway corridor, and civic tarmac. Existing terrain, roads, widths, junctions, crossings, grades, support collision, rills, footways, authored stone colours, paint and night retroreflection stay in their existing surface meshes/shading. The new data is sampled once per interior material pixel; only the narrow asphalt-gravel blend needs two reads. Explicit anisotropic derivatives and an unresolved-grain fade leave the original large scale weathering visible at distance. No new decals, lights, draw surfaces or renderer resolution settings.

## Sparse pasture scan (post-Code37 review)
- [Sparse Grass](https://polyhaven.com/a/sparse_grass), Amal Kumar, Poly Haven,
  CC0. The physical repeat is 2 m. The checked-in 2048 × 2048 packed texture
  has measured diffuse luminance, GL normal XY and vegetation coverage,
  RGB is losslessly encoded and alpha coverage has 64 levels (at most 2/255 quantization); no alpha-border modification.
- Rebuild with `python tools/bake_sparse_grass_study.py <verified-local-source-directory>`.
  Source URLs/digests are pinned in `sparse_grass_source.json`. Generic ground
  art, not surveyed vegetation in Tajikistan.
- The terrain shader substitutes one of the existing two fine-earth reads
  inside the original vegetated plots, preserves the old material on exposed
  earth, and fades the photo detail when too small to resolve. Subsequent
  existing frontage/footpath masks remain authoritative. No new terrain mesh
  or collider, no render-scale change.
