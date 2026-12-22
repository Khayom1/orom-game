# Exact district sampling (LR-022/023; LR-010/024/025 foundation)

Scope: remove measured CPU work in rural height, road and water queries and the production terrain worker. This is **not** an Android, renderer or release acceptance result. Keep the source16 APK. Leave the owner inbox and the other vehicle, animal, terrain and render candidates intact.

## What changed

The old path projected against 26 road and 19 stream segments at every non-legacy height, including repeated normal and mesh samples. The new index is built once from the authored points: 12 × 16 squares of 128 m per family. Each family retains an exhaustive off-map list for skirts and normals. At the centre of each square, keep all segments within the square's diagonal plus 0.25 m of the best distance. Distance to any segment changes by at most the distance travelled, so a segment farther behind cannot catch up even if it improves by the entire radius while the best declines by the same amount. The extra margin covers rounding at this scale. No interpolation across cell boundaries is used.

The lists and their shared entries are read-only before workers run. Order, strict nearest comparison, survey interpolation, town loops, shore, wet threshold, mesh resolution, collisions and visibility are unchanged. The index retains 1,668/4,992 road and 1,095/3,648 stream references across all squares. Costs: 8,640 projections once on script load, plus the fixed index. Startup and memory overhead on device are still unmeasured.

## Native comparison

- Base: `integration/orom-continuation` at `c5e3b449689bf75137abf4770383a9775b15e519`. Candidate: this branch; exact source digests in both reports. No change in observer between samples.
- Linux x86_64, headless official Godot 4.6.3 stable 7d41c59c4 (project/Android workflow pin, not a 4.5.1 result). Verified release archive against SHA512; binary SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
- Four sequential blocks per revision, unindexed first. Near both villages, same seed and 4,096 points per block. Values are median total milliseconds per block, **not frame times**. Fixture, worker jobs and raw timing arrays: [before](evidence/source17/rural-sampling-before.json), [after](evidence/source17/rural-sampling-after.json).

| CPU path | Before (ms) | After (ms) |
|---|---:|---:|
| Road | 70.968 | 28.658 |
| Stream | 42.289 | 15.552 |
| Height | 131.107 | 62.350 |
| Six production mesh jobs combined, excluding hash time | 646.266 | 365.563 |
| Backdrop alone | 332.881 | 200.301 |

All four sums matched. All 24 paired mesh/collision payload hashes matched, covering two near settlements, the shore seam, bridge, pasture and backdrop. Independent exhaustive road, stream and water comparisons at 12,229 points **each** on main and a concurrent worker passed, including shared endpoints, width ties, wetlands, loops, bridge sites, grid boundaries and off-map probes.

The original 10 Hz process cap/60 Hz physics observer passed 12/12 **before and after**, including native ray contacts and delayed collision publication. Coast 9.403 → 9.302 s; village 15.066 → 15.385 s. Both final geometry digests are unchanged. Single run per revision: no demonstrated end-to-end village latency improvement. Peak worker job fell from 351.869 to 229.155 ms. Individual main stages stayed within 2 ms but the after run logged four cumulative soft **batch** budget overruns (max 3.177 ms; before zero). Keep these for integration review; do not loosen the gate. Original observations including all samples: [before](evidence/source17/rural-sampling-stream-before.json), [after](evidence/source17/rural-sampling-stream-after.json). [Candidate results](evidence/source17/rural-sampling-gates.json) include 13 layout and 43 world-stream checks.

## Reproduce and remaining review

Use the ordinary project import and assets preparation for existing scene tests. Here the verified source16 prepared ZIP (SHA256 `0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79`) supplied only 94 missing raw inputs, never source or sidecars. Two headless editor imports with configured textures yielded 217 cache checks; settlement bake reported 48 on both revisions.

```sh
python3 tools/rural_assets.py --check
godot --headless --path . --script res://qa/rural_sampling_test.gd
godot --headless --path . --script res://qa/rural_sampling_profile.gd
godot --headless --path . --script res://qa/rural_layout_test.gd
godot --headless --path . --script res://qa/stream_finalize_budget_test.gd
godot --headless --path . --script res://qa/world_stream_test.gd
```

For a fresh before/after, copy **only** the same sampling profile into a detached base checkout and run the profile and unchanged stream observer there first. Keep the two `build/rural-sampling-profile.json` and `build/stream-finalize-budget.json` outputs separately. Compare all payload hashes and per-region geometry, not just durations. The exhaustive test inspects the new index and is candidate-only.

Next: review and integrate the patch with other continuation work in a fresh, non-skipped combined commit. Run unchanged Android, full-scene village-fog readiness and visual gates. Profile frame pacing on the physical A35. Do not infer these results from CPU sampling or treat the helper's deliberately suppressed duplicate CI as a pass.
