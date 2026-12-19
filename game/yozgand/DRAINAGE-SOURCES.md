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
affected. The renderer, terrain colliders and water height are unchanged:
the film cannot initiate wading or swimming. This is a gameplay soil
response, not a claim about measured moisture or real irrigation flow.

Run `qa/yozgand_soil_contact_test.gd` with a fresh Godot user-data folder.
The stock Solo test walks along the rendered strip and the neighboring soil,
compares their stopping distances at matched speed, then visits the
playable end of the western dry feature.
