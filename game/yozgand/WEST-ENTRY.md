# OROM / western Yozgand arrival: detail pass

Baseline: published 6a2cfdaf547702d1326ca84e9d5bbdb3a91e43fd plus frozen south-lane art. The only changed runtime file is `assets/yozgand_real/exterior_kit.gd`. Apply `evidence/west-entry.patch` to the south-finish checkout, not directly to older baseline. No push from isolated authoring checkout.

Coverage: a curated seven-envelope list of existing closed exterior game envelopes near the western spawn at local x/z (-150, -18): five dwelling shapes and two utility shape candidates, in a roughly 59 × 42 m review window. Neither a change to the 20 authored enterable interiors, nor a statement of the designs of these real-life buildings or residents.

- High-view long foreground facades now have more distinct braced timber/drip edges, narrower replaceable rails and restrained existing limewash families.
- Short utility silhouettes received projected rain hoods, not domestic furnishings or new doors.
- The two folded visual wings at the existing game-side opening stay outside its center envelope and parallel to the existing boundary. They are not interactive swinging gates.
- Selected attic cutouts have a deeper-looking recessed sealed grille, shaped little plaster pediment and sill. Exterior shell and source roof face/height are not cut through.
- All new dimensions remain visual and sit in the previous near-decoration batches; no new material, texture, collider, terrain cut, approach, waypoint, or map feature.

## Inspect and reproduce

Stock-level QA cameras capture eye-height at the actual spawn, roadside view into the marked opening, and neighbouring gable. Matched native software render, not an Android handset or an artistic 90+ rating. Focal angles only, not acceptance of the whole village.

```sh
godot --headless --path . --script res://qa/yozgand_all_sides_frontage_test.gd
godot --headless --path . --script res://qa/yozgand_shell_collision_hash.gd
godot --headless --path . --script res://qa/yozgand_west_open_gate_test.gd
```

Matched actual-level captures: `evidence/before`, `evidence/final`, and `orom-yozgand-west-entry-ab.jpg`: Godot 4.6.3 Forward Mobile software Vulkan at 768×480. The same native cameras and lighting were also rendered in GL Compatibility. Both renderers show 444 additional visible triangles at each chosen view, while Forward Mobile draws stayed 27 / 27 / 23. These are render workload/culling measurements, not handset FPS. Exact change: +470 near triangles, +944 uploaded vertices, unchanged 249 surfaces, unchanged base triangles and ground collision; reused all textures. 145 frontage and 40 approach rays pass. Across the central 3.80 m game opening, 63/63 probes clear before and after; a wider sweep meets the original boundary posts, not a new obstruction. Exact ordered native collider geometry for 127 cells matches the baseline SHA-256 a3c7fd66e0921be260f0816f6cdf3fab339027c0a16a289aec156185eb447a42.
