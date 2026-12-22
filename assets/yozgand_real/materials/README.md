# Yozgand material studies

- Rough plaster: [White Plaster Rough 02](https://polyhaven.com/a/white_plaster_rough_02), Rob Tuytel, Poly Haven, CC0.
- Dry earth: [Dry Ground Rocks](https://polyhaven.com/a/dry_ground_rocks), Poly Haven, CC0. Exact input map URLs, byte lengths and SHA-256 are in `source_maps.json`. The game has no network or paid dependency for these materials.
- `bake_yozgand_material_studies.py` accepts the source maps in an explicit offline directory, verifies their pinned digests and creates two original packed shader studies. Red is normalized measured luminance, green/blue are real normal-map components, and alpha combines local AO and roughness. Weathering and pigments are integrated with the existing authored finish; no blend past the original walkable surface or change to collision.
- `bake_yozgand_ground_contacts.py` makes original edge wear/contact masks from the village mesh footprints, existing apron data and paths. Existing OSM-derived source placement retains its own documented attribution. The art mask does not imply legal boundaries, property, or land use.
- `bake_yozgand_leaf_detail.py` creates original branch/foliage cards for the existing poplar, willow and orchard positions. It uses no downloaded leaf images and preserves the shader's fourth solid UV tile.
