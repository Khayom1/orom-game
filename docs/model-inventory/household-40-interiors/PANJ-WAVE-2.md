# Panj housing, wave 2: four new Godot assets

This batch includes enterable candidate houses, not installed world homes. Existing map, roads, saves, and NPC home bindings were not changed. Planned village placement follows [the opposing 3 km road brief](PANJ-DISTRICT-ROADS.md), not the temporary capture plot. Exterior/interior visual acceptance above 80 and actual phone performance remain unverified.

| Address | Village | Scene | Storeys | Physical route evidence in Godot 4.6.3 | Source bytes |
|---|---|---|---:|---|---:|
| 123 | Ёзғанд | H03 | 1 | 46 gate-to-room/workshop waypoints, 2,707 physics ticks | 1,297,128 |
| 124 | Ёзғанд | H05 | 2 | 57 waypoints; both physics backends passed, plus six LOD transitions | 1,628,025 |
| 125 | Ёзғанд | H08 | 1 | 42 waypoints with stock-sized capsule, 2,598 ticks | 989,467 |
| 141 | Дебланд | H04 | 1 | 45 gate-to-all-rooms-and-back waypoints, 3,143 ticks | 918,773 |

Total **4,833,393 bytes** of source assets, not APK or installed size. Use `godot --headless --path . --script res://qa/panj_house_scene_smoke.gd -- H03 H04 H05 H08` after importing. No terrain fits or real phone performance were inferred from these tests.

Distinct features: H03 has a T-shaped family layout with a mechanic's work bay and teaching corner. H05 has separate pupil bedrooms and level access to Davron's room and the ground-floor bathroom. H08 gives Ma’rifat a level room beside the bathroom, and Farzona a furnished study corner. H04 has an independent service entrance and bread-work kitchen matching its household.
