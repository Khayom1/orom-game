# Native world-route baseline and matched future comparison

## Exact ordinary run, LR‑031 / LR‑034 / LR‑038

[Source d5629e836913caed12db935b06205746406b8134](https://github.com/Khayom1/orom-game/commit/d5629e836913caed12db935b06205746406b8134), tree `684ec07d1f78f0872c83c2328a7539cebdb73599`, observed 2026-12-16 03:50:38–03:51:04 UTC. Ordinary assembled game, normal audio code, AI, weather, save/physics active, no inspection mode, one disclosed relocation after measuring coast startup to focus the route rather than repeat the already-tested shoreline. Production key input and movement after that. Fresh private XDG/user storage only. No fixed timestep, sleep padding, FPS cap override, skipped frame stalls, device or customer data accessed. Input assets were reused from the verified prepared checkout and 217 imported texture headers and 20 rural asset-manifest files passed before the run.

Official Godot 4.6.3-stable build `7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3`, executable SHA‑256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`, Linux x86‑64, headless, Dummy audio. The project describes Mobile configuration; this run emitted no GPU/display timing. Exact fixture SHA‑256 `367111c4aa0f25eb76fbc5ff16b9da8f8a5de8fba16a4f586b7c461150f7b099`; [raw native report](d5629e8.json) SHA‑256 `27eb36bc54302b7ac5b374270adf06b36db83991dd5eebeeb20cfe8b2adec70a`; [actual log](d5629e8.log).

| Measurement | Observed result |
| --- | ---: |
| Main initialized / original coast ready | 2.619s / 3.525s |
| Bogiston site + ground ready after relocation | 0.683s |
| Actual walk from 760 toward 802 | 41.710m, 18.671s, two terrain cells |
| Real floor ticks / native contact probes | 1069/1069 / 35/35 |
| Headless process-loop intervals | 288 |
| p50 / p95 / p99 | 48.906 / 149.015 / 223.187ms |
| Loop stalls above 100ms | 56 |
| Peak sampled engine-static bytes | 262,401,167 |
| Peak estimated stream array bytes | 4,559,868 |
| Peak resident / physics cells | 141 / 14 |
| Peak active 3D physics bodies | 46 |

All 10 native acceptance checks passed, with no swimming, position snap, shutdown leak or source mutation. The intervals capture real host process pacing with ordinary subsystems, not Android compositor/presentation, GPU execution, A35 performance or battery/thermal data. Peak engine-static/stream bytes are sampled engine counters, not total RAM or process RSS. These timings are a matched same-host reference with disclosed observer sampling, not proof of efficient gameplay or studio-quality visuals.

## Replay and comparison

Use pinned Godot with actual verified project assets in an isolated worktree. The fixture refuses nonempty app user storage. Set XDG data/cache/config to a fresh scratch directory; set `OROM_ROUTE_FRESH_HOME` to that same absolute XDG data path. Then run the exact [QA fixture](../../../qa/world_route_native_test.gd):
```sh
godot --headless --audio-driver Dummy --path . --script res://qa/world_route_native_test.gd
```
Retain `build/world-route-native.json` and the native log separately for each exact commit. Use [the comparator](../../../qa/compare_world_route_native.py) with the same fixture file, fresh storage and equivalent same-host setup; it checks raw nearest-rank percentiles/stalls, source hashes from both commits, actual contacts/route and sampled peaks. A chosen engineering budget can be applied with `--max-p95-regression-ms` and `--max-engine-peak-growth-bytes`; no arbitrary package or physical FPS threshold is inferred. Five offline receipt tests plus exact-commit self-check passed. The self-check repeats the same file on both sides solely to validate the comparison implementation, not to claim a second engine run or an improvement.

For the forthcoming north ridge, first repeat the unchanged Bogiston route on the exact expanded commit to watch for regression away from the new district. Separately require the new ridge's authored travel/streaming and interiors/animals acceptance. Do not substitute a different path for the matched comparison or present a new route with no comparable baseline as a speedup. No APK config, key, workflow or existing product branch was changed.
