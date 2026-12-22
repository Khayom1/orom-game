# Rural decoration throughput and lifetime (LR-022, LR-031/033)

This draft is stacked on `e36e9fc7004dbedf0a9ae48f85ee0e9da1a5d362` ([#11](https://github.com/Khayom1/orom-game/pull/11), which itself preserves #10's exact rural sampling). It is **not** combined renderer, Android or physical-device acceptance.

## Measured blocker and implementation

The [hosted diagnostic](https://github.com/Khayom1/orom-game/blob/b2055f1244b645fa33a1140df3ba24a2a065dee7/docs/evidence/render-readiness/HOSTED_FINDING.md) showed the original 90 s village gate waiting for decoration with completed terrain and settlement. At 90.007 s the seventh cell was still in progress. Those are slow llvmpipe frames, not the owner's A35 throughput.

Tree and grass generation now prepares the exact same placements on **one low-priority numerical worker** with at most 18 tree and 360 grass trials. It runs independent RNG and static layout queries, with no SceneTree, rendering or physics calls. Main owns all nodes, collider creation, existing per-instance mesh uploads and final publication under the original 2 ms soft frame budget and 256-step bound. Draw distance, observer/load/unload contracts, 96-slot cap, seed, transforms, terrain, grass/trees and LOD are unchanged.

Only the current generation can attach. Leaving a cell immediately releases its off-tree node/resources; any late numeric result is discarded after a nonblocking poll and no second job starts until the first is joined. Teardown joins at most that one bounded numeric job. If starting the worker fails, the same sampling executes in bounded foreground steps. The thread is additional CPU activity (alongside terrain's existing worker), so validate contention/energy on device rather than assuming it is free.

## Native paired proof

Same host, Linux x86_64, official Godot 4.6.3 `7d41c59c4`, same world inputs, uncapped observer. [Before](evidence/source17/rural-decor-worker-before.json), [after](evidence/source17/rural-decor-worker-after.json), and [forced thread-start fallback](evidence/source17/rural-decor-worker-fallback.json) retain actual reports. This is isolated native decoration behavior, not rendered FPS, whole-world load speed or 90 s hosted evidence.

| Existing test input | Original | Numeric worker | Forced fallback |
|---|---:|---:|---:|
| Checks including extra async lifetime/fallback coverage | 23/23 | 28/28 | 26/26 |
| Median main-thread submission per profiled cell (6 cells) | 16.324 ms | 1.320 ms | 15.123 ms |
| 96 completed cells, eight-observer stress, process frames | 1051 | 417 | 917 |
| Soft main-frame overruns across test | 56 | 1 | 54 |
| Worst reported main work frame | 15.573 ms | 3.226 ms | 12.623 ms |

All six historical tree/grass/LOD/collider fingerprints matched exactly on both paths; real trunk ray checks and distance unload passed. Candidate recorded 105 worker launches, 0 fallback, no worker on main and measured peak numeric job 25.573 ms on this host. The artificial start-denial QA subclass recorded 105 fallback activations, 0 worker. Immediate native-buffer cancellation retained both actual freed-object assertions; late generation discard, scene exit with an outstanding job and resource retirement passed. No threshold, reference fixture or original check deleted. The main-frame budget remains soft, not a promise of 2 ms everywhere.

[Rejected attempts](evidence/source17/rural-decor-worker-rejected.json) retained: typed QA weak references fixed a parse warning treated as error, then replacing a coroutine-based resource probe with a synchronous probe after the async wait restored immediate [false,false] weakrefs **without changing candidate runtime bytes** or waiting after cancellation. This separates the observer's resource lifetime from product lifetime.

## Verify and coordinate

```sh
python3 tools/rural_assets.py --check
godot --headless --path . --script res://qa/rural_decor_test.gd
godot --headless --path . --script res://qa/rural_decor_test.gd -- --fallback
```

The tracked runtime change is in scheduler and diagnostics, not Terrain PR #7's scene setup, shaders or meshes. Applying #7's exact `game/rural_world.gd` patch with `git apply --check` succeeded both on this draft and on its base. This is only textual hunk compatibility; full combined visual/render review remains necessary. The rural source manifest was regenerated and checked (20 entries). [Source evidence](evidence/source17/rural-decor-worker-sources.json) binds tests and original outputs.

CI suppression applies only to duplicate unreviewed helper draft jobs; it does not pass any gate. Low-cadence matched reproduction is tracked in this draft’s review. Keep the original hosted 90 s/1500 ms readiness bar, real Mobile/Vulkan capture, unchanged Android gates, A35 checks and source16 recovery APK. No merge, APK or deployment occurred.
