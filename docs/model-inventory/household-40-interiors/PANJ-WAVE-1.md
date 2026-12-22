# Panj housing: first six Godot test assets

These are enterable standalone OROM project assets placed on an isolated feature branch, not installed houses in the playable settlement. The production map, roads, saves, NPC home bindings and main branch remain untouched. Neither the >80/100 visual bar nor physical Android performance has been verified.

| Village | Address | Scene | Storeys | Authored movement/physics evidence | Source asset bytes |
|---|---:|---|---:|---|---:|
| Ёзғанд | 121 | H01 | 1 | 30/30 physical waypoints; 555 gate-to-room clearance/floor samples | 894,399 |
| Ёзғанд | 122 | H02 | 1 | 207/207 capsule sweeps and floor checks; level elder/bath approach | 1,268,521 |
| Ёзғанд | 134 | H18 | 2 | 62/62 physical waypoints, both floors and service yard | 1,645,751 |
| Дебланд | 142 | H06 | 1 | 21/21 physical checks; gate-to-rooms and negative wall test | 1,244,488 |
| Дебланд | 143 | H07 | 2 | 38/38 physical waypoints; near/far switch and hysteresis | 1,561,668 |
| Дебланд | 146 | H22 | 2 | 32 physical waypoints, including Halim/bath step-free and upstairs pupil rooms | 626,116 |

Total runtime source assets: **7,240,943 bytes**. This is the source-file total, not APK growth, installed bytes, runtime memory or frame rate. Near/far meshes or hidden remote interiors reduce drawn detail, depending on the house. Movement evidence comes from the authors’ isolated Godot harnesses, not recorded visits in the OROM map.

Each scene lives at `assets/panj_housing/<ID>/house.tscn`. In a clean Godot project with these folders and `qa/panj_house_scene_smoke.gd`, import the assets and run `godot --headless --path . --script res://qa/panj_house_scene_smoke.gd`. The consolidated test verifies scene instantiation, meshes and active collision shapes; it does not check terrain, saves, frame timing or quality scores.

Next checks: try H18 on verified terrain in an opt-in OROM scene (it has no previous home key); check player transit and close visual detail in the real game and on a phone. Keep the other five keys intact until [integration checks](PANJ-INTEGRATION-CHECKS.md) pass. Outdoor surfaces and foliage still need close-view review before marking any house visually accepted. Do not replicate a prototype to the remaining 34 without first confirming the visual and mobile budget.
