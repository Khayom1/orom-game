# Ёзғанд–Панҷ: route furnishing

Nine gameplay-original Tajik wayfinding boards with genuine sign planes, bolted aluminum edges, galvanized supports, backing rails and concrete collars. Blue guides are for decisions; cream warnings serve both approaches to one verified tertiary road intersection. Offsets and positions do not represent surveyed signs or legal settlement boundaries.

| Where along modeled route | Why the sign is here |
|---|---|
| 31.0m | Incoming village orientation near mosque route origin; not a claimed boundary |
| 464.1m / 582.1m | Approaching the verified РБ08 junction, both directions |
| 2,787.7m / 2,967.7m | Both approaches to the mapped tertiary side road at 2,877.7m |
| 6,272.5m / 6,412.5m | Panj turn off РБ08 and local arrival |
| 6,599.1m | Before the mapped turn onto кӯчаи Чапаев |
| 7,162.9m | Advance notice for the final mapped junction at кӯчаи Саъди Шерозӣ |

Route stations and official road identifiers are derived from OpenStreetMap. Text, offsets, supports, color, condition, and where lettering is placed are authored gameplay art. Source © OpenStreetMap contributors, ODbL 1.0, [attribution](https://www.openstreetmap.org/copyright). The build recipe ties the router's 63 annotated vertices to their verified OSM ways and hashes the direct API extract. No rail, approaches to a nonexistent grade crossing, culverts, mandatory signs, or invented branches are claimed or installed. Daylight highlight is material shading, not true optical retroreflection.

Center paint fades out at 24 mapped significant branch/road-class transitions. Encoded as COLOR.b suppression once per road cross-section (0 preserves normal paint, 1 removes it), not an extra asphalt overlay. Street alignment, collision, geometry and travel are untouched. Boards have no physical bodies and their existing support ground remains solid. Each sign has one view-culled mesh and material, with no new shadows. All share one tile-padded mipmapped lossless WebP atlas; labels are baked at authoring, not runtime text.

Runtime integration: `game/yozgand/{roadside_props.gd,roadside_props.json,roadside_atlas.webp,roadside_atlas.webp.import}`; add the three narrow hunks from `route_corridor.gd` to the latest corridor runtime (script const, initialization after route setup, COLOR.b suppression). The shader's paint mask hook is shared with the high-detail road-material package. Offline recipe in `tools/build_roadside.py` takes existing `r90_route_data` with pyproj and Pillow. The native gate and camera proof scripts do not ship in game exports.

## Fit verification

Godot 4.6.3 + Jolt confirms 9/9 shoulder mounts, all 9 sign faces point toward their intended approach, 2.10–3.00 m of modeled pavement-edge reserve, and 24 clear/tapered no-paint windows. The visible additions total 1,302 triangles (98–158 per sign with a 190 m draw range) and add zero collision shapes. The shared atlas is 118,550 source bytes, 236,944 bytes in the imported texture on this computer, including mipmaps. This is not a measurement of total Android memory or frame time.
