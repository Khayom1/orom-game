# Render-budget verification on a public standard runner

## Retained output-budget source and bounded stream successor

The automatic output-budget change at a7187e8 was originally carried by
`1623660a19dc18c3d4eec63dd885897c747f25a2`. Its actual native policy test passed
70 checks. Balanced automatic mode targets a 720-pixel short edge, a 1600-pixel
long edge and a maximum scale of 0.85; Efficient uses 540/1200 and 0.68. Manual
and High settings retain their prior behavior. The 2340×1080 example changes
the estimated 3D render size from 1989×918 to 1560×720, a 38.49% pixel reduction.
This arithmetic does not establish an FPS improvement or acceptable image
quality. The native output framebuffer remains 2340×1080.

This verification descendant starts at
`ecb3a8d438dae6a98a5faa086573f52f3b5a7345`: the separately reviewed bounded
stream-finalization product plus its owned-watchdog observation fixture. The
product can consume up to three ready finalization stages within the same
existing 2 ms soft budget and start the next single worker when budget remains.
Geometry, cell capacity, terrain generation and collision readiness are unchanged
in source; actual paired native verification remains a separate prerequisite.

The adapter adds only its seven explicitly named support files beyond that base.
Compared with the retained a34 adapter, executable changes are limited to this
exact base pin and one additional world_stream.gd SHA-256 pin. All five original
module pins, the capture, the local donor/backend validator, workflow, input
checker, raw-restoration helper and every original Python test remain byte exact.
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

The earlier review branch was `quality/orom-render-budget-verification`. Only the separate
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

## Preserved actual a34 failure and pending successor

The original a34 verification ran as Actions run 49622827512, job
152822495745, attempt 1. It failed without a controller timeout: native exit 1,
306.001 seconds, owned native/display processes reaped, original source and
prepared inputs unchanged. The pure native output policy passed 70 checks.
The full-main observation passed 25 of 27 checks and did not complete all eight
required ABBA blocks. The coast first became ready after 73.369 seconds; four
coast blocks produced 240 real raw intervals and four original 2340×1080 PNGs.
The village transition then exhausted its unchanged 90-second readiness bound
with 46 queued cells, 90 resident cells, 11 physical cells, a finalization in
progress and no recorded worker error. This remains a failed original gate.

Original provider artifact 16918688509 has 47 members, 9,302,684 bytes and
SHA-256 `c1e1487c36e65b74b7e90f20aa70bb8468c931f549f84ce2169ca85a1dbef7ad`.
The complete original ZIP, source/backend/process receipts, full job log and
independent audit are preserved in Library
`libfile_51cdbee5f9f081918798368322279c51`, reviewed bundle SHA-256
`32604b585de835992913dfa3b44bc37628d3df9b2e8f62fc8c454317aba689d6`.
All four actual PNGs were viewed. They show sparse grass, rocks, trees and hills;
there is no visible shoreline in the selected coast view. They do not establish
shoreline or general art completion. The partial software-rendered intervals
are not physical Galaxy A35 measurements or a completed benchmark.

The observed source finalized only one ready mesh/shape/attach stage per process
frame and deferred the next worker to another frame, even when the actual stage
used much less than its existing budget. The new product removes that avoidable
frame-cadence delay while retaining the single-worker architecture, real content,
soft-budget accounting and every original rendering acceptance condition.
The full cause of the failed scene's frame cost is not established.

This successor is prepared for source review only. It has not been published or
run by this preparation. Before any execution, the lead must accept the isolated
paired native geometry/readiness evidence, review the exact seven-file adapter
payload and publish its specific source commit. The unchanged 130-test suite,
all source/raw/import/backend checks, original 600/660+5 limits, 90-second
readiness, eight original PNGs and 480 intervals remain required. A successful
source-only or isolated stream test cannot replace the full-main render gate.

## Accepted local streaming prerequisites before this publication

The lead accepted actual paired native observations on the exact old1623660 and
new ecb3a8d sources. Each original fixture passed12/12 checks, with unchanged
source/prepared/engine inputs, real native terrain collision, identical geometry
and final cell/LOD/physics/backdrop content, and all owned processes retired.
Both used the disclosed10FPS process cap without fixed-FPS or clock overrides.

| Canonical region | Old source readiness | New source readiness | Resident cells | Physical cells |
| --- | ---: | ---: | ---: | ---: |
| Coast |31.703s|9.903s|73|5|
| Village |56.183s|16.977s|137|11|

