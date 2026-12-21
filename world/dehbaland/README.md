# Six archived Деҳбаланд household layouts (optional staging)

This optional review instantiates the actual OROM scenes from the original two-village construction branch. Their source trees are byte-identical on archive `1051fd75` and integration `3ff069ae`: nothing was rebuilt, substituted or duplicated from Ёзғанд. The registry assigns these six pre-existing households, not six additional families or new NPCs.

| Game number | Original layout | Existing residents | Floors |
|--|--|--:|--:|
| 141 | H04 | 4 | 1 |
| 142 | H06 | 3 | 1 |
| 143 | H07 | 5 | 2 |
| 144 | H09 | 4 | 1 |
| 145 | H21 | 4 | 1 |
| 146 | H22 | 6 | 2 |

**Address is not a geolocation claim.** These are fictional placements for a 26-person subset of the original OROM roster of 159. No actual occupant, house number, parcel line, building use or storey count was sourced. Fourteen of the twenty planned Деҳбаланд native home layouts are not restored here. The 20 existing Ёзғанд home placements, NPC schedules, local school, town, vehicles and multiplayer authority remain untouched.

**Geography.** Existing public streets and the open [settlement marker](https://www.openstreetmap.org/node/11339182577) locate the fictional neighborhood, not a legal boundary. The selected six gates lie within approximately 208 m of the marker. OSM streets and mapped land use were checked against the [public extract](https://api.openstreetmap.org/api/0.6/map?bbox=69.0520,37.2840,69.0734,37.3008); © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. Existing and uninstantiated roof outlines were checked against the [Microsoft Global ML Building Footprints](https://github.com/microsoft/GlobalMLBuildingFootprints) tile named in `game/yozgand/corridor-context.json`, distributed under [CDLA Permissive 2.0](https://cdla.dev/permissive-2-0/). Publication date is not an imagery or survey date. Candidate checks excluded mapped buildings, cultivated/protected uses, civic grounds, existing game tree centers and the public road corridor. Known data gaps do not establish actual vacant land or ownership. The historical [Copernicus GLO-30 datum](../../assets/panj_yozgand_real/terrain/SOURCES.md) is retained, with small gameplay pads within the invented yards and narrow walkable aprons to existing roads.

**Mounting and performance scope.** Disabled by default; enable only for a review checkout with `-- --android-safe-profile --dehbaland-six-preview` or by setting the review project setting `orom/review/dehbaland_native_homes` to true. There is no extra HUD switch. The stage disposes houses outside 182 m and brings them in within 150 m using one asynchronous resource request at a time. Native collisions sleep outside 76 m and wake inside 60 m, independent of visual LOD. This does not certify physical Android FPS or temperature.

**Reproduction.** From repository root run `python3 qa/dehbaland_homes/source_register.py`; add `--osm PUBLIC-West.osm --roofs licensed-quadkey-123100230.csv.gz` with Python GDAL and pyproj to verify the original hashes and actual lot intersections. Run stock Godot 4.6.3 with clean user data:
```
godot --headless --fixed-fps 60 --path . --script res://qa/dehbaland_homes/stock_passage.gd -- --android-safe-profile --dehbaland-six-preview
```
For a private Android resource replay use `qa/dehbaland_homes/prepare_explicit_preview.py` **only on a disposable hydrated checkout** to extend its native export selection. Hydrate the original player/arms/Kamol source assets and existing WebRTC addon from the clean base before exporting; do not use a pack that drops base content. `capture.gd` uses the actual first-person Solo camera outside each original courtyard. No business/person is contacted and no imagery is imported into the game.

[Review map of the six fictional addresses](../../qa/dehbaland_homes/plan.svg).
[Native packaged evidence, including failed or unresolved observations](../../qa/dehbaland_homes/pack_evidence.json).
The fresh private resource pack is 4,273,512 bytes larger, retains all 1,234 baseline paths, and was walked with the stock player via all six native entries. This optional branch leaves ordinary gameplay unchanged. It is not an Android release or a handset performance test.
