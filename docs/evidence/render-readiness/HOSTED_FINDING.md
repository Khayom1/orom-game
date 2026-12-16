# Hosted Village readiness finding · 2026-12-16 03:14 UTC

[Run 49707627329](https://github.com/Khayom1/orom-game/actions/runs/49707627329), attempt 1, exact source `0b6d546d350f79f8edf4bc79aa4f9370d9d02b6e`. The focused Mobile/Vulkan diagnostic reproduced the village readiness failure at the original 90-second gate. This was X11, Godot 4.6.3 and llvmpipe, not Android. It is not a complete ABBA or gameplay test.

- Real viewport readback 2340×1080 and coastline readiness passed (41.691 s).
- Bogiston's site assembly ceased blocking by 15.501 s. Terrain work last blocked at 69.308 s; final queues and worker were idle, the backdrop ready, 137 terrain cells resident.
- At 90.007 s only `decor_pending` was blocking (185/189 observed frames overall). Six decor cells had settled; active cell (-5,10) progressed through trees into grass, cursor 59. This is observed frame-limited progress, not a stuck worker or proof that fog itself is expensive on the A35.
- [Raw native report](hosted-village-native.json): 45948 B, SHA-256 `4007ed7bac71877daa8e61be7bef91a817aaa9d876012376f222d481751b830b`. [Verified original ZIP](https://github.com/Khayom1/orom-game/actions/runs/49707627329/artifacts/16956979823) SHA-256 `ba6eaaf4aa4855db4dc1df202e669323c5679053cc769fa9c060a9c60c4ffe6d`, all members CRC-checked.
- Audio retirement and tracked/source/prepared/backend integrity checks passed. Godot returned 1 due to the village readiness check. Neither the approximate 10–20 FPS seen on the owner's phone nor improvement on that device can be deduced from this result.
- Next scoped target: reduce per-cell decor scheduling/work at low render cadence without changing the 90 s/1500 ms gate, geometry, vegetation, collisions, or regional detail. Coordinate the shared `game/rural_world.gd` path with [Terrain PR #7](https://github.com/Khayom1/orom-game/pull/7); that PR already implements vegetation visuals, which this diagnosis does not replace. Keep full Android, ABBA and device checks separate.
