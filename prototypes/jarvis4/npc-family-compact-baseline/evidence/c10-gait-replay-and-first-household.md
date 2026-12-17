# C10 gait technical fixture and first-household scope

The exact [fictional production roster](https://github.com/Khayom1/orom-game/blob/a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e/assets/population/roster.v1.json), blob `7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0`, keeps first review target `bog_family_01` distinct:

| Canon actor | Age in fiction | Work status |
| --- | ---: | --- |
| `bog_rustam`, Рустам | 38 | R7E review archive saved; R9 eye/skin locally checked; overall art held |
| `bog_mavluda`, Мавлуда | 36 | No approved model |
| `bog_family_01_n01`, Маҳина | 12 | No approved model |
| `bog_family_01_n02`, Меҳрзод | 8 | Age-shaped fit work pending; C10 is **not** this 8-year-old character |

C10 is a generic approximate age-shaped technical control, not an actor identity. It demonstrates separate fitted shape and gait without assuming universal adult scaling. Original authoring parameters for this test: walk 0.90 s/cycle at 0.90 m/s, 0.81 m per stride, 0.405 m per step, and idle 3.5 s. These are asset parameters, not age physiology. All 53 exact ordered joints and 918,812 source geometry/weight/bind bytes retained; only clips were appended. Exact GLB **1,101,272 B**, SHA-256 `5c3e734335f6c12d49b8dae69a7273a335a2f59bf2f1aa0c98508f075de93449`. The underlying body and archive are not published with this note.

## Independent Godot 4.6.3 replay

The matching and intentionally mismatched native JSON receipts replayed byte-for-byte independently. Both ran 476 assertions including the **expected** outcome for that control. Direct sampled weighted plantar regions (752 vertices per foot) use actual skinning, not merely ankle markers; the stationary sub-test uses the predominantly weighted foot/toe subset.

| Metric | Matching 0.90 m/s | Intentionally wrong 0.70 m/s |
| --- | ---: | ---: |
| Max sampled planted drift | 0.001224 mm | 53.334 mm |
| 2 mm planted-contact gate | Passed | Correctly rejected |
| Settled floor ticks | 225 | 225 |
| Wall contact ticks | 79 | 37 |
| Capsule stop, theoretical limit 2.200 m | 2.199208 m | 2.198790 m |

At most 0.430 mm visual-only vertical offset in the reference. No model writes to the capsule, no installed physics package and no claim about slopes, turning, dynamic stride adjustments, a walk-to-idle blend, children’s real gait, or physical device performance. The [R02 garment prefit](https://github.com/Khayom1/orom-game/commit/018650241cdf9f8950a5f765d53b3d37ba21baed) is compatible by the ordered rig contract pending same-model native walk checks; its boot sole datum is initially about 7 mm below the bare reference and must be measured separately. No imagery or unclothed body included here.

**0/40 households visually and functionally accepted.** Work is detached: no main, merge, live game, world, APK or distribution change.
