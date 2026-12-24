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
