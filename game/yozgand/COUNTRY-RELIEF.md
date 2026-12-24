# Code33 country-road detail continuation
The existing 7.198 km route genuinely rises and falls in the source DSM. This
pass preserves its engineered centerline and cross sections. No fictional hill,
bridge, shortcut or grade is inserted into the drivable road. Existing
roads, traffic, taxi, mapped buildings, and named drainage are not relocated.

The extra off-road earth profile is **artistic**, not a new geographic survey.
1,391 guarded 15-m grid control offsets (centimetres) articulate the underlying
terrain around selected rural stretches; smooth low mounds and swales remain
under 4 m amplitude. The exact grid supports both the rendered triangles and
the static triangle colliders; all ordinary prop/vegetation heights sample it.
Native village edge, whole road ring, terminal district, existing footprints,
hydrology and mapped cultivated field planes have generous protected buffers.

Additional scenery: 63 mature trees, 2,748 green/dry herb clumps, and 149 small
natural stone clusters outside authored windows. Poplar and broadleaf art reuse
the exact original detailed near and far meshes; independent streamed groups
share materials, shadows, collision registration and frustum hysteresis.
New tree stems have the existing Solo wood collision policy. All new woody
stems stand at least 16 m from the actual route; no new grass nor rocks lie
inside the 12.95 m roadway exclusion. Candidate placement excludes the existing
house footprints, junctions, wet reaches and previously authored vegetation.
Stone clusters are a shared faceted mesh of pebbles, not collision obstacles.
They stream with resident terrain rather than creating per-stone nodes.

Rebuild the deterministic dataset: `python tools/bake_corridor_relief.py` (numpy).
QA: `qa/yozgand_country_relief_test.gd` compares every complete road ring with an
unmodified control and checks relief and floor support. Existing
`qa/yozgand_district_route_test.gd` checks full route center/lane physical support.

## Second visual pass
The old regional stock grove used a solid pointed diamond, while the detached
corridor modeler fell back to faceted opaque crowns even in Ultra. This pass
uses the existing baked orthographic leaf portrait atlas for distant poplars
and broadleaf trees. Stock grove centers and bounding height remain; their
near art now shares the detailed branched poplar model and their distant art
uses the same portrait mesh. Existing detailed stems and art are retained.

8,106 additional meadow candidate poses are baked from map-protected
station offsets; 6,607 distinct accepted instances were observed in a
full-route native streaming sweep (5,773 real grass clusters, 834 textured
leafy shrubs). Dense, irregular low grass groups lie outside the carriageway
and blend toward raised natural banks; shrub groups never become obstacles.
Shoulder placement lands on the exact shared road support triangle. Projected
utility wire paths and post footings have positive buffers. Near detail is
split into 34 m batches with existing engine visibility rejection, 86 m
grass range, 152 m shrub range, and no per-instance timers or collisions.
Both new vegetation meshes are shared (83 triangles per curved grass tuft).
The same native highway camera increased from 129 draws/172674 primitives to
137/197476, resolution 1280x720 and scale 1.0, 4x MSAA software Compatibility.
This is not a phone performance measurement.

Second pass `qa/yozgand_meadow_art_test.gd`: 13218/13218,
108/108 actual floor support rays, 3172 left/3435 right distinct poses.
Existing full district route: 1131/1131. Cable envelopes checked for 314
existing stock stems and 151 authored trees against 447 spans, no overlap.
Regenerate added meadow manifest with `python tools/bake_country_meadow.py`.

## Code37 orchard margins and shelterbelts

A second deterministic planting recipe puts spreading orchard crowns in side
gardens and groups taller poplars at cultivated margins. These are illustrative
trees, not a reconstruction of individual local holdings. The recipe uses the
existing mapped building and crop envelopes, avoids wooded and wet polygons,
keeps entrance-facing walls open and preserves the historic quiet stretches.
New roots range from 18.80 to 75.52 m off the road centerline, at stations
1.482–6.505 km. The 130 trees (98 broadleaf, 32 poplar) append to the earlier
63-stem planting; no existing plant, field, terrain or road geometry is moved.
They reuse the same mature leafy meshes, bark, cutout artwork, distance
portraits, spatial instancing and local wood collision registry. There is no
new tree texture, new per-tree scene node, global frame update or renderer option.

Native route regression: 1,529/1,529 support rings identical to the control,
4,381/4,381 assertions; 314 stock plus 281 authored tree envelopes against
447 overhead-wire spans, no intersection. This is not a device FPS test.
