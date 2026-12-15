# Render-budget verification on a public standard runner

## Product source remains frozen

The candidate remains the automatic output-budget change at a7187e8, carried by
`1623660a19dc18c3d4eec63dd885897c747f25a2`. Its actual native policy test passed
70 checks. Balanced automatic mode targets a 720-pixel short edge, a 1600-pixel
long edge and a maximum scale of 0.85; Efficient uses 540/1200 and 0.68. Manual
and High settings retain their prior behavior. The 2340×1080 example changes
the estimated 3D render size from 1989×918 to 1560×720, a 38.49% pixel reduction.
This arithmetic does not establish an FPS improvement or acceptable image
quality. The native output framebuffer remains 2340×1080.

This branch adds a separate CI execution adapter. It does not modify the product,
the original capture, the original local donor/backend validator, or any prior
test. The adapter pins the exact SHA-256 of all five critical retained modules;
it admits only its seven explicitly named support files beyond the frozen base.
`tools/host_focus_inputs.py` is reused byte for byte from host-focus controller
6d6a3fd, SHA afc0c397b942f36cf6c4e0b2d57ee48be9eec9bb762fc76ad8d8f8611cd48968.

## Why a separate route is necessary

The local Mobile attempts remain failed observations. The latest native03 run
actually ran from 18:12:03.547230 to 18:15:26.455534 UTC on 2026-12-15, then
released its owned native/display resources by 18:15:29.863905. All six setup
checks passed. Its original 90-second stream-readiness deadline failed with four
queued cells, 69 resident cells, 70 completed jobs and no recorded worker error.
No ABBA block or final PNG was produced. The observed native RSS/HWM peak was
2,236,036 KiB. The original report was not converted to a pass.

Full native03 failure packet: Library `libfile_6051e1908dc08191bb6f77315d41bd7c`,
6,409,418 bytes, 177 entries, SHA-256
`cbefc59cd398e176233274cd620f805c93e88702f3819a180ac6281859a898be`.
It retains original source/input proofs, process memory observations, logs and
progress reports. An independent short Python test startup overlapped the early
setup period and is disclosed in that packet. Earlier actual SIGKILL attempts
and the old wrong-framebuffer assertion remain preserved separately. The kernel
cause of those interruptions is not established.

A separate read-only diagnostic on the exact source ran headless from
18:31:06.117012 to 18:31:39.006238 UTC, group released at 18:31:39.006965.
After registering the real coast observer, all 73 cells plus the backdrop were
ready in 13.213 seconds, and the rendering-enabled continuation remained ready.
It recorded 95 real observations with unchanged source and prepared inputs.
Proof SHA-256 `97272a6224a52b62c3e26f88bd2104af18fff92652337a91e2555fe16a387c05`;
raw observation SHA-256
`d1ea4fcefb5d72e0eaed386a08f2e7d4e518ef7831214e005c72d25751b96321`.
The complete diagnostic scripts, logs and before/after receipts are preserved in
Library `libfile_a6536c2df5448191bec605df54c5216f`, 326,370 bytes, 12 payloads,
ZIP SHA-256 `f86f03dfdc11981be4138a5bdcf6f63042277bb6b50af02761688cdc254146b1`.
That result does not reproduce a permanent queue stall, identify the original
Mobile failure's cause, or replace the original renderer gate. The 90-second
readiness deadline remains unchanged.

## Exact fresh inputs, without conversion drift

The CI checkout is the actual selected commit, not a PR merge revision. Every
tracked Git blob and executable mode is checked before and after preparation
and observation. A successful source16 artifact is used only as a pinned source
of missing raw inputs: run 49544759209, artifact 16884718147,
`orom-prepared-assets`, 93,677,679 bytes, SHA-256
`0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79`.

The reusable raw-restoration helper verifies the provider run/source, artifact
metadata before and after download, complete ZIP digest, canonical member
inventory, sizes and CRCs before the first write. Exactly 94 absent raw files
are restored. All 136 tracked members must already match the current source;
they are never written. All 218 old import sidecars are skipped. No old imported
SCN/texture cache, newer vehicle/goat replacement, user state or build identity
is imported. A partial failure is preserved and cannot be retried in place.

