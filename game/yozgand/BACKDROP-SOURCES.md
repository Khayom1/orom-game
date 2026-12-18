# Ёзғанд → Панҷ corridor context: source notes

This is a game backdrop, not a map of real households. `corridor-context.json` supplies source-backed candidate outlines and open land-cover data only. No building addresses, owners, identity, occupancy, floors or imagery are provided. Any 3D render style or missing object authored by OROM is illustrative and remains separate from these source observations. The published sources have different acquisition dates; a release/download date is not an imagery date.

## What passed

- 7 clipped areas from OSM ways tagged as farmland (four pieces from way 377480186 and three from way 698870801; these are not 7 distinct farms).
- 39 patches from the ESA WorldCover 2021 class-10 tree-cover raster. They establish plausible broad tree locations. They do not establish orchards/groves by species, tree locations within a cell, current canopies or a count of trees.
- 433 whole Microsoft mapped roof/structure outlines, all without source heights or floor counts. The result does **not** mean there are 433 occupied houses. OSM has no qualifying candidate building in this cut. Preserve the whole outlines with no shape simplification; only projected/rounded to centimetres (not centimetre accuracy).
- Zero qualifying OSM waterways: the 2 mapped ditch ways have closest approach about 485 m and 1,447 m; the mapped river is about 1,877 m away. The existing detailed village hydrology should not be replaced. No new roadside ditch or culvert is established by this map.
- Candidate structures lie inside the ±85 m mapped route envelope, outside the ±960 m square around the mosque and the 160 m destination radius. Retained candidates keep the complete outline at least 7.56 m from the mapped driving centerline and clear a 3.5 m buffer about mapped secondary/side-road lines. The OSM farmland and WorldCover tree outlines are clipped against these exclusion buffers. These are game engineering precautions, not source-measured pavement/setback widths. The artist should keep prefab roofs, fences, branches and collision within safe bounds.
- Baked JSON was byte-for-byte deterministic on recompile (179,955 raw bytes; 37,296 bytes under zlib deflate level 9, not Android package measurement). QA verifies geometry is valid after coordinate rounding, IDs are unique, overlays avoid traffic buffers and buildings are wholly outside protected art footprints.

## Sources and credits to ship

- **OSM:** © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). `osm-corridor.xml` downloaded 2026-12-18 UTC from [OSM map API](https://api.openstreetmap.org/api/0.6/map?bbox=69.058,37.24,69.096,37.294). Keep OSM-derived data/source notes and separately applicable licenses distinguishable, and show proper map/game attribution.
- **Microsoft:** [Global ML Building Footprints](https://github.com/microsoft/GlobalMLBuildingFootprints), [Tajikistan 123100230](https://bfppub.z5.web.core.windows.net/2026-11-12/global-buildings.geojsonl/RegionName=Tajikistan/quadkey=123100230/part-00033-4b4e6876-7466-49a9-940f-834dab87ccde.c000.csv.gz), [2026-11-12 dataset index](https://bfppub.blob.core.windows.net/%24web/2026-11-12/dataset-links.csv), imagery vintage not supplied. CDLA Permissive 2.0. Make the full companion **CDLA-Permissive-2.0.txt** available with redistributed candidate data, not just a link in a commit.
- **Tree cover:** © ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium. [Zanaga et al., ESA WorldCover 10 m 2021 v200](https://doi.org/10.5281/zenodo.7254221) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Changes: cropped, polygonized only class 10, reprojected, proximity/width masks applied, filtered small fragments. Open [source tile](https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_N36E069_Map.tif). Direct vector data contains no classified raster pixels or source imagery.
- DSM and route credits are in `SOURCES.md`.

## Rebuild

Use Python 3, GDAL with GEOS, pyproj, and the inputs linked above. Save `osm-corridor.xml` and `microsoft-123100230.gz` alongside `route.json` and `route.geojson`. The Microsoft tile SHA-256 is `72ec655c3e7cd6f4d6e5c61cfb382ac13bd30a18672842bc70caa1e21d4ff5c8`. Derive the small local WorldCover input:
```sh
gdal_translate --config GDAL_DISABLE_READDIR_ON_OPEN EMPTY_DIR -q -projwin 69.057 37.294 69.098 37.240 /vsicurl/https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_N36E069_Map.tif backdrop-worldcover.tif
python3 compile_backdrop.py
```
`corridor-context-qa.json` records pass counts. Source raw datasets, GeoTIFF tiles and source build scripts are not needed at runtime.
