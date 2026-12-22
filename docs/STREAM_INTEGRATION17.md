# Stream scheduling integration17 — exact source proposal

This is the isolated integration of the reviewed streaming scheduler into the
water/LAN candidate. It is not a new native, Android or performance acceptance.

## Bound sources and allowed changes

Base: `d4450e663f918212c0d3e236dc25df19f57a35e6` (tree
`bc8b92306f0d8ed4583af3a75fa9b3d6785b35cc`).
The three original runtime/observer/history files below are copied byte for
byte from `ecb3a8d438dae6a98a5faa086573f52f3b5a7345`. The base
`game/world_stream.gd` is byte-identical to that source's original production
parent `1623660a19dc18c3d4eec63dd885897c747f25a2`; no divergent runtime was
replaced. Only the owned `game/world_stream.gd` row in the current rural asset
manifest is updated. All other19 rows and all metadata stay unchanged,
including the newer accepted water shader and terrain material provenance.

| Path | SHA-256 |
| --- | --- |
| `game/world_stream.gd` | `1e494fc4f4c94f7c012308ad70665f85c3c13d9c2cdea9819dc5f60c3c9a550b` |
| `qa/stream_finalize_budget_test.gd` | `db80b2e6cad98c9c6cd38a9ed99cf6e70a1695c22ce16a2efb2249c1f81c9d00` |
| `docs/STREAM_FINALIZE_BUDGET_17.md` | `298c4e4bb7f5393a3493fc54586ecff9bd216b939ebaedcde0e977426ca57f78` |

The runtime batches at most three ready finalization stages within the existing
2,000 microsecond soft budget and may start the next single numeric worker in
the same frame. It keeps original geometry, LOD, capacity, physics readiness,
invalidation and shutdown semantics. Native operations cannot be preempted;
measured batch overruns remain visible. This is the exact prior proposal, not
a new relaxation of readiness or image assertions.

## Integration evidence and outstanding acceptance

The source review records the exact candidate tree, complete allowed-path diff,
all unchanged base blobs, original-file identities, and the20-entry rural asset
check. These are source/provenance checks only. No engine, import, render,
Android build or execution was started for this integration. Original isolated
stream and render attempts retain their own source hashes and outcomes; they
are not automatically results for the combined candidate.

The original stream observer keeps both90-second readiness limits,1.5-second
stability windows,195-second owned watchdog,210-second invocation and5-second
cleanup grace. Geometry identity, actual native support and next-physics-step
readiness remain required. The full renderer still requires all eight original
blocks,480 raw intervals, original screenshots and600/660-second bounds.
Ordinary gameplay, full regression and exact-source Android remain separate.

When publishing a later combined render candidate, retain
`ecb3a8d438dae6a98a5faa086573f52f3b5a7345` as an explicit additional parent
without importing its other tree content. Its real `a7187e883e5c09ec11dcb76f09a4eff9e35d6e7b`
ancestor is required by the unchanged original render controller. Do not
fabricate ancestry or weaken its source-snapshot guard.
