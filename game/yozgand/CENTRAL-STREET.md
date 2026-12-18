# OROM · central Yozgand approach look-development

Exact source baseline: `c3941352200b39f324240befd933b00b5937e124`, facade script Git blob `c0e405621f8a68df123994e665aaf47242a3f120`. The only runtime file changed is `assets/yozgand_real/exterior_kit.gd`. A forward patch is included as `evidence/central-street.patch`. No push from this worktree.

## Different buildings with different uses in the scene

This selected west→mosque approach has seven existing background game outlines in local x/z bounds roughly [-118, -55] and [-38, -1]: three visually residential outlines and four shorter auxiliary ones. These seven are distinct from the 21 shells in the earlier south/west/east art passes. This is an authored game interpretation, not a statement about real ownership, occupancy, or architectural use.

1. A longer lime-render wall is broken up with wide shuttered sashes and one smaller higher window, aligned to useful closed-window space.
2. A narrow gable has a tighter screened panel, cut-back sill, and a sealed attic detail where the existing ridge provides room.
3. The existing enclosed yard gets nonidentical casement widths, different sills, and selective shutters. The portal treatment applies only on an existing model door; no new entrance. Gate and thresholds remain fixed.
4. Auxiliary envelopes use two lean roof/drip profiles and simple bracketed ventilator trims rather than reusing residential-style openings.

No new furniture or rooms, traffic changes, geodata edit, ground modification, new texture, material duplication or physics. Geometry and colors are part of existing near meshes at the original visibility distance. The motorway clearance, civic sites, school, north rill, night cues and the authored 20 house interiors are outside scope.

## Native verification

Godot 4.6.3 with the actual playable district level from the unchanged branch stage. Fixed camera comparisons show approach-height street, sashes, and courtyard; renders are desktop software/mobile workload evidence only, not a phone/thermal result or an artistic score.

```sh
godot --headless --path . --script res://qa/yozgand_all_sides_frontage_test.gd
godot --headless --path . --script res://qa/yozgand_shell_collision_hash.gd
```

Final before/after media: `evidence/before` / `evidence/after`, contact sheet `evidence/orom-yozgand-central-street-ab.jpg`. Godot 4.6.3 Forward Mobile software Vulkan at 768×480. Draws 36 / 22 / 31 unchanged; visible primitives +527 / +527 / +351 for the selected views. The exact 21,443 base tris, 249 shell surfaces, and 16,519 collider triangles remain unchanged; near-only mesh triangles 132,370 → 132,897. No new textures. Native physics: 145 frontage rays and 40 entry/road support rays pass. Complete native collider geometry across all 127 cells is the same SHA-256 36cc9e1bced8f068b4dce575d1ad145f83124a11843da571098a89f579c958db. Far scenery and street materials as seen in the overview remain unfinished relative to the owner's 90+ reference.
