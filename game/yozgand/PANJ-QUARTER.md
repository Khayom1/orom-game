# Around the Панҷ arrival

The established, unscaled 7.2015 km route from the Ёзғанд mosque ends in a fictional compact civic plaza. The playable exterior used to stop at the plaza edges although the open map has public residential streets there. This change admits a **350 m radius** around that same terminal (about 0.385 km²), using the existing corridor height field, not a new flat plane. It does not represent all of Панҷ or an administrative boundary.

## Data and artwork

- [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), local [public extract](https://api.openstreetmap.org/api/0.6/map?bbox=69.0893,37.2388,69.0998,37.2460), retrieved 20 Dec 2026. **27 source ways, 30 clipped pieces, 4,625.41 m**; way IDs, versions, native labels and endpoints in `panj-quarter.json`. The separable mapped road records in that file are available under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). No Google map tiles, photographs, building textures or derived Google geometry are redistributed. Several streets stop at this game's study radius; this is not an exhaustive map of traffic-permitted roads or street surfaces.
- [Microsoft Global ML Building Footprints](https://github.com/microsoft/GlobalMLBuildingFootprints), [CDLA-Permissive-2.0](https://cdla.dev/permissive-2-0/), same [2026-11-12 Tajikistan tile](https://bfppub.z5.web.core.windows.net/2026-11-12/global-buildings.geojsonl/RegionName=Tajikistan/quadkey=123100230/part-00033-4b4e6876-7466-49a9-940f-834dab87ccde.c000.csv.gz) as the corridor. **339 admitted candidate roof footprints**, all sealed game exteriors. Candidates conflicting with old art, existing corridor shells or public carriageways are excluded. These are not 339 verified houses, no census/occupants/parcel rights are inferred. Mixed one-/two-storey roofs, residential/outbuilding styles and frontage faces are original art choices. The tile publication date is not the image acquisition date.
- Elevation: [Copernicus GLO-30](../../assets/panj_yozgand_real/terrain/SOURCES.md) via the existing 60 m sampled corridor DSM and native 15 m physics interpolation. Heights are not a contemporary street survey. The protected civic pad, school, hospital, shops, lower housing shells and original entrances are retained, not relabelled as survey geometry.
- Lower housing: **2 short original transition ramps and 1 original 105 m residential street**, explicitly under `game_access`, connect the clipped arms of кӯчаи Акбар Шарифи. Each transition blends the old level pad with real terrain; only the pad's rim gets added physical support. The **existing 2.70 m pedestrian walk stays in place**, with a 0.65 m verge to the 5 m parallel carriageway. A former incorrect direct RGB display of channel-packed terrain data is replaced by a mineral stone finish on the existing walkway. No road is drawn through a home or civic building. The new road does not certify any particular bus/taxi schedule or service.

## Runtime and reproducibility

One streamed base and 28 spatial façade pages reuse the district's own geometry and materials. 20,460 envelope triangles and 14,886 static collision triangles across 339 roof outlines; 260,162 façade triangles **across all pages**, not a per-frame cost. Roads 6,406 tris in 31 render groups plus two ramp ends and the near housing lane; no duplicated full road mesh collider over the existing DEM. Asynchronous page enter/leave at 165/220 m, base wake at 900/release beyond 1,100 m; one pending detail read. No resolution, filtering, existing vehicle contents or core-house interiors removed.

```sh
/usr/bin/python3 tools/geography/compile_panj_quarter.py PUBLIC_OSM.xml GLOBALML_TILE.csv.gz
# Run Godot 4.6.3 tools/geography/bake_west.gd with OROM_WEST_DATA=res://game/yozgand/panj-quarter.json and OROM_WEST_BAKE_DIR pointing to assets/panj_quarter.
python3 tools/refresh_district_export.py
python3 tools/geography/overlay_replay.py FULL_STOCK_ANDROID_PROFILE.zip /tmp/quarter.zip
godot --headless --fixed-fps 60 --main-pack /tmp/quarter.zip --script res://qa/panj_quarter_network.gd -- --android-safe-profile
# Repeat the travel check with --walking and/or --reverse after --android-safe-profile.
godot --headless --fixed-fps 60 --main-pack /tmp/quarter.zip --script res://qa/panj_quarter_travel.gd -- --android-safe-profile
godot --headless --fixed-fps 60 --main-pack /tmp/quarter.zip --script res://qa/yozgand_panj_lower_lane_test.gd -- --android-safe-profile
```

The actual Solo mount validated **1,673 / 1,673** free car envelopes and matched surface types, **5,019 / 5,019** tire-line support rays on the 30 mapped pieces plus 3 authored sections; highest observed support mismatch 0.0051 m, max incline 6.79°. No town pages were present at village spawn, max 14/28 pages in this tour, released on return. Normal stock Opel inputs took the 444.64 m connecting course in both directions, with all sampled wheels-ground checks passing (868/868 and 933/933; at least three wheels required). These are native software Android-profile resource replays, **not** a Galaxy A35 install, sustained FPS/thermal proof, or visual parity rating.

The same full walk reached the opposite gate in both directions (441.82 m / 943 of 943 grounded samples, 441.66 m / 948 of 948 grounded samples). Original lower-homes regression: 23/23 including all six gates, 104 m clear pedestrian lane, normal player movement to a front yard, closed-house collision and return. Matched High at the neighborhood end (960×540 with full internal scale, software OpenGL) increased 45→80 draws and 13,230→33,812 visible primitives; these are scene counts, not FPS. The all-road debug scan reported a single unnamed RefCounted remaining on process exit; the ordinary travel and gate tests did not.
