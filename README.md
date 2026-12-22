# Panj — independent Blender / Unreal Engine 5.8 reconstruction

This branch is a new project. The tree does not contain the old game or its assets. The Blender scene is a geography foundation, not a finished city, playable build, or APK. No Godot dependency.

## Evidence on this first scene
- 271 mapped road centerline segments and 671 closed building footprints, over approximately 5.8 × 5.9 km around the town.
- Real mapped footprints are meshed, but roofs/facades are generic, not photographed replicas. An untagged height, on-site surface, width or lane count is not a fact. The two-lane paved treatment is a design interpretation for applicable streets. The input had no tagged lane counts and only two road ways tagged asphalt.
- Terrain is a 30 m surface model. It does not capture curbs or street camber. Junction paving, detailed facades, interiors, play and Android FPS are unfinished.
- Public place labels are separated into confirmed coordinates and official address/existence without confirmed geometry; see [the civic-source notes](data/README.md). No nearby town is substituted for Panj.
- Sentinel-2 L2A reference: 21 December 2026, 06:18:49 UTC, tile S2C_42SWG_20261221_0_L2A. This is the most recent scene returned for the chosen query, not a survey. AOI contains clouds/shadows and snow/ice per SCL. Its 10 m optical pixels cannot establish lane counts or describe facades. Imagery is a reference only and is not packaged or baked onto the ground.
- Google Maps is a lookup/cross-check, not a source of copied geometry, textures, or an exported directory. A map pin does not verify an entrance or every building.

## Blender then Unreal
Open `geo/Panj-Independent.blend` directly for the saved independent scene when present. To regenerate and export the GLB layers from the matching public inputs:
```bash
# panj.osm: GET https://api.openstreetmap.org/api/0.6/map?bbox=69.067,37.212,69.132,37.265
# DEM input: Copernicus_DSM_COG_10_N37_00_E069_00_DEM.tif
gdalwarp -t_srs EPSG:32642 -te_srs EPSG:4326 -te 69.067 37.212 69.132 37.265 -tr 30 30 -r bilinear DEM.tif panj-dem-utm42.tif
gdal_translate -of XYZ panj-dem-utm42.tif panj-dem.xyz
python3 tools/prepare_map.py panj.osm panj-dem.xyz panj-stage.json
blender -b --factory-startup --disable-autoexec --python-exit-code 3 --python tools/build_panj_blender.py -- panj-stage.json output
```

Set `PANJ_INDEPENDENT_EXPORT` to that output directory and open `PanjIndependent.uproject` in Unreal Editor 5.8; in the Output Log run `py "/absolute/path/tools/ue58_import_panj.py"`. Use a fresh project. Runtime import, static collision, cooked output and native 100% resolution were **not tested in Unreal**. The project configuration requests 100% screen percentage, Android native surface, and no dynamic scaling, not a measured device result.

## Source credit
- Road, building footprint and OSM anchor data: © OpenStreetMap contributors, [ODbL](https://www.openstreetmap.org/copyright). Download snapshot: 22 December 2026. OpenStreetMap-derived data are available under ODbL.
- Relief: [Copernicus DEM](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM). Produced using Copernicus WorldDEM-30 © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018 provided under COPERNICUS by the European Union and ESA; all rights reserved.
- Imagery reference: [Sentinel-2 L2A collection](https://documentation.dataspace.copernicus.eu/Data/SentinelMissions/Sentinel2.html); contains modified Copernicus Sentinel data 2026 if any derived image is distributed.

## Exterior and BMW update
- Exterior layer makes original windows, sills, painted entrances and roof edges
  on all 671 mapped structural footprints. Colour, floor count, decorative details
  and door positions are inferred and not a survey; no building interiors exist.
- The two-lane road design has dashed paint on selected main corridors, plus space-checked sidewalk and curb bays; the paint
  is a visual design layer, not a claim about markings in the map source.
- The four civic exhibits can be staged after the six foundational GLBs:
  `blender -b output/Panj-Independent.blend --python-exit-code 3 --python tools/place_civic_exteriors.py -- panj-stage.json /path/to/civic-glbs output`.
  Each selected fictional lot is screened for mapped road and footprint clearance,
  appropriate slope, and spacing. It is not an actual address or an authorization
  to change any source map. See `art/civic` and `art/housing` for generation code.
- For UE, each solid layer receives triangle collision; external trim and paint
  are nonblocking. The preview asks for static reflection captures at an
  unchanged 100% render resolution. It has not been compiled or rendered in UE.
- The BMW pawn is native source driven by BMW-published specs. It remains
  unverified in UE 5.8 and is not automatically spawned in an ordinary map.
  See [BMW driving integration](README-BMW-M5-CS.md).

The central hospital is a fourth artwork, based on the visible front in
[the 21 May 2025 Panj hospital report, page 10](https://pressa.tj/wp-content/uploads/2025/05/%E2%84%96-21-toch_compressed.pdf#page=10).
Its width, depth, unseen sides and current campus position remain design assumptions.
The image is a reference only; no photo or texture was copied into the scene.
The asphalt material exports an original repeatable colour, normal and roughness
tile at world metre scale. Optical maps are local-width texture detail, not an
upscaled aerial image. Curbs, paint and geometry are art direction, not surveyed.
Street reflection probes target static daylight; glossy materials do not enable
costly full-frame ray tracing in the configured mobile path.

## Exterior acceptance and BMW terrain checks
See [the asset acceptance standard](ART-QUALITY.md) for each authored texture and model, and [BMW physics validation](BMW-PHYSICS-VALIDATION.md) for published specifications, assumptions and road loads. Both ship as source, not proof of an Unreal or Android playtest.

## Authored Rudaki street section

The 111 m Rudaki section now has terrain-matched asphalt and paint, a separate
street-furniture layer, authored frontage details, and varied roof forms on
eligible nearby buildings. See [the implementation and mesh checks](Rudaki-111m.md)
to regenerate the exact layer order. The committed Blender scene is a work in
progress, not a playable Unreal build or a device FPS result.

## Original Panj artwork and grass motion

The latest reviewed Blender street scene adds original plants, masonry courtyards
and material work over the mapped town layout. See [artwork, scene and layer setup](Panj-original-streetscape.md).
The optional [grass breeze and close-motion runtime source](PANJ-GRASS-WIND.md)
has standalone checks, not an Unreal or Android test. Native render-resolution
configuration remains at 100%.
