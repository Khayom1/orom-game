# Finish ready terrain stages within the existing frame budget

## Actual defect and evidence

The original render-budget run [49622827512](https://github.com/Khayom1/orom-game/actions/runs/49622827512)
on exact verification commit `a34ca550146573b947de93f51c77feb9a98f6cd6`
completed its first four coast-region blocks and 240 ordered rendered intervals.
It then failed the unchanged 90-second readiness check for the village region.
Its complete all-eight-block contract correctly failed. All original 47 artifact
members and the failed report remain preserved; this is not a completed profile.

The first region took 73.369 seconds for 74 real worker jobs. The next region
completed another 88 jobs during its 90-second window and still had 46 queued
cells and a finalization in progress. There was no worker error or discarded
job. The maximum recorded main-thread finalization stage was only 0.410 ms;
the most expensive individual worker took 261.56 ms. These observations do not
identify every source of frame delay, but they expose the cost of the current
scheduling policy: mesh construction, shape construction and attachment each
require a separate process frame, followed by another frame before the next
numeric worker can start. A slowly rendering device therefore adds avoidable
display-frame latency to every terrain cell, even when the actual ready work
would fit well inside the existing budget.

The source parent is production candidate
`1623660a19dc18c3d4eec63dd885897c747f25a2`. Earlier failed local observations and
the separate headless readiness diagnostic remain valid only for their exact
sources and conditions. No original deadline, warm frame, sample or image
assertion is removed by this patch.

## Product change

`WorldStream` now advances at most the three remaining main-thread stages of
one completed numeric job while their cumulative work is below the existing
2,000 microsecond soft budget. An expensive native operation is still not
preemptible: its real overrun is recorded, and another stage is not started
after the budget is exhausted. Coverage updates are included in the measured
batch. The old individual stage metrics remain unchanged; three additive
metrics record the maximum batch duration, maximum stages attempted, and
over-budget batches.

When the cell is finished and time remains, the same single worker may start
the next numeric job in that process frame. There is no second worker, larger
queue, forced readiness, reduced detail radius, lower geometry resolution,
collision removal or whole-map eager loading. The unchanged 384-cell and
240-physics-cell limits, observer/pin union, hysteresis, legacy exclusion,
mesh data, topology, materials, heightmap construction and next-physics-step
readiness rule remain in place. Invalidation still discards an obsolete cell
before its next stage. Shutdown still joins the worker and frees pending state.

## Required native verification

The new `qa/stream_finalize_budget_test.gd` uses the real production stream,
worker, original terrain height functions, meshes, native HeightMap collision
and resident legacy geometry. It observes the same coast and village positions
as the original full-scene renderer. A disclosed 10 FPS process cap creates a
repeatable low-cadence functional stress case; it is not a fixed-fps clock
override and does not measure Android, GPU or physical Galaxy A35 performance.

Both original 90-second region readiness limits and 1.5-second stability windows
are retained. The observer records all per-process progress samples, actual
wall times, full resident counts, native support and a deterministic hash of
every final mesh array, cell/LOD/physics identity and backdrop. Identical old and
new fixtures can therefore compare real loading latency and require identical
final geometry, without assigning queues, worker completion, cell state or
physics readiness. The baseline does not need a new runtime helper or metric.
The fixture's independent 195-second watchdog is bounded by a 210-second native
invocation and five-second cleanup grace.

All existing native stream, walk/travel, seam, boundary, water, save and LAN
checks remain required for integration. The original full-main Mobile experiment
must still complete all eight blocks and original screenshots on the eventual
candidate. It remains necessary to assess frame pacing and slow individual
native resource operations; batching cannot guarantee a 30 FPS phone result.

**At this source checkpoint the new GDScript has not yet run.** Source review
and publication are followed by exact-source native verification. No reduction
in loading time or preservation of runtime behavior is claimed from this text.

## Watchdog ownership before the first native attempt

The observer owns a one-shot `Timer` node with the same 195-second deadline,
then explicitly stops and frees it and advances two normal process frames
before exit. This prevents an outstanding anonymous SceneTreeTimer from
contaminating the strict no-leak gate, a teardown risk observed in a separate
phone fixture. No stream runtime, readiness deadline, assertion, source
comparison or process limit changes. Neither streaming phase has run yet.
