# Render pixel-budget integration17 — source-only proposal

## Source identity and narrow product change

The original reviewed proposal used `d4450e663f918212c0d3e236dc25df19f57a35e6`
(tree `bc8b92306f0d8ed4583af3a75fa9b3d6785b35cc`). Its exact approved
19-path scope is now composed atop `335f408cf4ca7188378632559943237359718292`
(tree `4075eb98a91f0744e850383d87fad6420ef961dd`), retaining all stream,
water and LAN files byte-for-byte. This candidate applies only the original
Main patch from `a7187e883e5c09ec11dcb76f09a4eff9e35d6e7b`.
Every added/deleted Main line matches that original patch in order. The
current combined Main file is not replaced by an older file.

Exactly five existing functions change: performance setup, diagnostics, adaptive
quality, the settings-change handler and settings application. Three original
budget helpers are added. Every other function remains byte-identical, including
startup, atmosphere/climate behavior, pause, application notifications, saving,
input and phone behavior. The added policy and all original observer/controller,
fixture and historical evidence files are copied byte-for-byte from
`1623660a19dc18c3d4eec63dd885897c747f25a2`. The exact18-path
source delta is accompanied only by this integration note.

Automatic Efficient/Balanced ceilings follow the actual output Window, preserve
UI resolution and the original manual/High ceilings, and no longer reset settled
3D resolution when volume or sensitivity changes. The1280x720 Balanced ceiling
stays0.85. The2340x1080 example changes the estimated ceiling from1989x918 to
1560x720; this deliberately trades render detail for a bounded pixel workload.
It is not a measured speedup or a statement about the owner's display mode.

## Actual source verification and remaining gate

The original render controller's97 Python fixtures plus the existing performance
helper and Night/weather compatibility suites passed:123/123 checks,4.482seconds
unit-test time,4.748seconds outer. The unedited source modules reject missing
blocks, wrong output pixels, mutated sources/images, wrong prepared resources,
changed readiness limits and incomplete or erroneous execution. Raw test output
and its source-only receipt are in the review packet; log SHA-256
`dfd0944e3a4227c9dcbb0a0a9c7173466255008c74766df8dfb1cacbfc536578`. No Godot,
import, display, native observer or Android build was launched for this proposal.

The old70-check native policy result and failed/interrupted full-render reports
retain their original source bindings. The complete full-Main render experiment
remains pending. This integration cannot be accepted as a graphical, performance,
Android or Galaxy A35 result from Python fixtures or an earlier partial run.

The stream integration is already present through parent335f. That parent
explicitly retains `ecb3a8d438dae6a98a5faa086573f52f3b5a7345`, whose
real lineage contains the required original `a7187e883e5c09ec11dcb76f09a4eff9e35d6e7b`
ancestor. No extra parent is needed for this composition. The original
source-snapshot ancestor guard remains unchanged. No other tree content from
that lineage is imported beyond the reviewed stream/render scopes.

The full gate keeps actual2340x1080 Mobile/Vulkan pixels, three real resize
readbacks, two90-second readiness limits, eight original ABBA photos,24 warm
draws and60 measured intervals per block,600-second native and660-second outer
bounds, complete raw samples and before/after source/prepared/backend identity.
No fixed-fps clock, simulated scene or altered evidence replaces it. Physical
A35 frame pacing, heat and subjective image detail remain device checks.