Pair receipt SHA-256:
`5a3cafb1c842a09977b997ab9fe44f8110aa04087a05ab1d5e93ece81b9334f3`.
The new cumulative finalization batch maximum reached8.365ms with11 recorded
budget overruns. The existing2ms budget remains soft because an individual
native resource operation cannot be preempted; these overruns are retained,
not discarded or represented as a hard2ms guarantee. These timings measure
isolated production streaming, not full-main frame time or Galaxy A35 FPS.

The unchanged original world_stream_test also passed43/43 native checks on
ecb3a8d in32.834 seconds, including continuous capsule travel, actual collision,
next-physics-step readiness, observer unions, unloads and worker shutdown. Its
raw report SHA-256 is
`2efb81331f0adf48ba88076ce7925671fa7500a21f98bcfc89c771cf00c897e6`;
actual owned process release was2026-12-15T19:46:11.794369+00:00.

The exact unchanged Python controller/raw-input suite passed130/130 in7.601s
on the successor before this documentation-only update. Log SHA-256:
`4fcf0168f6c553940a5e491a7c6e2c4d89c9e3c273b828c08fc81d4b4387f805`.
The verification publication retains both ecb3a8d and a34ca550 as ordered Git
parents and contains only the seven reviewed support files beyond ecb3a8d.
It does not itself launch the reserved execution ref. The lead must read back
this exact commit before moving that ref. Original full-main600/660+5 hosted
render acceptance, eight PNGs/480 intervals, direct visual review, Android and
physical-device acceptance remain outstanding. The a34 failed run remains intact.

## Hosted attempt 2: exact provenance failure before scene import

