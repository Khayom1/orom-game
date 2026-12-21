# Roadside irrigation references, Ёзғанд → Панҷ

This layer is intentionally narrower than a hydrological reconstruction.

- **Chorsu, 4.285–4.291 km:** two OpenStreetMap points both called “Арык ... дехаи Чорсу”: [12883834401](https://www.openstreetmap.org/node/12883834401) and [12883313101](https://www.openstreetmap.org/node/12883313101). Projected distance from the paved-route centerline is 13.75–16.09 m on the left travelling toward Panj. They are points, not evidence of two separate ditches, a surveyed centerline or a culvert. The short in-game reach joins their vicinity with an illustrative section and damp finish; operating flow, depth, direction, width, linkage and potable use are unverified.
- **Approx. 2.00–2.02 km, right/west field edge:** a narrow divider is more clearly visible than its neighbouring soil in both dated images, near [mapped farmland](https://www.openstreetmap.org/way/698870801). The in-game dry verge depression is an authored interpretation, not a confirmed channel. No water body is shown there.
- **Mapped ditch 377480187** is roughly 485 m from the route and is not brought to its shoulder. The inspected OSM linework found no mapped waterway crossing the route. Narrow unmapped irrigation, seasonal water and a buried culvert cannot be ruled out. No new road crossing, bridge or culvert is modeled.
- Imagery: [Sentinel-2B, 26 Nov 2026](https://earth-search.aws.element84.com/v1/collections/sentinel-2-l2a/items/S2B_42SVG_20261126_0_L2A), [Sentinel-2A, 13 Dec 2026](https://earth-search.aws.element84.com/v1/collections/sentinel-2-l2a/items/S2A_42SVG_20261213_0_L2A). 10 m optical pixels cannot measure village ditches. Ancillary SCL and NDWI were not sufficient to identify a wet channel here. Contains modified Copernicus Sentinel data (2026). Points and lines © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0.
- Both 3D details use terrain-following, distanced rendering, the shared asphalt/earth texture, and no added collision or load in normal lane use. Native smoke checks probe the original traffic support on both sides of the Chorsu reach.

### Solo: contact with the authored damp surface

Near Chorsu, the central film now changes how quickly supported feet gain
and shed horizontal speed. Contact follows the painted reach's actual warped
mesh rows, taper and height, not a circle around the named water points.
The broad roadside banks, traffic lane and agricultural dry motif are not
affected. The film is a gameplay soil
response, not a claim about measured moisture or real irrigation flow.
Most of this illustrative section remains damp soil, not walkable water.

Run `qa/yozgand_soil_contact_test.gd` with a fresh Godot user-data folder.
The stock Solo test walks along the rendered strip and the neighboring soil,
compares their stopping distances at matched speed, then visits the
playable end of the western dry feature.


### Solo: illustrative ankle-deep segment

One opt-in gameplay strip inside the existing Chorsu artwork uses a
**fictional seasonal water level** near the second marker. The interval
`[7.25, 10.8]` is measured along the existing illustrative art path. The
narrow piece follows those pre-existing bank rows; it does not add a channel
or assert that the OSM points currently have water. The actual modelled
depth is at most about 12 cm, not a surveyed depth, waterway width or flow.

Rendering and contact share exactly the same triangles. Away from this
small strip the water query is dry. Display is enabled only in Solo; wading
uses the existing supported controller and wet footstep path, not a
teleport or a new platform. No terrain collision, road or dry-side artwork
changes. No new swimmer route, bridge, lake, dynamic fluid or global weather
simulation; the separate coastal map is unchanged.

`qa/yozgand_solo_shallows_test.gd` uses the stock Solo title and ordinary
movement input to enter and leave the strip lengthwise, cross it from
either side, and check an overhead dry deck and existing dry route controls.

### Ёзғанд field drainage: map boundary is not a waterway

The legacy `north_ditch` line coincides exactly with the first six vertices of the owner's study polygon. Treating its 779.38 m as one open channel had no source support: its end is **1.80 m higher** than the start on the shipped historical height model. The underlying vegetation marks are untouched. Neither the street renderer nor the minimap now calls this line a waterway. This change is separate from Chorsu above.

A small **authored seasonal drainage feature**, not public hydrography, joins two existing street gutter ends (OSM road IDs 377633444 and 377633440) across an open patch; no road crossing or continuous wet river is invented. Western and eastern reaches (34.69 m and 88.84 m) meet at the same junction. A 33.97 m collecting reach ends in the neighboring low field. The elevation falls in the unchanged model are 0.147 m, 0.240 m and 0.039 m respectively; these are in-game figures, **not survey measurements**. Copernicus GLO-30 cannot resolve sub-metre drains, culverts or their connection to a receiving river. A downstream route to a real river therefore remains unknown. Drinking water, household waste and this seasonal feature remain separate.

Three lines of narrow dry earth on graded ground share the existing street mesh, material and draw surface. The existing rain parameter darkens the centre without turning the entire reach into open water. There are no new colliders, per-frame drain scripts, additional textures, changes to resolution or changes to terrain heights.

**Regression gates, Godot 4.6.3, native Linux (not an Android FPS claim).** Run source assertions from repo root using `python3 qa/drainage/source_grade.py`. With a fully imported project, run `godot --headless --fixed-fps 60 --path . --script res://qa/drainage/field_gate.gd` and `qa/drainage/house_grade.gd` similarly with a clean user-data directory. For graphical verification set `OROM_FIELD_IMAGES` to an existing writable directory and run `qa/drainage/material_capture.gd` using the compatibility renderer, an available display and dummy audio. The gameplay fixture drives the stock visitor with ordinary movement input, not a camera fly-through. The smaller material fixture renders the actual terrain/street shader but is not a full gameplay screenshot. See `qa/drainage/verification.json` for the matched older Solo replay versus the geography patch; unrelated integration trees and physical handset runs must be tested separately.

**Region guard:** terrain pages outside the village reuse the same street renderer, sometimes with fields only. Both named road endpoints must be present at their village coordinates before the seasonal lines are drawn. `qa/drainage/region_scope.gd` asserts zero length for empty, partial and translated road sets. `qa/drainage/stock_join.gd` checks the live Solo minimap and walks both ways through four physical house gates including #139. These tests do not establish accessibility standards for real properties.
