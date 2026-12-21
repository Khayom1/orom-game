# Ёзғанд • rural medical point entrance

This is the **existing game rural first-aid site**, not the Panj hospital, a new facility, a real clinic directory or an official survey. The two existing exterior plates now say “Бунгоҳи тиббӣ / ЁЗҒАНД”. The five existing indoor plates keep their Tajik meanings and now fit their real plate proportions: ҚАБУЛ, ИНТИЗОРӢ, ҲОҶАТХОНА, ДАСТШӮЯК, ЁРИИ АВВАЛ. No text HUD, gameplay marker, interaction, door route or new health service was added.

The original gate plate was partially behind the **wall**, not simply too low-resolution. A first sharpening pass still left the village subtitle hidden. The revised plate uses exactly the original backing and text quad, below the wall cap and outside the accessible passage. Its front projects about 22 mm. From a reproducible approach camera, the actual original opaque mesh occluded 161 of 377 regularly sampled points on the old plate. The revision exposes 377/377. The larger porch fascia stays on its original physical patch.

A 186×40-texel strip previously served both exterior signs. Rotating its UV address into an unused existing atlas strip gives 368×80 useful texels without changing the 960×960 raster, number of materials, number of draws, or adding a texture. A genuinely unused duplicate label was reclaimed while preserving an edge gutter and individual 16×16 block means for coarse mips. Original diffuse coefficients outside the revised JPEG blocks are retained, not re-encoded. The same window surface and alpha (0.24) remain; it now uses a dielectric response (metalness 0 instead of 0.12 and roughness 0.16 instead of 0.20). There is no newly rendered reflection pass or probe.

## Evidence and limits

- `evidence/geometry.json`: unchanged 6,286 triangles and five draw surfaces, zero new vertices; only 28 vertices of the existing gate trim moved and eight UV addresses changed. 662,232 decoded original diffuse pixels tested byte-identical outside the changed patches and chroma borders. External sign readability and physical sightline are distinct checks.
- `evidence/clinic-fixture.webp` and `native.json`: isolated engine renders of this actual service asset, not the game map or a handset screenshot. At 832×468, 25 visible draws for exterior arrival/porch and 14 in the waiting area in **both** versions, 6,286 submitted triangles. Original 76 shape transforms/sizes and all ten authored anchor transforms are unchanged; accessible ramp, two waiting seats and one consultation room retained.
- Source GLB: 547,608 → 544,476 bytes. The isolated importer’s scene plus two textures: 740,851 → 667,209 bytes. Compression, import and payload sizes are not measurements of installed app size, GPU memory, A35 heat or FPS.
- **Actual stock game:** `evidence/stock-8752.webp` and JSON show the real title → High → Solo entrance, not the isolated fixture. Exact Android-shaped 8752bb6 game PCK, stock 960×540 scale 1 with clean game view and matched street eye height: 472 visible draws and 261,774 visible primitives in **both**. Normal baseline UIDs retained for the two-resource disposable overlay; no UID fallback. Native desktop GLES reported the same two 349,524-byte texture warnings and ObjectDB shutdown notice in both runs. No lifecycle clearance.
- `walk.gd` and `evidence/walk.json`: independent native game-asset capsule traversed gate → ramp → waiting area → gate, 20.112 m, same 11 waypoints, 800/804 grounded physics ticks, in the original and revision. Only initial spawn was assigned; the walk uses normal gravity, velocity and collision. The camera shot is a separate view, not a claim that this test automatically walked a retail phone.
- Desktop native evidence alone cannot assign a GTA-comparison score. This fixes an identifiable civic entrance defect; it does not overhaul the architecture, verify a physical handset or claim real-time scene reflections across the town.

Rebuild from the original baseline GLB in commit 1405cb42 (the tool requires the original layout and rejects an already revised input). Python/Pillow/NumPy, DejaVu Sans and the offline `jpegtran` binary from libjpeg-turbo are authoring prerequisites only. `OROM_JPEGTRAN` may point at an explicit executable. No external game art, SDK, font file or converter is shipped inside the game.

```sh
git show 1405cb42:assets/panj_yozgand/first_aid/first_aid.glb >/tmp/orom-clinic-original.glb
python tools/yozgand_clinic_readability/author.py /tmp/orom-clinic-original.glb /tmp/orom-clinic-revised.glb
python qa/yozgand_clinic_readability/geometry.py /tmp/orom-clinic-original.glb /tmp/orom-clinic-revised.glb
godot --headless --path . --script qa/yozgand_clinic_readability/structure.gd
godot --headless --fixed-fps 60 --path . --script qa/yozgand_clinic_readability/walk.gd
# Stock High, set a fresh XDG_DATA_HOME for each variant, never a player save:
OROM_COMPARE_PROFILE=high OROM_CLINIC_SPOT=arrival OROM_COMPARE_PNG=/tmp/orom-existing-folder/clinic.png godot --path . --resolution 960x540 --fixed-fps 60 --rendering-method gl_compatibility --script qa/yozgand_clinic_readability/stock.gd -- --android-safe-profile
```
