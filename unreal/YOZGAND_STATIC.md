# Ёзғанд | Static Code33 environment

Optional addition to the Panj Unreal preview. It runs the native Code33 builders against the
existing source assets; it does not launch the gameplay scene, create a new village, or transfer
unrelated gameplay. Keep these scripts beside `panj_axes.py` and `prepare_editor_assets.py`.

**Reproduce**

1. Use the original Godot checkout (source commit tested: `ecd3b5b77759b6e6fd1507ccdd61026b569c1338`) with its imported dependencies. Create an empty raw output folder.
2. `godot --headless --path "$GODOT_PROJECT" --script "$UE_PROJECT/export_yozgand.gd" -- "$RAW"` (4.6.3-stable tested). This exports exactly four authored civic scenes (mosque, school, shop and clinic), local street/field mesh, and six graded terrain chunks. It does not export NPCs, clothes, motor vehicles, Dehbaland, houses or gameplay.
3. `python "$UE_PROJECT/yozgand_static.py" "$RAW" "$STAGE/yozgand"` (Python with Pillow). Reads every GLB; validates its textures, topology counts, material geometry digest, static-only manifest and actor placement. Never stages the source mobile game.
4. In `build_panj.py` after `new_level` and the `mesh` helper exist, before saving: `from yozgand_static import assemble; assemble(stage/'yozgand', import_mesh, mesh)`. This uses the same calibrated glTF axis transformation as the Panj civic actors. Editor placement subtracts the **native smoothed Panj endpoint**, not raw lat/long or an invented offset. Do not call this in a generic map with a different origin. Terrain tiles are immutable collision geometry; local streets overlay them with no duplicate gameplay collider. Exact Unreal import/cook/runtime and device framerate must be tested separately.

Native source reports 15 mapped roads, eight authored civic access footpaths (23 in native builder, 4.819 km total), 3 fields, 4 landmarks, 75,627 exported triangles (11 meshes). Only the allowlisted civic buildings are included; background roofs, gardens, interiors as gameplay and the connecting highway are **not** implemented by this slice. Terrain uses a portable base material with its original broad-colour texture; streets transfer their actual mesh and opaque vertex colours. These are not full parity with the original native procedural shaders. The six rectangular terrain tiles carry the village streets, not a legal boundary or a surveyed municipality.

**Source credit and caveats**
- Roads and field boundaries © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. The original separable OSM-derived road/field keys are in `game/yozgand/yozgand.json` in the Code33 source tree. The four civic landmarks use OROM's game art, not aerial photographs or real private residences. The mosque and school positions are approximations; shop and clinic positions are fiction.
- Produced using Copernicus WorldDEM-30 © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018 provided under COPERNICUS by the European Union and ESA; all rights reserved. Contains modified Copernicus Sentinel data (2026). Detailed source acquisition dates, links and broad-scale accuracy limitations in `assets/panj_yozgand_real/terrain/SOURCES.md` and `game/yozgand/SOURCES.md` of Code33. Carry these acknowledgments into distribution and credits.
