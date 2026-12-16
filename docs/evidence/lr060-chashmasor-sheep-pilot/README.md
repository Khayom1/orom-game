# LR-060 · Chashmasor dam and lamb pilot

This private-in-game QA fixture is intentionally absent from the default `Main` paths. It adds no runtime world spawn hook, route change, household grant, permanent property, automatic consumption, costs, or save/LAN changes. Two specifically planned identifiers are used only inside one QA instance: `lr060_cha_family_02_sheep_01` and its linked lamb `lr060_cha_family_02_sheep_03`. The second planned adult is not activated. The animal is fictional and all distances, behavior and tokens describe the simulation, not husbandry guidance.

## Pinned material

| Input | Exact reviewed commit / blob |
| --- | --- |
| [#87 empty native yard](https://github.com/Khayom1/orom-game/pull/87) | `0193be9f3a7395287d64d48fa9cf8b75155dcd79`, original three added files unmodified; 17/17 historical native gate |
| [#65 independent original art](https://github.com/Khayom1/orom-game/pull/65) | `ae8581bbf07c20c18f6a54c587b744b28b272768`, only art blob `b410479c73e26c897fd348dd388dc5eb7dec23be`; original 65/65 exact retained art fixture not represented as this pilot's result |
| [#61 inventory plan](https://github.com/Khayom1/orom-game/pull/61) | `2618c9a357dc02066c126d130999efbb51bd38a7`, only public plan blob `392302a76c852f7898ad32c9024c558e229bc2d2` |

The mover uses native [CharacterBody3D ground snapping and collision](https://docs.godotengine.org/en/4.6/classes/class_characterbody3d.html) plus [direct space queries](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectspacestate3d.html) for a larger current and prospective art envelope, floor contacts and fixed bounded route. The exact existing Pen continues to control permission and movement protection for the physical gate; it is not patched, opened by the animal, or bypassed.

## Source path envelope preflight

Sampled each authored straight segment and the preceding shortest yaw turn at 101 subdivisions. Project each oriented body's half-extents onto the two local floor axes, and compare the maximum separating-axis gap to the fixed gate-sweep rectangle, each station footprint and, where the body reaches the indoor overlap region, the side-wall inner edge. An initial authored adult route violated the gate clearance (−0.019 m) and had inadequate turning width by a wall (0.019 m), so only the adult pilot spawn, approach and turning waypoints were adjusted; no foundation, fence, gate, station, path, collision margin or test was moved or weakened. Revised adult conservative horizontal minima: gate 0.155 m, stations 0.119 m, side wall 0.145 m, before applying the 0.055 m dynamic probe expansion; unmodified juvenile controls: 0.488 m, 0.092 m and 0.167 m. This analytical check does not cover full native motion, gait floor contact, two-body scheduling, rendered clipping, player yield or device use.

## Reproducible acceptance

Use the approved exact-source/cache receipt and fresh original-equivalent bakes. In one isolated Godot 4.6.3 native slot execute `godot --headless --path PROJECT --script res://qa/lr060_chashmasor_sheep_pilot_test.gd` and retain real exit, verbose checks and log hash. Require a verified existing village with actual clipped ground collision, no default animals from this pilot, correct named pair only after valid source and native spawn checks, rejection of a mutated dam link and temporary hidden obstruction, and grounded render stages. Require the player to use ordinary W, unchanged context gate/water/feed, physically safe player yield, fixed finite demo stock, walking the covered floor and round trip, geometry-derived body/stock/gate distances, bounded movement with visible hooves, normal player exit and closure, and the four prior pasture IDs plus old home links unchanged. Fixture test contract is additive; rerun the exact original empty-yard gate separately. A skeleton/pose-only run, authored catalog, spoofed stock count, or script parser alone does not count.

**Source review draft; exact native evidence is not yet attached.** No decision about inclusion in ordinary gameplay, persistent ownership, hardware performance, signing or release.