All ordinary provenance gates then run, followed by fresh Godot import,
compression configuration, reimport, texture-header validation and settlement
mesh baking. Generated build identity uses the new verification commit. The
strict reused input checker binds every local raw/import/MD5/UID/resource link,
the actual preparation logs, texture report and generated build identity before
and after native execution. These are real new imports, not source16 runtime
acceptance. The source16 artifact expires on 2026-12-16 at 13:39:35 UTC; expiry
must fail explicitly and requires another reviewed preservation route.
The HTTPS ZIP transfer also enforces the exact 93,677,679-byte ceiling while
downloading, in addition to its existing 180-second transfer deadline. The
complete size, digest and member checks remain mandatory afterward.

## Actual backend and unchanged observer

The official Godot 4.6.3 executable remains SHA-256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
The original release checksum and archive digest are also checked. This new
runner uses its actual distribution lavapipe library, records its ELF64/x86-64
identity and full digest, and retains the original and resolved ICD JSON. Only
the library path is normalized; any other change is rejected. The new backend
is explicitly separate from the old locally pinned private ICD/driver.

The old `render_budget_probe.run_native` and validators are called directly.
They retain the owned authenticated 2340×1080 Xorg display, actual Mobile/Vulkan
renderer, fresh XDG directories, unchanged six setup/output checks, 90-second
readiness deadline, two full-main views, ABBA order, 24 warm draws and 60 raw
intervals per block. All eight original PNGs and all 480 intervals are required.
Native deadline is 600 seconds; external deadline remains 660 seconds plus
5-second termination grace. No fixed-FPS/MovieMaker timing is introduced. Raw
memory observations, setup transitions, pauses, spikes and failures remain.

Each successful report is checked against its exact declared source inventory,
real renderer counters, all original framebuffer observations and actual PNG
bytes/dimensions. Source, prepared inputs, engine, driver and accepted evidence
are rechecked after execution. Original PNGs still require direct visual review;
the controller cannot declare artistic acceptance or physical Galaxy A35 FPS.

## Publication and remaining gates

Review branch: `quality/orom-render-budget-verification`. Only the separate
`verification/orom-render-budget-run` push ref can trigger this workflow, after
the lead reviews the exact commit. It is restricted to this public repository,
standard `ubuntu-24.04`, read-only contents/actions and one-day artifacts. The
GitHub token is scoped to the download step and is not forwarded with trusted
cross-host redirects. There is no cache save, export, signing, deployment,
larger runner, paid API, main change or inbox merge.

This document records preparation, not an executed successful CI run. The
source-only test invocation passed 123 tests in 5.610 seconds: all 97 original
controller tests, 10 new backend/workflow/failure-preservation tests and the
16 shared raw-artifact tests. Its deliberate rejected-native fixture prints a
failure marker as expected; it launches no engine. These do not replace any
native observation. The
actual provider run, checks and images must be read before acceptance. The
owner's LR-022 report of 10–20 FPS in village/fog remains unresolved. Full game
AI/audio/persistence profiling, combined-candidate regression tests, new ARM64
delivery and physical-device frame pacing/heat remain separate requirements.

## Interruption receipt correction after a88c894

The original 123-test result above remains a historical source-only receipt.
A later independent review found that final source/input hashing could outlast
the five-second external termination grace without first preserving a failed
controller receipt. The adapter now writes an atomic `passed:false` phase
receipt before validation and output hashing. Its TERM/INT handler stays active
through both phases, immediately records the interrupted phase and whether
owned cleanup is pending, and lets the original native launcher unwind its
cleanup. After an interruption it reads only the small launch receipt, records
the confirmed cleanup status and skips the remaining expensive hashes. Missing
after-checks never become acceptance. The original native launcher, capture,
input checker and all rendering/readiness limits remain unchanged.

Each receipt write uses its own temporary file, so a signal arriving during a
write cannot reuse the interrupted writer's temporary path. Repeated signals
do not interrupt cleanup already unwinding. Successful observations still need
all final source/input/backend/image checks and the complete output inventory.
The controller also rejects an over-deadline plan; a plan is never a native pass.

Seven additional Python fixtures cover the byte cap, a failed receipt already
present before expensive validation, over-deadline plan rejection, real TERM
and INT during final source validation, real TERM during output hashing, and
real TERM while an owned Python sleeper is active. The latter verifies an
immediate cleanup-pending receipt followed by a reaped process group. These
are explicitly synthetic input/native observations with real Python signals
and process cleanup; no Godot, display, render or new gameplay result is implied.
The fresh complete test log and source receipt belong to the follow-up
`build/render-budget-verification/interruption-fixtures` output, separate from
the original 123-test record. No workflow has been launched by these changes.
