# OROM: як сафар, як харита

**Ёзғанд → роҳи 7,2 км → шаҳраки Панҷ.** Ин як саҳна аст, на се харитаи гуногун. Хатти роҳи асосӣ аз OpenStreetMap аст. Мактаб, беморхона, бозор ва дигар ҷойҳои ҷамъиятии Панҷ дар ин саҳна тарҳи OROM мебошанд, на ҷойгиршавии муассисаҳои воқеӣ. **Деҳбаланд (Дебланд)** минтақаи ҷудогонаи оянда аст: бе пайванди роҳ, нишон ё даромадгоҳи сохта.

## What is shippable

- `orientation.json` is presentation-only data for the existing visit: 14 game gate targets, 5 approach labels, 2 planning-only station cues and one informational future zone. No second map, spawn change, new geometry, new collision, routing claim, or telemetry.
- `region_orientation.gd` exposes `setup(JSON.data)`, `road_title_at(station_m, arrived)`, `points_for(zone_id)`, and `gate_for(id)`. Returns no pin for future areas. Show a compass bearing as a bearing to a game point, never claim pathfinding. Keep existing real route chainage logic.
- Existing `route_wayfinder.gd` could use `road_title_at` where it chooses the caption. Only adopt after loading metadata and `setup` succeeds; fall back to current labels if validation fails. Nearby road labels are local HUD text, not an assertion of posted names, signed speed limits, or a new real-world route.
- The village entries labeled mosque/school are approximate game landmarks; their mapped menu anchors are copied from the game gates, **not** measured entrances. Panj anchors are the six currently mounted legacy building gates transformed with the exact endpoint and 24 m approach vector reused from `PanjCivicArrival.prepare`.
- `make_orientation.py` rebuilds from the existing `civic.json`, `route.json`, `panj_civic_arrival.gd`, `rural_layout.gd` and checked OSM chainage ledger. `qa_orientation.gd` is a baseline integration check; the source model assets are not changed.

## Placement priorities without fictional geography claims

1. **Rural → built frontage around km 5.69.** The observed OSM residential land-use edge is a soft cue to densify approved background trees/roofs, not a municipal border. Keep the 160 m destination art exclusion, the road sightlines and side-junction clearance. Do not place a legal settlement sign there on the basis of this data.
2. **Approach hierarchy.** Main **РБ08** from km 0.506 to 6.361; off the main road onto a mapped local street; then named кӯчаи Чапаев from km 6.638; near endpoint only, OSM кӯчаи Саъди Шерози (HUD spelling Саъди Шерозӣ). The last 2.6 m is a router attachment, so do not narrate a separate turn or destination lane. The public OSM town center is distinct from the larger fictional courtyard.
3. **Inside the one existing civic pad.** Prioritize hospital entrance, school gate, help/reception, market spine, pharmacy, grocery, using the six actual gate references. Keep driveable bypasses free of stall props and reserve the pedestrian spine for on-foot circulation. Buildings, parcels and visible plaques should read as the game’s choices, not real addresses. Do not switch regions to solve wayfinding.
4. **Beyond the fictional pad.** Preserve the evidence-class separation: consenting user-approved structures in the village, recognizable but unlabeled OSM/MS-based backdrop shapes on the actual corridor, and fictional civic art in its existing footprint. Exact Panj school, market, legal settlement boundary, site entrances and any new driveable or walkable connection beyond the slice are not established. Maintain Debland as a future standalone area, without a map marker that pretends to be playable.

## Credits and evidence

© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/): [road geometry](https://api.openstreetmap.org/api/0.6/map?bbox=69.058,37.24,69.096,37.294), [Panj place node](https://www.openstreetmap.org/node/271755152) and [Debland/Деҳбаланд name reference](https://www.openstreetmap.org/node/11339182577). [Government road list](https://mmih.adlia.tj/SEARCH/DocumentView?DocumentId=115719&compareid=115719) confirms РБ08 goes through Panj; it does not document on-site signage. See the baseline route, terrain and backdrop credits for Copernicus, ESA WorldCover and Microsoft data not repeated in this package. No satellite imagery is included.

```sh
/usr/bin/python3 make_orientation.py /absolute/path/to/active/OROM
OROM_ORIENTATION_PATH="$PWD" godot --headless --path /absolute/path/to/active/OROM -s "$PWD/qa_orientation.gd"
```

Checked build reference: `e3ea863845115e48584ca92903a2519a8e22aa17`. This is a native engine alignment check, not a measured phone performance test.
