# LR-060 · Plan-sized empty family-01 cattle-shelter prototype

**Isolated product source, physical proof pending.** Stacked only on [#59 `b7ee146`](https://github.com/Khayom1/orom-game/pull/59) with its dry named-family footprint witness. Derived plan identifiers match [#61 `2618c9a`](https://github.com/Khayom1/orom-game/pull/61): existing `bog_home_01`, `bog_family_01`, caretaker record `bog_mavluda`, group `lr060_bog_family_01_cattle`, enclosure `lr060_bog_family_01_cattle_shelter`, adult/calf IDs ending `_01` and `_02`. These are **plan metadata only**. Player-operated sample stations do not grant livestock or active ownership. No animal, placement hook, actual keeper, production save flag, global inventory, LAN packet, herd data or facility elsewhere is changed.

The original static geometry uses existing cedar, stone and roof materials and no downloaded art. It keeps surveyed 4 × 3m net stall (x[-293,−289], z[753.2,756.2]) and adjoining 8 × 6m net yard (x[-295,−287], z[756.2,762.2]). The stall-to-yard line is x[-291.9,−290.1]. Each two-leaf gate retracts inside the stall width and preserves at least 1.8m nominal net centre passage; both body Sweeps are guarded against the player, NPC/layer‑4 and vehicles. No per-post collision or autonomous processing when stationary. Open front/back passage, dry floor, ventilated roof and separate adult/calf forage, covered water and yard water locations build the empty scenario. Exact units are finite **game-prototype amounts**, not animal feeding guidance, farm replication, or welfare compliance. Transfers require the exact empowered local player, physical range and fresh state; no auto refill. There is no persistence adapter.

The separate adult/calf adapter rehearses the west yard at x≈−293.55 on its own review branch; the two prototypes are **not** run together yet. East yard water fixture has no shared path code. Coordinates and operator IDs alone are not a claim of suitable physical animal occupancy.

## Proof to collect

Run under pinned Godot 4.6.3, fresh settlement meshes and a private external HOME. The test re-verifies actual Main terrain/collision clearance before adding its disposable shelter. It must open/close the real passage through normal inputs, reject an occupied closing sweep and reverse for a late obstruction, enter by walking no jump, use finite separate stock stations and physically reach the yard water point. Assert preserved roster, wild herd, immutable snapshot copies, no activated animals, and finite meshes/colliders.

```sh
godot --headless --path . --audio-driver Dummy --script res://tools/bake_settlements.gd
godot --headless --path . --audio-driver Dummy --fixed-fps 60 --script res://qa/lr060_family01_stall_test.gd
```

Seasonal husbandry context: [IFAD Tajikistan](https://www.ifad.org/en/w/countries/tajikistan) and [FAO Tajikistan appraisal](https://www.fao.org/fileadmin/templates/tc/tce/pdf/Appendix_7_Tajikistan_Appraisal.pdf#page=55); physical dimensions are #61 game-design constraints, not husbandry requirements. No deployment, release/device claim, or ownership/persistence acceptance from this source alone.
