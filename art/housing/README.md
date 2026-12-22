# OROM fresh Panj: reusable residential exterior typologies

Two original Blender models for placement by a fresh footprint generator. Neither
is a depiction or surveyed reconstruction of a particular building. The one-story
courtyard model has warmer plaster, a low pitched sheet roof and a shaded ayvon.
The two-story street model is an intentionally authored typology variant, not a
claim about the height or appearance of any street façade. Exterior glazing and
doors close every visible opening; no interiors, furniture, GPS placements, weapons,
NPCs, or prior game mesh are included.

Inspirations (context only; no photo textures or pixels used): [field study that
describes Khatlon houses grouped around small courtyards](https://pmc.ncbi.nlm.nih.gov/articles/PMC6209138/);
[UNDP Khatlon roof-catchment project](https://www.sgp.undp.org/spacial-itemid-projects-landing-page/spacial-itemid-project-search-results/spacial-itemid-project-detailpage.html?id=19174&view=projectdetail).

```sh
blender -b -t 3 --python-exit-code 9 --python build_exteriors.py -- --out ./output --render
```

Blender uses metres, Z up, facade toward +Y, local origin centered on the wall
footprint at grade. Metadata distinguishes the nominal rectangular wall footprint
from the full asset AABB which includes eaves, courtyard terrace, porch steps,
small projections, and entry canopy: test the full AABB/pad before placing.
Both meshes use one geometry object and share material families; no material
depends on textures or a renderer-specific shader. GLB exports use glTF Y-up and
are ready for Unreal Interchange axis/scale verification; they are not cooked
Unreal assets. Collision surfaces have not been generated.
