# Regional architecture continuation

Extend the fitted Panj facade geometry and material profile to the actual
mapped Yozgand, western Dehbaland, and route-side exterior candidates. Do not
replace source footprints, elevations, collision shells, scene placement or
near/far visibility.

Native source-record fixture (Godot 4.8; shared constant datum only isolates
art from terrain):

| Region | Buildings/candidates | New fitted windows | Fitted doors | Near triangles before → after |
|---|---:|---:|---:|---:|
| Yozgand main | 279 | 1,520 | 279 | 182,538 → 236,508 |
| Western Dehbaland | 239 | 1,415 | 239 | 177,376 → 226,996 |
| Route candidate record set | 433 | 2,470 | 433 | 296,396 → 383,486 |

The corridor production runtime retains its separate original route clearance
validation; the 433 figure is the candidate test set, not a count of concurrently
visible or necessarily built shells. The detail includes fitted reveals, sill,
sash, glazing, threshold, latch and physically plausible finish using the
existing facade shader and atlas. Masonry coping and added fine plaster relief
reuse existing materials; no new texture files.

A real western native bake generated 33 existing near pages, same page names
and byte-identical manifest (zero bounds movement); original base scene,
collisions, mapping JSON and roads are unchanged. Near mesh draw/shadow policy
remains the original. The QA checked all 122 near groups and 5,660 fitted-glazing
vertices. The authored 20 Yozgand homes, 6 Dehbaland homes and 8 civic sites all
received material refinements, with 309 surfaces, 287 anisotropically filtered,
37 glass, 52 mineral, 23 timber and 23 metal surface adjustments. Original
maps, opacity, emission, transforms, geometry and visibility were preserved.

Native regression: **962/962** after copying the generated local import
sidecars required by all source GLB/scene files. The test explicitly rejects
an empty or unchanged native site and compares base vertices/indices/normals
and collision faces across the mapped shell regions. Run after actual import:
`godot --headless --path . -s res://qa/regional_architecture_quality.gd`.

This is headless geometry/material/resource evidence, not a street screenshot
or an A35 graphics/FPS benchmark. Near geometry is more complex; mobile
performance measurement is still required. Rebuild on Godot 4.8 using
`OROM_WEST_BAKE_DIR=/tmp/orom-regional-west OROM_WEST_DATA=res://game/yozgand/west-neighborhood.json godot --headless --path . -s res://tools/geography/bake_west.gd`
and copy only the existing near_*.scn files after checking the page set and
manifest equality.

Compatibility check with the repository's exact Android build engine:
official Godot 4.6.3 Linux binary verified against the published SHA512;
all 33 updated binary resource pages loaded and instantiated 122 mesh groups,
zero failures, in an isolated native 4.6.3 project. This does not replace a
full Android import/export test.
