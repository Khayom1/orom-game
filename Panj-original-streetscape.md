# Independent Panj: original street artwork

Only the mapped street centerlines and building footprints constrain the artwork.
No aerial image, façade scan, survey of yards, shopfront replica, or surveyed
plant location is included. Original elevation remains terrain reference data.
There are no NPCs, extra vehicles or building interiors in this revision.

The revision combines three separately checked Blender layers:

- Three mapped road corridors receive original verge vegetation, opaque blade,
  scrub, gravel and branch geometry. Placement leaves the driving and walking
  bands clear and rejects projected overlap with the authored courtyards.
- Six selected mapped buildings anchor separately designed open courtyard
  entries, fired brick, dressed stone, posts, gates and paver/drive surfaces.
  The exact material patterns and yards are original and could differ from reality.
- Both original wall color families receive packed 512 px mineral albedo, normal
  and roughness maps. Four non-emissive dielectric glazing finishes reflect the
  environment without inventing building interiors. Source checks prove the two
  material-pass GLBs keep every position, normal, UV and index stream exactly.

## Blender build

1. Generate the base layers and `panj-stage.json` as documented in [Rudaki-111m.md](Rudaki-111m.md).
2. Run `tools/restyle_panj_materials.py` against base `Panj-Independent.blend`.
3. Separately run `tools/rudaki_courtyards.py` with `panj-stage.json` and an output directory.
4. Use `tools/assemble_panj_detail.py` with the restyled scene and the courtyard layer.
5. Run `tools/panj_vegetation.py` against that composed scene with
   `--protect-collection 'Rudaki original private frontage design' --foreground-patches`.
6. Run `tools/assemble_panj_detail.py` again with both additive collections.
   `--layer` takes five ordered values: asset stem, collection name, source
   blend, source GLB and SHA-bearing QA JSON. Court asset stem is
   `Panj_Rudaki_Courtyards`, collection `Rudaki original private frontage design`;
   vegetation is `Panj_Vegetation`, collection `Panj_Vegetation_Design`.

Sample QA: `tools/verify_panj_material_layers.py OLD_EXPORT NEW_MATERIAL_EXPORT`.
For actual Blender mesh checks, use `tools/verify_rudaki_road.py` and
`tools/render_rudaki_1400.py` against the final combined scene.

The Unreal editor importer accepts the two new generated GLBs, checks file hashes,
and stages a local Rudaki reflection capture based on imported pole geometry.
Bake and verify it in Unreal Engine 5.8; no Unreal runtime frame, packaged APK,
device performance, or settings change was verified here. Android configuration
continues to request native 100% resolution. No dedicated optimization pass yet.

## Open the exact reviewed art

The smaller `geo/Panj-Independent.blend` remains the earlier street foundation.
To open the checked combined scene from this commit, run
`python3 tools/reassemble_panj_detail_blend.py Panj-Independent-Detail.blend`
from the repository root and open the resulting file in Blender. The two
binary parts are exact components of one Blender file; no source or map input is
downloaded by this command. The independent ready-to-use courtyard and
vegetation GLBs are in `geo/detail/`.

## Optional Unreal grass motion

The static scene remains a valid inspection baseline. The verified optional
masked GLB is `geo/detail/wind/Panj_Vegetation.glb`. It adds
`TEXCOORD_1.x` weights without moving any vertex or changing any material.
The C++ director samples the locally controlled walker or BMW and publishes
a bounded wake to the grass shader. Roots have exact zero weights. Wind,
walking, and car wakes use separate falloffs; stopped cars or teleports
produce no fake gust. This pass does not make the new overlay trunks dynamic.

1. Build the UE 5.8 C++ target with the Panj module.
2. Run `python3 tools/stage_panj_wind.py STAGED_ART STAGED_WITH_WIND` using
   a fresh export destination. Import it per mesh node; for vegetation,
   **disable generating lightmap UVs into UV1 at import** so the artist mask
   survives. The art staging and setup scripts reject missing wind-mask data.
3. In Unreal's editor set `PANJ_WIND_GLB` to this staged vegetation GLB and run
   `py "/absolute/path/tools/setup_panj_wind.py"` in the open Panj level.
   The script targets grass meshes only, wires the local actor's sources,
   and saves the level. On a different Blueprint character/vehicle, apply
   `PanjWindWalker`/`PanjWindVehicle` as appropriate if it does not inherit
   the detected classes.
4. Native shader compilation, UVs after import, actual walking/driving and
   a Galaxy A35 run are still required. Nothing was profiled or downscaled.

Standalone shared shader/formula check (not UE runtime evidence):
```bash
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic tests/wind_test.cpp \
    -ISource/PanjIndependent -Itools -o /tmp/panj-grass-wind-test
/tmp/panj-grass-wind-test
```
