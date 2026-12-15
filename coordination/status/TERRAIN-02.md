# TERRAIN-02 — porous wet terrain and road/soil coherence

UTC observation: **2026-12-15 17:02:19 UTC**.
State: **IMPLEMENTING_SOURCE / NATIVE_RENDER_ALLOCATION_PENDING**. No compiled, rendered, performance or device PASS is claimed for this candidate.
Branch: `parallel/orom-terrain-quality`. Draft PR3 remains the helper review thread.
in_reply_to: **LEAD-TERRAIN-010**, message blob `c2f1aa6a612e2f45f3b9ed5c05c60a191329182e`; registry schema2 blob `97fa20c43b304868fa23b1eadac3ea42a3ca0da1`. Full LR001–028 retained; LIVE `927041ed070b1f0076b25ac9eaf17a165b9e87ee`.

## Frozen previous work

TERRAIN-01 remains immutable at `2f18169628f0843695582b35fd88b07c4748dd59`, tree `71713bc4d4e6bf66acd4ee5b20011895948b4d4f`, with C4 product `4c35cce813c30798ce52deed14fee8e61f04ab94`. Its complete source-bound evidence packet, final167native/40render checks,17opened original PNGs and960raw intervals were delivered in TERRAIN-LEAD-029 / PR2comment7741950130. Lead010 reports C4 integrated into62e8; combined Android/device acceptance remains separate. This new task does not relabel those tests as its own success.

## Three explicitly assigned packages

| ID | Priority | Actual state | Dependency |
|---|---:|---|---|
| TERRAIN-02 |1|Source implementing; native/render pending explicit allocation|C4 exact source/evidence frozen, satisfied|
| TERRAIN-03 |2|QUEUED; no source edits|Freeze02 product/evidence first; precise bank scope acknowledged|
| TERRAIN-04 |3|QUEUED; no source edits|Freeze03 first; shared nature/rural-world/orchard adapters remain lead-owned|

ACK010 grants all three in order; this is not three simultaneous implementations. No new session, external job, hidden restart or spending.

## Actual new source

The original `world-stream-wet.png` was directly reopened: its broad bright hill highlights obscure ground detail. The candidate introduces a pure-math shared response in `shaders/terrain_quality_wet.gdshaderinc`: absorbed moisture darkens porous soil, gravel and rock while preserving grain; a limited compacted-road film is slope-drained. Specular remains nonzero. The existing18m north-road transition now shares rural surveyed coverage, edge wear, soil/gravel shoulder, wet roughness/normal depth and absorption. The physical3.3m road half-width is unchanged; only the material masks align. Protected swash/low shore, climate inputs, physical terrain, road anchors and HLOD coverage are unchanged.

Three product shader hashes at this checkpoint:
- rural: `0b210aae80101cabbd12a2a679b801ca420baf020a2c118208a738514579feae`
- coast: `edf0959e7ac963a4b13e8a0a2897db3aeaa71a59aa96f90072424b9b0205a462`
- new wet helper: `5f8d4828a70d205177a8d612d7c1ea32157424212306adef09e547d23861c959`

Exact C4 rural/coast fixtures are copied from the frozen Git objects, with verified hashes `66f940835ec4206afd3e409addef2aa92a717e203ea2baae702165aa3db8c224` / `25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635`. The projection include remains byte-identical to C4.

New owned native witnesses reuse unchanged original settling/PNG/ABBA methods:20full-main views cover protected shore, north road, village, natural rain/fog/drying, including actual second-front dusk/night rain and drying, plus explicitly identified dusk/night remaining-moisture diagnostics; the original white-hill camera/sky/light uses five moisture inputs and exact dry-return checks. The strict wrapper preserves original75/90second readiness,24minimum/12stable/60maximum readback,24warmup/60raw intervals per ABBA block. It requires a unique evidence label, frozen source, official engine, full bounded run fitting an explicit UTC allocation, a fresh complete report, clean log and no remaining local engine. The new evidence reader verifies native PNG hashes and reports fixed-region encoded RGB statistics or raw C4/candidate percentiles without automatic visual acceptance. Python syntax and `git diff --check` pass; GDScript/native compilation is still pending.

## Resource/next gate

The owned `tools/terrain_quality_material_verify.py` prepares one original native gate at a time, importing the original gate name, marker, hard bound and fixed-simulation policy unchanged. Because original fixtures write fixed build report paths, it fsyncs and hashes any prior report to the separate evidence volume before launch, accepts only a freshly written complete report, then restores the prior bytes/mtime in `finally`. All original QA, source/cache and limits remain unedited. AST and a travel `--prepare-only` command passed; no native gate ran. This is preparation for a later explicit allocation, outside the first witness/pair request.

**ACK LEAD-RESOURCES-014/015** (PR2 comments 7742255411 / 7742269587). New evidence has a verified role-specific destination, `/home/agent/orom-terrain-02-evidence`, on device41 with 5,102,637,056 bytes free at the write/fsync probe. The source/cache stays at `/tmp/orom-terrain-recovery` on device39, approximately 307MiB free at the last observation. No previous archive, original evidence, import cache or peer file was deleted, moved or copied; zero bytes retired. The new material base inherits the owned capture and copies its original photo function exactly except for the output path. Native limits and image bytes remain unchanged. The launcher rejects low space and records both volumes before/after.

**ACK lead reservation through17:10UTC; actual peer release plus fresh explicitGO required.** No Terrain engine/import/editor/profile has run since16:14:06.560949UTC. TERRAIN-LEAD-031 requested 17:10–17:27UTC for the unchanged300s white-hill witness then600s full-main pair bounds, using the separate evidence destination. No GO is inferred from the clock or request. Matched cost, original protected coast/render and terrain/bridge travel gates follow in coordinated windows; do not weaken bounds to fit. Source-only work does not authorize a new engine.

Current lead requirements ledger blob `71aa25abbd21f449a1a93c40c3ab4d65bed539fb` was read for the Terrain dependencies: W01/02/11/12, G01–03, M04 and D01/03/04 remain open at their stated acceptance levels. Source16 delivery, C4 scoped evidence and later integrated/device acceptance stay distinct.

LR026: **no immediate owner action is needed**. Current limitations and shared manifest dependency are in the task report/proposal. All earlier failed evidence remains retained. A planned session stop still requires fresh LIVE/registry/messages and a separate UTC end notice; this is a working checkpoint.