The normal push of `c8eeaf0e7b9b35bbe70a544b96bcb530948b3148` produced
[run 49632332497](https://github.com/Khayom1/orom-game/actions/runs/49632332497),
attempt 1, job `152856523612`, which ended in failure at
2026-12-15 19:52:31 UTC. The original 130 Python checks passed in 2.668 s.
The full 679-file source admission was identical before and after restoration;
the exact retained archive restored 94 raw files, verified 136 identical tracked
files and skipped 218 import sidecars without changing source. Phone provenance
verified 24 files and settlement provenance verified 14 files.

The unchanged `tools/rural_assets.py --check` then rejected one stale row in
`assets/rural/manifest.json`: `game/world_stream.gd` still listed 37,538 bytes /
`d882bd3c2e158d16748e3170f02b32b1e341f319f011716b19cb225319ffdbc6`,
while the accepted stream implementation has 38,566 bytes /
`1e494fc4f4c94f7c012308ad70665f85c3c13d9c2cdea9819dc5f60c3c9a550b`.
The other 19 rows and all metadata matched. The original check also reproduced
exit 1 locally. This attempt reached no Godot scene import, backend fingerprint,
full-main ABBA block, image capture or gameplay result. The isolated paired
streaming and original 43-check acceptance reported above remain separate.

The original artifact `16923716312` contains 18 members and 268,880 bytes; its
SHA-256 is `e590bc6a0c6bb782b0ade8c066f17d0713e2dc5e9f01147a159e96d8693f01ec`.
The complete decoded job log is 59,873 bytes with SHA-256
`f80217ffafde05d77d1fa0e84540c96937456121efcb750dfcb9941cf6373664`.
Both are preserved unchanged with source, restoration and independent review
receipts. The reviewed evidence bundle has SHA-256
`11281a3c2e299e10201fe3c8bd07f71613d56060db2b66b72dbbf72cf715c19c`.

This successor runs the original provenance generator and updates only its
`world_stream.gd` manifest row. The generator, other 19 rows, metadata, runtime,
workflow, controller, assertions, eight-block/480-interval requirement and
original deadlines are unchanged. The generated manifest SHA-256 is
`af4edb931b8f659c7475e508b669d06b1b57256f1b1ad46d24aa98b5d33688cc`.
The original provenance check now passes for all 20 files, and the original
130 Python checks passed again before publication. No local native replay was
run. The reserved execution ref remains under the lead's separate approval;
complete hosted rendering and physical-device performance remain unaccepted.

### Exact metadata admission, before any hosted replay

The two-file provenance successor `88e68a80d20075a72c588ba2c33a283a02fde758`
passed the unchanged 20-file provenance and 130 Python gates. Full local source
admission then refused it with `Unexpected runtime or observer change in CI
adapter`: the adapter still compared against `ecb3` and its support set did not
include the corrected manifest. The refusal is preserved with SHA-256
`d5a8bac07fd7921fe1f7ce5a89b2b1161734a465ef7a7c80a6cf806e88b9580f`.
The reserved run ref was held; this refusal did not trigger a hosted attempt.

The reviewed amendment retains the same `ecb3` base and adds only
`assets/rural/manifest.json` to the adapter's support set **and** its exact
SHA-256 pin `af4edb931b8f659c7475e508b669d06b1b57256f1b1ad46d24aa98b5d33688cc`.
The source admission can accept only those reviewed manifest bytes. Two focused
regression tests exercise acceptance of the exact metadata and rejection when
either another generator row or the stream row's hash drifts. All original
130 checks remain; no runtime, workflow, original observer, image requirement
or deadline changes are part of this amendment.

The unchanged original 130 tests plus the two focused admission regressions
passed: 132/132 in 5.304 s. The original 20-file rural provenance check passed.
These are source/observer checks; this amendment launched no local native test.

## Hosted attempt 3: authenticated display startup remains a real gate

[Run 49634283225](https://github.com/Khayom1/orom-game/actions/runs/49634283225),
attempt 1, job `152863542082`, tested exact source
`99d6fe8ce1f810ac197a745611410b9c339e11ea` and failed at
2026-12-15 20:03:07 UTC. All 132 Python checks passed in 2.929 s.
Provenance, fresh import/reimport, the 48-mesh settlement bake and 217 imported
texture-header checks passed, followed by all 70 original native output-policy
checks. The 679 source files and 1,316 prepared files (418,114,333 bytes) stayed
unchanged, as did the actual hosted backend.

Full-main rendering never started. The original controller observed an open
owned TCP listener, then its single authenticated `xdpyinfo` request timed out
after five seconds. The original Xorg log records GLX initialization at
monotonic 262.061 and initialized swrast at 267.004 (4.943 s), followed by input
setup through 267.303. The evidence therefore supports an X11 startup race:
the TCP listener was available before the authenticated protocol was ready.
The remaining Xorg input/keymap warnings have no separately established cause.
The owned Xorg process was reaped with exit 0 and its authorization file was
removed. There are zero full-main checks, images and timing intervals from this
attempt; no rendering, scene-quality or physical-device acceptance is inferred.

The original 39-member artifact `16925315806` is 634,629 bytes with SHA-256
`0ed74c1016130259175eff6087b72573f5ebc590218fa2c6568ed5f04eea4258`.
The full decoded job log is 212,306 bytes with SHA-256
`c694b54473c905672f479abcab037f8adc2f837c86e64fafdec688af95341518`.
The independently reviewed evidence bundle SHA-256 is
`d2711dc2ae850dc81bd5b88b2a56ba342755f4a2ad999e96eea04f276db5fd1b`.
It preserves the original ZIP/log, metadata and all nine proof-output hashes.

### Proposed startup correction, preserving native and render requirements

Only the display-admission portion of `tools/render_budget_probe.py` changes.
A single absolute 15-second startup deadline now covers both TCP availability
and a successful authenticated `xdpyinfo` response from the surviving owned
server. Queries have at most one second and are clamped to the remaining
deadline; it is never reset or extended. Failed/timed-out probes retain their
output and receipts. A dead server, expired deadline, unsuccessful authentication
or wrong actual 2340x1080 dimensions cannot admit the native child.

The same MIT-MAGIC-COOKIE-1 authentication, Xorg configuration, backend, 600-second
native budget, 660-second outer budget with five-second kill grace, 90-second
scene readiness, original capture/ABBA assertions, eight images and 480 intervals
remain. The adapter records the new exact controller hash and previous hash
`2694f030dcaa78c0c0d0170c5959b84b219d00c776e93370bb36d26d399c0025`,
and permits this controller path only together with its exact SHA-256 pin.

Seven focused tests cover pending protocol readiness after TCP bind, final
probe deadline clamping, expired admission, owned-server death, wrong dimensions,
authentication failure and actual owned Python-child/auth-file cleanup. All
previous 132 tests remain, and all 139 passed in 4.882 s. Only a Python child
ran in the new cleanup fixture; this source proposal ran no Xorg, Godot or
Blender process and launched no hosted replay.
