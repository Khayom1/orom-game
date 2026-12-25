# Bounded, source-identical world streaming work

Source-only review against `2cac727220cb8f18a29728fa70072e355657a36e`, Godot 4.6.3.
No Android build/export and no physical Galaxy A35 FPS claim.

## Change

- Keep recently used road strips (at most 4), field mesh cells (at most 6), and mapped landscape bins (at most 2) in visit-local detached LRUs. Detached content cannot draw, run scene processing, or participate in the physics world. Retire old cells before realizing new terrain to avoid simultaneously attaching both areas after a jump. Road support shapes are reused without rebuilding their original collision triangles. Retained road strips still detach physical support beyond the original physics radius.
- Memoize the seven exact surveyed ring points; the sole terrain modifier binding clears this memo. Road geometry, detail, indices, normals, UVs, land, draw ranges and collision meshes are unchanged.
- Keep 2 recently active district facade pages detached, and permit just 1 resource-only PackedScene ahead of an actual moving player. Warm lookahead occurs <=210 m and 43 m projected ahead, but installation remains at exactly 165 m; retention remains 220 m. Slow idle frame (>27 ms), initial stationary spawn or DummyRenderer cannot trigger speculative IO. One read and one actual page realization per tick remain the limit. Speculative reads outside the real admission radius cannot block the local start fence; a read becoming required does count.
- No NPC, traffic routing, quality level, screen scale, shadow or shader changes. Existing presentation/pipeline readiness and grounded startup gates remain.

## Reproducible evidence

- `qa/route_cell_reuse.gd`: matched 24 mapped stations of the real world, including short reversals and long moves; compared exact surface-array signatures (positions, normals, UVs, indices, child counts), all active field cells and original support distances. Baseline 1909/1909, intermediate route/page candidate 2338/2338, final candidate including background-context safeguards 2571/2571; 48/48 actual ground ray hits; exact signatures in every run `bae3fd18e1ea430a2028c38628588b73199cb4d10434b376dc323e954f85c1c3`. In the same sequence, 23/64 remounts reused their original nodes, and 27 support shapes were restored without rebuilding. Ring requests were 1265 computed and 14421 cache hits (91.9% cache hit rate); actual western neighborhood page return reuses a real facade.
- `qa/route_ring_and_context_reuse.gd`: 1571/1571 checks; all 1529 surveyed rings exactly match the original ring formula. Real context nodes reused 3 times (same original mesh/MultiMesh arrays); cached physical buildings absent from PhysicsServer space; landscape changes invalidate the detached cache. Five alternating same-process runs of 24000 repeated requests: median original 3489.137 ms, memoized 112.694 ms. This is a focused microbenchmark of ring requests, not game frame time.
- `qa/town_resource_lookahead.gd`: 10/10 real threaded loader checks in native Godot Compatibility/Mesa. Two speculative reads, one hit, maximum one warm resource. Lookahead holds an actual PackedScene, not a visible scene node. It only becomes visible at the existing admission radius.
- Existing `qa/code37_spawn_preparation.gd`: actual Solo button, locked input before handoff, physically grounded spawn, all required pages/plants/parking/traffic/people/reflections queues empty at handoff, same 100% native screen scale. Panj 149 geometry checks, Yozgand 167. Headless DummyRenderer intentionally skips presented-frame evidence, so startup is validated structurally, not calibrated against a physical GPU.
- Whole-world timings were noisy under shared-host contention: other-focus p95 also varied from 1.492 s to 4.063 s. Linux process CPU ticks were unavailable in this sandbox. Do not use whole-route wall time as an FPS improvement claim. Detached geometry adds a small bounded memory footprint; actual Android memory and thermal behavior still need testing.

### Run

Use Godot 4.6.3 imported project including its exact upstream player/arms/Kamol assets. For the two headless tests:
```sh
godot --headless --path . --script res://qa/route_cell_reuse.gd
godot --headless --path . --script res://qa/route_ring_and_context_reuse.gd
```
For graphics-server threaded loading: `godot --path . --rendering-method gl_compatibility --script res://qa/town_resource_lookahead.gd`. Set STREAM_OUT to save a route test JSON summary and geometry signatures.
