# Деҳбаланд · six rural homes on the normal district visit

The ordinary game visit instantiates the actual OROM scenes from the original two-village construction branch. Their source trees are byte-identical on archive `1051fd75` and integration `3ff069ae`: nothing was rebuilt, substituted or duplicated from Ёзғанд. The registry assigns these six pre-existing households, not six additional families or new NPCs.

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


**Normal gameplay.** No launch flag, debug overlay or extra HUD control is needed. Walk the existing public streets. Outside 150 m no new home art loads on first arrival; at the road approach each native scene streams in, and past 182 m it retires. A single loader reads native scenes on demand. Actual collision objects wake within 60 m and sleep beyond 76 m independently of original visible geometry/LOD. Each lot exposes its original family ID and canonical member IDs from the already-shipped 159-person roster; it does not spawn additional people or assert someone is physically indoors. Existing 20 Ёзғанд home records and all four player cars remain unchanged. Static municipal/multiplayer systems are not altered.

**Sources and scope.** The [game map](../../qa/dehbaland_homes/plan.svg) marks the public-road alignment, OSM locality point, game school gate, fictional gates and floor counts. Geometry of verified moves is expressed in local game metres. This changes only invented regional game yards. A compact screenshot of a high courtyard wall is not evidence of real residents or a performance measurement.

**Reproducing the evidence.** Use a hydrated checkout on the pinned Godot 4.6.3 native toolchain, an isolated user profile, and the repository's usual district export preset:
```
python3 tools/refresh_district_export.py --check
python3 qa/dehbaland_homes/source_register.py
godot --headless --fixed-fps 60 --script res://qa/dehbaland_homes/stock_passage.gd -- --android-safe-profile
OROM_EXPECT_HOUSES=1 godot --headless --fixed-fps 60 --script res://qa/dehbaland_homes/lifecycle.gd -- --android-safe-profile
```
Run the same lifecycle script with OROM_EXPECT_HOUSES=0 against the unmodified stock pack for a matched control. The environment value affects which test assertions are expected; it never enables game assets. With Python GDAL/pyproj add `--osm public-west.osm --roofs footprints.csv.gz` to validate the frozen licensed source inputs. `make_plan.py` rebuilds the small review diagram. `capture.gd` reads the actual Solo visitor camera without downscaling or a detached model preview. This branch supplies no APK, smartphone FPS/thermal measurements or remote-client gameplay proof.

[Exact normal-visit Android pack comparison, player walks, roster links and matched lifecycle results](../../qa/dehbaland_homes/normal_visit_evidence.json).

**Optional integration addendum: district map.** The ordinary moving minimap is unchanged. Only when the player opens the district map and zooms into the village are the six fictional yard outlines and their gate connections drawn. At closer zoom the map shows fictional household numbers only where they do not overlap the existing controls, civic labels or player marker. These outlines are not real mapped properties or road alignments. See the [open/close Android export regression](../../qa/dehbaland_homes/stock_chart_evidence.json) and [uninterrupted school-to-six-homes route](../../qa/dehbaland_homes/continuous_tour.json).
