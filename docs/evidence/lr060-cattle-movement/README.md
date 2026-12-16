# LR‑060: isolated cow/calf motion and household-corridor routine

**Isolated native fixture verified. Not attached to the live world.**
This is an independent movement and behavior package from baseline
`e9421b6f6cc0d0ed65f31fcba5396abb15728cd9` (review PR #30). Does not add
cattle meshes, animation libraries, audio, houses or persistent animals.
The registry and household owner remain responsible for real IDs,
inventory, hours, food/water resources, navigation placement,
actor loading and save/LAN authority. There is no automatic spawn.

## Source context and limits

- [FAO: Tajikistan at a glance](https://www.fao.org/tajikistan/tajikistan-at-a-glance/en) identifies cattle and small ruminants as important household-farm livestock. It supports selecting locally plausible cattle for OROM, not the number of animals in a particular village or OROM pen.
- [WOAH: Animal welfare and dairy cattle production](https://www.woah.org/fileadmin/Home/eng/Health_standards/tahc/current/en_chapitre_aw_dairy_cattle.htm) supports modeling access to water, resting opportunities and age/social needs.
- [Johanssen et al., pasture cow–calf field study](https://doi.org/10.1016/j.applanim.2024.106211) and [Nicolao et al., dam contact and grazing](https://pmc.ncbi.nlm.nih.gov/articles/PMC7750204/) support representing age differences and dam-associated exploration in a simple fictional routine. They do not prescribe OROM's clock hours, calf distances, speeds or actual management.
- [Godot 4.6 CharacterBody3D](https://docs.godotengine.org/en/4.6/classes/class_characterbody3d.html) describes the native floor/contact and sliding APIs used by the actual mover.

Game clock and weather inputs choose a forage, water, quiet rest, or
shelter goal, not just a visual label. The goal state occurs only once
the local actor has physically arrived on the collision floor; no feed
consumption, nursing or health simulation is claimed. A calf can follow
the last reached route node of a bound authorized adult only when the
expected ID, household label and authored route match. When the adult is
unavailable or loses local authority, the calf stops rather than pursuing
a cached elsewhere position.

The caller supplies an already approved game corridor graph. A validated
profile declares at most 24 nodes, 48 edges, four station indices and an
initial node. The mover duplicates route input, does not change its edges
or retarget across unauthored branches, and does not fix bad or blocked
corridors by teleportation. Retargeting mid-edge continues it or reverses
on that same edge; distinct adult/calf collision hulls use native
`move_and_slide()`. An obstructed actor yields, waits and retries on the
same edge with a bounded cadence; a moving blocker is not a license to
walk through walls. No dynamic navmesh rebuild, global animal scan or
authored animation budget change. One actor still needs a valid tested
corridor; route planning, streaming, and animal-to-animal real-map
capacity review remain separate integration work.

## Native reproduction

In the exact candidate checkout use pinned Linux Godot 4.6.3, native
GodotPhysics3D, isolated HOME/XDG and no asset imports needed for the
synthetic floor/cattle fixture:

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path . --script res://qa/lr060_cattle_mover_test.gd
```

The `OROM_LR060_CATTLE_MOVEMENT` JSON includes measured motion, blocking,
arrival, relation/capability denials, graph fingerprint and held-state
checks. The fixture has two synthetic cattle actors plus negative input
profiles, floors and a removable wall only. No rendering, breed
assertion, world persistence, physical Android FPS or signed APK is part
of this evidence.

## Exact native result

Pinned Godot 4.6.3.stable.official.7d41c59c4 (Linux x86_64,
GodotPhysics3D, 60 Hz), no asset imports, no rendered or device claim.
**20/20** passed; process exit 0 with no engine warnings/errors.

| Native witness | Observed result |
|---|---|
| Authority and real floor | Dormant unowned actuator does not move; authorized adult arrives over the actual floor, and revocation during motion leaves position/velocity stopped. |
| Relationship and age collision | Same ID/foreign household and wrong graph rejected; profile inputs are not persisted. Adult/calf collision sizes differ. Calf follows the authorized same-home adult along the declared graph; measured distance closes 8.496→2.350 m, then missing adult authority leaves calf waiting. |
| Real wall and recovery | Solid layer‑16 wall stopped the adult without marking water reached. Three bounded block/retry events were observed; removing the wall allows the same route plan to reach water on the floor. No newly authored or mutated path. |
| Game routine | The adult physically reaches forage, water and quiet rest. At night, the same adult and calf reach their distinct assigned shelter anchors. |
| Motion/immutability | Maximum sampled per-tick displacement 0.021671 m, no invalid position or exit from the declared fixture bounds, and unchanged authored graph/anchor fingerprint. |

Exact SHA-256 fingerprints:
- Native console: `9fce941c98137090c54a80b2ff8fdd27ce62fbd3d6bde8fccac1c0ddffb4852b`.
- Authored fixture graph/anchors: `05366b71a6c518b518c19f71936c91faf5ed8a69bdf53933223908095794999b`.
- Activity: `d724f5703bf7983c01113bcbb5ffff948bc30a34ccf4b2c929941a493b3b7304`.
- Mover: `e752fe55d6059486a840fff3325ca95de66f9b5da19b8c4bca8a1dd3c7a95b54`.
- Fixture: `d728e36f4108031d043bf9c5a76f3a99441837ee26f8f2d35b94d6f3f330151a`.

No scene integrates this actor yet. Distinct cattle visuals, animal calls,
all 12 households, capacity/streaming, real-map gates, owned persistence,
LAN, Galaxy A35 performance and signed Android acceptance remain outside
this isolated result.
