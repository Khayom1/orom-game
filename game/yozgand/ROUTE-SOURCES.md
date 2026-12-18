# Ёзғанд → шаҳраки Панҷ: measured road corridor

**Route as retrieved 2026-12-18 UTC:** from the user-specified mosque pin (37.2922125 N, 69.0627344 E) to the [Panj town centre in OSM](https://www.openstreetmap.org/node/271755152) (37.24230 N, 69.09471 E). Pins are not necessarily road nodes. Routed points are respectively **21.1 m and 2.4 m from the given pins**; no extra road is inferred between them.

**Length:** OSRM car routing, 7,201.5 m. Independent WGS84 geodesic sum of the 62 mapped links, 7,201.34 m (local UTM grid length 7,198.46 m). The centreline runs 5,856.6 m along **РБ08** (formerly Р14), then uses mapped town roads including **кӯчаи Чапаев** and **кӯчаи Саъди Шерози**. It is a mapped route, not a road survey. Road widths, road surfaces, roadside furnishing and current condition are not established by this centreline.

## Runtime

- `route.json` contains all 63 source vertices (indices are retained in `geometry_sample_indices`) and a 317-point surface-height profile including those original vertices. Array order **[x,z,y]**, metres: x east, z south, y relative to **355.02 m EGM2008**. X/Z origin: mosque pin; EPSG:32642 / WGS84 UTM zone 42N, +northing = –z. The more densely spaced coordinates are linear interpolants along mapped links, not new claims of detail.
- `corridor-dem.json` is a 66 × 107 uniform 60 m lattice with at least a 360 m envelope around the full route bounds; the origin is its NW sample, not the NW cell edge. `h_dm[iz*nx + ix]` is a signed relative elevation **in decimetres**, not metres above sea level. In particular, match this pack's frame before combining it with a separate game town or landmark. Do not stretch it to an older, fictional town position. Terrain quantization does not imply decimetre real-world accuracy.
- `route.geojson` retains the independent portable 63-vertex map-space line; `osm-audit.json` lists all traversed ways, including mapped class and names. `profile-evidence.json` retains stations and unsmoothed, bilinear native surface elevations.

## Source and required attribution

**Map:** © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), road database and derived road data under the [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Display map attribution where this map data is used, including game credits/map, and keep the source/license information with distributions of the data.

- [OSM.de OSRM, full car line and OSM node list](https://routing.openstreetmap.de/routed-car/route/v1/driving/69.0627344,37.2922125;69.09471,37.24230?overview=full&geometries=geojson&steps=true&annotations=nodes,distance).
- [Project OSRM public endpoint, identical result](https://router.project-osrm.org/route/v1/driving/69.0627344,37.2922125;69.09471,37.24230?overview=full&geometries=geojson&steps=true&annotations=nodes,distance). These services share the OSM database; they do not represent independent ground observations. Neither provider reported a data vintage in this response.
- [Direct OSM API corridor extract](https://api.openstreetmap.org/api/0.6/map?bbox=69.058,37.24,69.096,37.294). In this extract all 62 links exist as connected, direction-compatible road ways. All 61 interior coordinates agree within 0.063 m (router rounding, **not** physical positional accuracy); the endpoints lie on the road links. Audit does not independently validate temporary restrictions or measure accessibility. Primary ways: [377422928](https://www.openstreetmap.org/way/377422928) and [377332164](https://www.openstreetmap.org/way/377332164).

**Elevation:** Produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved. [COP-DEM GLO-30 product](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM), [N37 E069 source tile](https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_N37_00_E069_00_DEM/Copernicus_DSM_COG_10_N37_00_E069_00_DEM.tif). 1 arcsecond posting (~25 m EW × 31 m NS here); principal acquisitions 2011–2015, not 2026. Decimal quantization does not improve underlying accuracy. 3 × 3 native median then bilinear to road/terrain samples; removes isolated DSM peaks, not a bare-earth reconstruction. Route's resulting range **353.43–368.83 m EGM2008**. Heights of houses, bridge decks and ditches, drivable grades and flow are not established by this source.

## Update / reproduce

Save the three linked JSON/XML sources as `osmde.json`, `osrm.json`, and `osm-corridor.xml` and the linked COG as `dem.tif` next to the scripts. With Python 3, GDAL, NumPy, SciPy and pyproj installed, run:
```sh
python3 audit_osm.py
python3 build.py dem.tif
```
Raw downloads and intermediate files are source material, not Android package inputs. Data changes over time; when refreshing, update the provenance date after rerunning the graph checks and sampling.
