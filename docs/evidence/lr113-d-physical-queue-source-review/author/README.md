# LR-113-D / LR-122 · WorldStream physical queue input

**Source-only disconnected candidate. No game integration, live loads, player data, engine execution, APK or FPS claim.** This is one conservative steady source reduction, not a new streaming policy.

## Exact scope

At [public OROM #90](https://github.com/Khayom1/orom-game/tree/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1), [`WorldStream._request_region`](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/world_stream.gd#L175-L193) calls `MeshBuilder.parts(rect)` solely to ask whether *any* region outside the legacy terrain exists. This allocates a parts array and can construct top/bottom/side rectangles that the scheduler never reads.

The detached physical-only contributor substitutes the Boolean meaning of that exact code: require a positive rectangle; intersect the original legacy rectangle; admit when their overlap is empty or an original left/right/top/bottom strip exists. The same distance expression, strictness, lexical cell ordering, original contributing order and per-cell min/OR merging follow. It uses no state, no cache and no precomputation across layout or clock changes. It does not build partial geometry early or remove any accepted cell. Its input is the current synchronous provisional draft, not the actual queue. Mixed or visual, invalid/nonfinite, read-only, out-of-bounds or beyond-80 m input refuses without changing the input; keep the original source path for supported alternatives, never reinterpret a decline as terrain availability.

The original visual contribution, mesh worker's actual ordered parts, 2 m LOD0 grid and seams, support readiness and its next-physics-frame rule, 220 ms reconcile clock, up-to-eight observers, four pins, 240 physical/384 total limits, strict pin expiration, retain/reload thresholds, native staging, single worker, and one-expired-unload loop are not changed. The old expected request/completion test stays `cell + lod + physics`. A matching stale serial with the same tuple remains the old acceptance behavior in inert replay: neither this candidate nor its tests prove fresh serial/epoch admission. No native deferral, callback, attach, coverage image, or unload is introduced by the helper.

## Portable comparison

59 named checks cover both earlier immutable independent-scope author packages and the exact Git source pins. For each of binary32 and binary64, the checker executes the selected exact GDScript control flow in a read-only/inert model for 15 fixed reconciliations: village centers, legacy seams, internal radius/zero cases, exclusive world edge, pin expiry, multi-observer request order, logical relocation and retain/unload timing. The exact desired ordering, LOD0 cell IDs and ordered legacy-clipped portions, queue, retained flag/visibility effects, and unload lists all match. Old request/completion samples cover stale missing cells, changed LOD/physics, queue exhaustion and the stated matching-tuple limit. Artificial saturation separately exercises both stock caps and equal-priority cell ties, without alleging these queue sizes are typical. There are 9,984 rectangle predicates per numeric model, eight no-write refusals/four exact supported fallbacks, and six body/frame readiness fixtures plus three absent/legacy/nonfinite cases per model.

| Operation, one complete 15-scenario portable suite | Stock | Proposed |
|---|---:|---:|
| All interpreted array instances | 1,833 | 1,574 |
| Legacy parts-array function calls | 1,788 | 1,529 |
| Rect2 **values constructed** (not claimed heap allocations) | 6,404 | 6,380 |
| Vector2 values, including extra applicability check inputs | 49,107 | 49,074 |
| Extra explicit world-bounds checks | 0 | 33 |
| Radius distance calculations | 2,325 | 2,325 |
| Sort comparator entries | 8,965 | 8,965 |
| Queue dictionary copies | 1,552 | 1,552 |

This is removal of **259 temporary arrays** from the modeled suite at the same logical work boundaries. Ordinary Bogiston and Chashmasor fixtures account for 12 and 9 respectively; the dense prescribed fixture contributes 94. No arena assumption about these sample frequencies is used, and this count alone is not a CPU time or frame rate improvement. The budget does not recalculate worker heightmap, viewport/render effects, device memory allocation overhead, collider behavior, actual stale worker safety or profiling.

## Replay

From the isolated package root with the staged #90 bare Git objects, exact existing author packets and standalone gdtoolkit/Lark parser:

~~~sh
set -o pipefail
python3 -IB qa/replay_physical_queue_regions.py \
  --stock-git "$EXACT_90_BARE" --parser-dir "$GDTOOLKIT" \
  --prior-route "$SEALED_ROUTE" --prior-weather "$SEALED_ACTIVITY" \
  | cmp - source-replay.json
~~~

Repeat with `-IOB`. Both interpreter receipts match. The Godot grammar check is not an engine typecheck. Any integration and device/profiling trial require separate approval and scope review. Until then the real stock service, visibility, collision and LOD behavior remain exactly the old paths.
