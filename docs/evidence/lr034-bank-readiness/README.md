# LR-022/034 · Don't repeat bank reach readiness during one main-thread slice

Exact base [#30 `e9421b6`](https://github.com/Khayom1/orom-game/pull/30). The [hosted Mobile/Vulkan diagnostic](https://github.com/Khayom1/orom-game/blob/b2055f1244b645fa33a1140df3ba24a2a065dee7/docs/evidence/render-readiness/HOSTED_FINDING.md) observed general decor pending at the 90-second village deadline on Linux llvmpipe. #30 already has #12's separate worker for general rural decor. This patch addresses the separate riverbank rush/pebble path. It neither changes the deadline nor claims to solve that archived failure.

A bank's six collision-support probes no longer repeat for each of up to six steps in the same synchronous main-thread call. The normal readiness callback reads TerrainStream's existing physics bodies. It doesn't advance the stream, mutate ground or yield. The cache contains one index within the current call only. New calls always sample current support and the finalizer clears the memo before any further work, since attaching a child can emit synchronous signals. The extra actual planting-point check and all existing limits, deadlines, cancellation, plants, positions, colors, weather, and LOD are unchanged.

Native evidence is pending. Reproduce with a fresh bake, an isolated fake home and matched Godot 4.6.3:

```sh
python3 -B tools/rural_assets.py --check
godot --headless --path . --audio-driver Dummy --script res://tools/bake_settlements.gd
godot --headless --path . --audio-driver Dummy --fixed-fps 60 --script res://qa/rural_banks_test.gd
godot --headless --path . --audio-driver Dummy --fixed-fps 60 --script res://qa/rural_bank_readiness_profile.gd
```

The added fixture drives the same streamed Main creek observations at two prescribed scheduler deltas (20/60 Hz), using real collision-backed support, with a negative control for support dropping between calls and when an attachment emits. Copy the exact same fixture into the baseline. Compare complete placement/material-record hashes, native instance counts, raw update timings and actual provider call counts. Bank timing is a headless CPU-work proxy; neither a rendered frame nor Galaxy A35 performance. No shipping or automatic deployment.
