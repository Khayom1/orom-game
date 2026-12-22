# H18/#134 — siting is not a drop-in mesh swap

**Decision: do not mount in production; candidate C is a fitted test parcel.** This optional QA overlay does not modify the town, original roads/terrain, NPC keys or saves, and does not adopt a coordinate for Ёзғанд. Plans use local coordinates. No full-game visual, physical phone, navigation AI, commuter route, or resident reassignment is claimed.

Use the exact OROM terrain source and H18 assets from the housing feature branch (asset publication 23c7e6e5447dfe2d758544eefd8c2c0aaa3ee7c5). The runner creates its own temporary project; it copies the unchanged district and terrain streamer, extracts the original deterministic tree sampler, and imports the actual shipping H18. It uses a textureless material on actual generated collision terrain. Nothing is written to the game checkout by the runner.

    python qa/panj_h18_trial/run.py --game /path/to/orom-game --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 --out /tmp/orom-h18-results

Prerequisites: Python 3, Godot 4.6.3, dry-run assets H18 inside the feature checkout. Physical terrain/grade outputs are deterministic here to approximately 0.01 m; scheduling and actual active humans can vary. A capsule is spawned once at the real road, moving continuously with physics from there; passing the script means diagnostic execution completed, *not* acceptance for placement.

| QA observation | Valley site A | Tree/grade-screened alternative B |
|---|---:|---:|
| Parcel centre of house origin (x,y,z), trial only | -145.901,46.370,1071.982 | -102.313,48.446,1091.907 |
| Native terrain relief across 25×31 m parcel | 0.669 m | 2.395 m |
| Worst bare void beneath existing slab | 0.486 m | 2.213 m |
| Bare gate step from terrain | 0.114 m | 1.094 m |
| Approach, road centre to gate | 27.13 m | 11.13 m |
| Approach mean / maximum grade, terrain rays | +4.07% / 13.75% | -3.36% / 7.93% |
| Existing tree centres within parcel | 2 | 0 |
| Tree centres within 1 m of approach | 0 | 0 |
| Bare walk vs fitted walk, 9-waypoint road→elder room | 2/9 vs **9/9** | 2/9 vs **2/9** |

The initial survey inspected 1,701 roadside placements after basic protected-region filters; 1,331 passed road/stream clearance at the coarse sample positions. A second survey required a 2 m buffer from deterministic tree centres at the lot and its approach, and no slope over 8.0% on a straight approach under the analytical sampler; 86 remained. These screens are design constraints, not an exhaustive search, code compliance standard, or proof that the whole planned village fits here. The top candidate from each pass was physically tested against the production WorldStream. Each lot had 3,213 half-metre-grid ground rays plus two control hits; no support ray missed. World bounding boxes, yaw, tree positions and physics ticks are in the captured JSON reports.

The temporary full-size sub-slab and 1.6 m-wide ramp exist ONLY within the second run of each trial. At A a 0.546 m sub-slab extends 0.06 m below the lowest ground sample; a 3.35 m ramp at 2.69% bridges the gate. It does not remove two established trees or overcome the 13.75% approach grade. At B bringing an entire plot up requires an implausible 2.273 m slab and the same short ramp would be 27.88%; it fails the walk. Do not delete vegetation or change terrain to make either appear production-ready.

No nearby existing settlement parcel, civic building, or authored world landmark was knowingly repurposed; the layout sampler excludes current village regions (plus buffer), authored landmarks, stream banks and road lanes. In the original isolated trial, NPCs, actual vehicles and dynamic wildlife were not simulated; no save migration was attempted. For the later sampled full-game result, see below. Next use a **whole-village** fit to choose an access spur and naturally terraced lots together, then sample collision and resident navigation in the fully provisioned game, rather than extending the road by guessing individual coordinates.

### Optional full-build dependency recovery

The normal live character-animation URL served 1,379,596 bytes for the female animation instead of the pinned 1,379,516 bytes. Do **not** accept newer bytes or relax the verifier. All three original animation entries were recovered from the manifest's versioned release and validated against the game's original sizes and SHA-256. If needed in an isolated full game checkout, use `python restore_animation_inputs.py --game /path/to/orom-game` followed by that checkout's normal `python tools/fetch_character.py`. The terrain-only trial does not need this step.


### Road-aligned third trial: viable individual pedestrian route, not yet a village plan

A third grid sweep added ±30° and ±60° oblique placements, denser roadside positions (8 m), and larger setbacks. Of 10,125 arrangements outside the initial protected-areas mask, 100 passed coarse terrain, stream, road, no-tree and approach screening. The best scored **candidate C** (candidate, not an adopted home/village coordinate) is at house origin **(-121.560, 46.448, 1099.071)**, yaw 0.240526 rad. Whole-lot world AABB x **[-137.059, -105.423]**, z **[1074.805,1110.824]**. Original straight road-to-gate length 39.22 m; mean -0.74%, steepest 2.56%. All 3,215 prescribed native surface probes hit. Across the lot, native relief was 0.906 m. The unchanged lot had a 0.723 m worst underside gap and 0.503 m raw gate rise; the unaided capsule stopped at the threshold (2/9). A short generic fitted ramp still stopped at the same point (2/9). A longer straight ramp solved the gate but its reoriented approach interfered with two existing trees’ 2 m buffers. That orientation was rejected.

**Successful fitted alternative:** turn the 1.6 m wide × 10.4 m ramp toward the road, with 1.6 m of level landing across the gate; trial ramp slope **2.85%**. Original terrain is not changed. Native road-to-ramp-toe approach **28.55 m**, max grade **2.51%**, mean -0.18%. A removable **0.783 m sub-slab**, buried at least 6 cm at the lowest sampled ground, closes the original void. The long approach and ramp centreline avoid all sampled native tree centres by at least 2 m; none in the lot. Starting once on the valley-road centre, the physics capsule walked **10/10** waypoints to the elder's ground-floor bedroom. This trial does not assess the appearance of a permanent plinth or establish a village road, parking, school commute, address, production save, or housing assignment. The straight 39.22 m gate route remains reported separately, not substituted for the fitted access.

### Repeating the full game smoke

Provision a separate OROM checkout with its normal licensed visual, wildlife, character and generated audio assets and the three exact H18 files; the optional recovery helper above handles the upstream character-animation mismatch. Run:

    python qa/panj_h18_trial/full_run.py --game /path/to/fully-provisioned/orom-game --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 --out /tmp/orom-h18-full-results

The full runner works in a disposable copy with isolated user-data directories. It imports assets, runs the game's normal import configuration and 48-settlement bake, and starts the real **game/main.tscn**, not a preview plane. Only the test SceneTree mounts the house/foundation. The real player is used as stream observer and moved away from the survey; the walk uses one physics capsule and is not a controlled-player, visual, physical-Android, or full-day NPC test. Headless full-main A reproduced the 9/9 fitted traversal and both tree conflicts. Results have not adopted either coordinate into the normal game or altered NPC saves.

In **full production main, headless**, C also passed **10/10** in 1,144 physics ticks (~19.1 simulated seconds) with the same support and grades. Thirty-nine observations of active `orom_human` actors counted 12 distinct current scene nodes; none entered this lot; the closest observation was ~909.5 m from its boundary. This is a short observation, **not** proof that the home has occupants, a route to either school, or zero future conflicts. See `results/full_rotated_aligned.json`.

To detect regressions in numeric support, the physical route and tree clearance without conflating a diagnostic with approval, use `python check_results.py /path/to/runner-output`. The bundled captures also run as `python check_results.py`.
