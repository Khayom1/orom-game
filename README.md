# Panj — independent Blender / Unreal Engine 5.8 reconstruction

This branch is a new project. The tree does not contain the old game or its assets. The Blender scene is a geography foundation, not a finished city, playable build, or APK. No Godot dependency.

## Evidence on this first scene
- 271 mapped road centerline segments and 671 closed building footprints, over approximately 5.8 × 5.9 km around the town.
- Real mapped footprints are meshed, but roofs/facades are generic, not photographed replicas. An untagged height, on-site surface, width or lane count is not a fact. The two-lane paved treatment is a design interpretation for applicable streets. The input had no tagged lane counts and only two road ways tagged asphalt.
- Terrain is a 30 m surface model. It does not capture curbs or street camber. Junction paving, detailed facades, interiors, play and Android FPS are unfinished.
- Public place labels are separated into confirmed coordinates and official address/existence without confirmed geometry; see [the civic-source notes](data/README.md). No nearby town is substituted for Panj.
- Sentinel-2 L2A reference: 21 December 2026, 06:18:49 UTC, tile S2C_42SWG_20261221_0_L2A. This is the most recent scene returned for the chosen query, not a survey. The AOI scene classification contains 79.7% snow/ice and 15.8% cloud/shadow/cirrus. The clearest latest sample tested was 26 November 2026 (S2B_42SWG_20261126_0_L2A, about 99.96% clear land/water by SCL). Its 10 m optical pixels cannot establish lane counts or describe facades. Imagery is a reference only and is not packaged or baked onto the ground.
- Google Maps is a lookup/cross-check, not a source of copied geometry, textures, or an exported directory. A map pin does not verify an entrance or every building.

## Blender then Unreal
Open `geo/Panj-Independent.blend` directly for the saved independent scene when present. To regenerate and export the three GLBs from the matching public inputs:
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
