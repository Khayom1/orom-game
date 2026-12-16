# Phone map redraw: cache static samples, not live navigation

LR-005, LR-010, LR-022/023 (mobile CPU work), LR-024/025 product foundation. Stacked on draft [#10](https://github.com/Khayom1/orom-game/pull/10), exact base `f4f1f767e415cde1a6f79e48e3cd667a95d38383`. No change to input behavior, map artwork, road topology, graphics quality, network/location data or phone refresh schedule.

The ordinary phone refresh updates MapView at roughly 4 Hz and queues a redraw even with a stationary player. With the map zoomed to the complete district («Ҳама»), the old draw path recomputed up to 368 deterministic height and biome samples per redraw. It also rebuilt the same surveyed route during refresh, pan and zoom. This change memoizes only exact results:

- **Terrain tint**: one lazily populated `PackedColorArray` per MapView, fixed to the 96 m district grid (16 × 23 = 368 Color slots, 5.75 KiB RGBA payload before overhead). Transparent marks an uncomputed color. Reads only the immutable layout. The array is reclaimed with the map; no unbounded per-coordinate cache.
- **Navigation**: one immutable route array keyed by the exact player and target `Vector3` endpoints. A changed endpoint replaces that entry, including moving a target without changing its ID. Zoom/pan transform the same world coordinates; markers, current heading and other data continue to refresh. Clearing the view does not share caches across phone instances.

## Native before/after

Exact same observer, initial pixel dimensions 480 × 668, real MapView `CanvasItem._draw` used by the phone, official pinned Godot 4.6.3 on Linux x86_64, **headless**. Actual CPU time for canvas-command submission, not rendering time or Android FPS. The repeated updates use the real refresh data flow but run back-to-back, not at a 4 Hz paced benchmark. The two measured blocks were base first, candidate second. Each summary below uses the unrounded raw microseconds ([base](evidence/source17/phone-map-before.json), [candidate](evidence/source17/phone-map-after.json)).

| Map workload | Count per version | Median before → after | p95 before → after |
|---|---:|---:|---:|
| Warm full-district stationary refresh, with selected inland route | 48 | 10.982 → 1.177 ms | 11.949 → 1.644 ms |
| Pan with moving player and selected route | 24 | 10.659 → 1.389 ms | 13.247 → 1.749 ms |
| First complete district redraw | 1 | 17.110 → 16.358 ms | not estimated |

Same four view states (including projected marker positions), real touch selection, zoom anchor, pan and follow coordinates. All 368 original sampled colors were exactly equal. Stationary route identity and moved-player/moved-same-ID-target invalidation passed. No pixel reads were obtained: locally staged Debian Xvfb could not start its private Unix sockets. The headless renderer setting printed by the engine does not imply it rendered pixels or ran a GPU.

[Native phone regressions](evidence/source17/phone-map-phone-gates.json): 50/50 phone, including the original physical phone-ray opening of Maps, and 33/33 lifecycle, including destruction of the phone/UI and retirement of the watchdog. No engine errors or resource leaks reported. The native asset import is unchanged and reused from the previous checkout.

## Reproduce

Copy only the observer to a detached base for a paired run. Use the project-pinned native import/engine and keep the two JSON results.

```sh
godot --headless --path . --script res://qa/phone_map_redraw_test.gd                    # base
godot --headless --path . --script res://qa/phone_map_redraw_test.gd -- --candidate    # candidate
godot --headless --path . --script res://qa/phone_test.gd
godot --headless --path . --script res://qa/phone_memory_lifecycle_test.gd
```

For screen evidence, run that observer without `--headless` on a supported display and compare the four 480×668 image payloads and hashes. The draft intentionally suppresses duplicate full Android/soak CI; that is **not** a pass. Review this and its parent patch in a real combined-source commit with all unchanged gates. Still open: actual image/frame review, Android candidate, physical Galaxy A35 5G test and LR-022's fog/village performance. No APK was promoted.
