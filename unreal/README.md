# OROM Panj visual slice · Unreal Engine 5.8

The build script targets a native editor map of the original Code33 market block: market with near/far geometry, the Panj enamel sign, school, police reception, hospital, pharmacy, grocer, civic bypass lanes, and the last 80 m of the approach. There are two street-level cameras and warm afternoon lighting. This is not a replacement for the playable Godot game on `main` or a whole-city port.

The separate 5.8 branch targets the 5.8 editor. Its assets were authored outside the editor; a native 5.8 import, save and Android cook are still required before claiming compatibility. The 5.9 branch remains a historical snapshot.

## Stage exact Code33 assets

From this repository root with Godot 4.6.3 and Python 3 with Pillow installed:

```bash
export OROM_PANJ_STAGE="/tmp/orom-panj-ue58"
python3 unreal/stage_slice.py "$OROM_PANJ_STAGE"
python3 unreal/stage_runtime_panj.py "$OROM_PANJ_STAGE"
godot --headless --path "$PWD" --script "$PWD/unreal/export_civic.gd" -- "$OROM_PANJ_STAGE"
python3 unreal/prepare_editor_assets.py "$OROM_PANJ_STAGE"
mkdir "$OROM_PANJ_STAGE/yozgand_raw"
godot --headless --path "$PWD" --script "$PWD/unreal/export_yozgand.gd" -- "$OROM_PANJ_STAGE/yozgand_raw"
python3 unreal/yozgand_static.py "$OROM_PANJ_STAGE/yozgand_raw" "$OROM_PANJ_STAGE/yozgand"
python3 -m unittest discover -s unreal -p test_panj_axes.py
```

Start Godot from a prepared Code33 checkout with imported assets available. On a fresh checkout import the Godot project and resolve missing imported assets first. `probe_panj.gd` captures the source layout from the mounted Godot district. The included `panj_code33_layout.json` records that snapshot, including the short terminal apron. The staging script checks the source hashes before applying it. Core PNG textures retain the decoded WebP texels and mesh buffers; the original project assets and attribution are unchanged. Do not publish any staged run directory as a world map or release.

## Open and capture in Unreal

1. Launch Unreal Editor 5.8 with the same `OROM_PANJ_STAGE` environment variable and open `unreal/OROMPanjPreview.uproject`. Save unrelated work first. The script requires an unused preview content directory; for a new attempt set `OROM_PREVIEW_ID=PanjPreviewV2` (or another new ID).
2. In the Output Log run `py "<absolute-path>/unreal/build_panj.py"`. It creates `/Game/OROM/PanjPreviewV1/Maps/Panj` by default. Confirm the map has the correct Panj sign, the market gate faces the civic approach, and both cameras are visible in the Outliner.
3. Select Android Vulkan preview for a mobile-target frame. Wait for shaders and textures, pilot `Panj_Market_Street` and then `Panj_Market_Stalls`, and use High Resolution Screenshot from the viewport. Take separate pictures at native resolution before making visual/performance comparisons.
4. Mobile Forward is the project baseline. The display and A35 performance must still be validated with a real cooked Android build; preview screenshots cannot establish FPS, heating or battery use.

Verified outside Unreal: mounted source placement in Godot, GLB geometry and embedded textures, and coordinate-conversion tests. Unreal import, saved level, screenshots, Android packaging, and gameplay parity have not been verified. This visual slice does not implement taxi, NPC, multiplayer, traversal or vehicle simulation.

## Galaxy A35 build profile

The Android preview branch now includes a single high-quality Vulkan Mobile Forward profile
for the SM-A356 family with Android native surface sizing, no dynamic resolution, and 2× MSAA.
There is no player-facing quality selector in this Unreal slice. Use the
[physical-device acceptance check](qa/README-A35.md) before reporting 30+ FPS.
The Godot game on `main` is unchanged.

## Frozen afternoon / vehicle policy

Panj has one directional sun for 14:00 Asia/Dushanbe on the chosen March
equinox date. There is no game clock, time-of-day toggle, night, traffic,
NPCs or Dehbaland content in the preview. Upgrading the static visuals does
not add Godot gameplay to this Unreal branch. See [the only permitted
vehicle candidate](vehicles/README.md). A fresh build is required for a
previously generated preview; the builder deliberately refuses to overwrite
an existing native map.

The same native map builder now mounts a separate static **Yozgand** island in
the true shared coordinate frame: 6 local graded ground tiles, 15 mapped local
roads, 8 civic foot approaches, 3 fields, the mosque, small school, shop, and
clinic. The two neighborhoods are **not yet joined by a traversable corridor**
in Unreal. Inspect `Yozgand_Mosque_View` separately. This package omits
Dehbaland/traffic/NPCs entirely. Run `OROM_BUILD_PANJ_ONLY=1` explicitly for a
single-settlement preview. No Unreal runtime or mobile FPS validation yet.

## First playable path (5.8)
This branch now includes a native Unreal C++ module for a first-person visitor
walking through Panj. The default Panj level is generated, not checked in; begin
with the exact two-settlement stage above. The sole BMW is a parked prop; no
NPC, other car, Dehbaland, journey to Yozgand or Android performance result.

1. Compile the OROMPanjPreviewEditor target in an Unreal Engine 5.8 installation.
   The editor must be able to load the new project module.
2. Use the reviewed source archive preparation below and verify all staged inputs:
   `python3 unreal/verify_ue58_stage.py "$OROM_PANJ_STAGE"`.
3. With `OROM_INCLUDE_BMW=1`, leave `OROM_PREVIEW_ID` unset for the first build.
   The default map and cook settings use `PanjPreviewV1`. Open the editor and
   execute the Python builder. Verify `OROM_PANJ_NATIVE_MAP_SAVED` and the saved
   native map before attempting Play or cooking.
4. Play Standalone: WASD + mouse, Space to jump; on Android use the two
   built-in touch sticks for movement/look. Verify the log line
   `OROM_UE58_WALKER_READY ... spawn_ground=1`, walking through a market aisle,
   ground contact, and menu-free fixed daylight before an APK.
5. This environment did not contain Unreal Editor or a compatible Vulkan
   driver. These steps are a runtime acceptance gate that has not run here.

### Reviewed BMW source archive
The owner-supplied archive is not mirrored in this public repository. To
reproduce the verified conversion from its unchanged local copy:
```bash
blender -b --factory-startup --disable-autoexec --python-exit-code 3 \
  --python unreal/vehicles/prepare_bmw_obj.py -- \
  /path/to/bmw-m5-cs-f90.zip "$OROM_PANJ_STAGE/interchange"
```
The output is a single GLB and attribution sidecar. The public source listing
and model credit are retained in the sidecar. The rebuilt model sticks to the
surface measured at local `(12.0, 0.015, 17.0)` in Panj; this was checked in
the source geometry, not Unreal.
