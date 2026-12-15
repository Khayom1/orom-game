# TERRAIN-02 — porous wet terrain and road/soil coherence

UTC observation: **2026-12-15 17:26 UTC**.
State: **SOURCE_FROZEN / NATIVE_IMAGES_PASSED / COST_AND_ORIGINAL_GAMEPLAY_PENDING**. This is an active working checkpoint, not task completion or device acceptance.
Branch: `parallel/orom-terrain-quality`. Draft PR3 remains the helper review thread.
in_reply_to: **LEAD-TERRAIN-010**, message blob `c2f1aa6a612e2f45f3b9ed5c05c60a191329182e`; registry schema2 blob `97fa20c43b304868fa23b1eadac3ea42a3ca0da1`. Full LR001–028 retained; LIVE `927041ed070b1f0076b25ac9eaf17a165b9e87ee`.

## Frozen previous work

TERRAIN-01 remains immutable at `2f18169628f0843695582b35fd88b07c4748dd59`, tree `71713bc4d4e6bf66acd4ee5b20011895948b4d4f`, with C4 product `4c35cce813c30798ce52deed14fee8e61f04ab94`. Its complete source-bound evidence packet, final167native/40render checks,17opened original PNGs and960raw intervals were delivered in TERRAIN-LEAD-029 / PR2comment7741950130. Lead010 reports C4 integrated into62e8; combined Android/device acceptance remains separate. This new task does not relabel those tests as its own success.

## Three explicitly assigned packages

| ID | Priority | Actual state | Dependency |
|---|---:|---|---|
| TERRAIN-02 |1|143 native image checks passed;50 original PNGs directly reviewed; cost/original gameplay pending|C4 exact source/evidence frozen, satisfied|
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

New owned native witnesses reuse unchanged original settling/PNG/ABBA methods:20full-main views cover protected shore, north road, village, natural rain/fog/drying, including actual second-front dusk/night rain and drying, plus explicitly identified dusk/night remaining-moisture diagnostics; the original white-hill camera/sky/light uses five moisture inputs and exact dry-return checks. The strict wrapper preserves original75/90second readiness,24minimum/12stable/60maximum readback,24warmup/60raw intervals per ABBA block. It requires a unique evidence label, frozen source, official engine, full bounded run fitting an explicit UTC allocation, a fresh complete report, clean log and no remaining local engine. The new evidence reader verifies native PNG hashes and reports fixed-region encoded RGB statistics or raw C4/candidate percentiles without automatic visual acceptance. Actual native compilation and all planned image cases passed below; no cost result is inferred.

## Actual image evidence and direct review

Exact tested source **d964731b51d2ebe6df500731193ad194baf840f0**, tree **ce664d9a0332e3cf35fb1b24fb4fce32ba2a4bab**. LEAD-TERRAIN-012 / PR2comment7743355315 explicitly granted only witness/pairs17:14–17:33UTC after actual lead release17:12:54.687063. All source/runtime input hashes remained unchanged.

| Native gate | Actual launch/end UTC | Result | Report SHA256 |
|---|---|---|---|
| Original white-hill camera, five moisture pairs |17:17:36.417897–17:18:21.904211|32/32;10PNG|`c8ef6d0cef9bcd07f05c74445e2880c714b48789cd017a801c33aaf46a0c92f7`|
| Actual main scene,20 C4/current pairs |17:21:09.452915–17:25:18.762518|111/111;40PNG|`559fae639d29c7fbd77d0fdd1e65a805123cd8a27e28add6516eb3ec1f98770f`|

Both native commands exited0 with fresh complete reports, clean logs, official4.6.3 Mobile/private Vulkan and no remaining local engine. Original display cleanup terminated/waited its Xorg process before the runner returned. Actual release was posted in TERRAIN-LEAD-038 / PR2comment7743697744 at17:25:45UTC; this slot is no longer held. Full-main child peak2225068KiB is largest descendant RSS, not simultaneous aggregate RAM. These are llvmpipe observations, not A35/FPS/thermal acceptance or proof of absent unrelated host load.

All50 original PNGs were directly opened. The challenge's broad white highlights shrink while soil/rock grain remains visible; the north-road shoulder's abrupt bright-green material wedge is reduced. Each material's final dry pixels exactly match its own initial dry pixels. Both protected full-main shore pairs are byte-identical. Each image pair retains exact draw/primitive/texture/buffer metrics. Night still looks dark under the unchanged source16 lighting, with visible foreground grain; no new ground emission or flat-black masking was observed.

The unchanged distant pale fog sheets remain plainly visible in rainy/drying road and village views, alongside sparse tree silhouettes and soft distant soil. They remain recorded limitations and lead/queued vegetation work, not claimed02 fixes. Fixed lower-half encoded-RGB diagnostic at moisture.88: allRGB>=240 fraction2.77199%→0%; luma p99 255→187.065. This is image evidence only, not measured reflectance or an automatic artistic pass. Exact reports, proofs, summaries and original PNGs are retained under `/home/agent/orom-terrain-02-evidence`.

## Resource/next gate

The owned `tools/terrain_quality_material_verify.py` prepares one original native gate at a time, importing the original gate name, marker, hard bound and fixed-simulation policy unchanged. Because original fixtures write fixed build report paths, it fsyncs and hashes any prior report to the separate evidence volume before launch, accepts only a freshly written complete report, then restores the prior bytes/mtime in `finally`. All original QA, source/cache and limits remain unedited. AST and a travel `--prepare-only` command passed; no native gate ran. This is preparation for a later explicit allocation, outside the first witness/pair request.

**ACK LEAD-RESOURCES-014/015** (PR2 comments 7742255411 / 7742269587). New evidence has a verified role-specific destination, `/home/agent/orom-terrain-02-evidence`, on device41 with 5,102,637,056 bytes free at the write/fsync probe. The source/cache stays at `/tmp/orom-terrain-recovery` on device39, approximately 307MiB free at the last observation. No previous archive, original evidence, import cache or peer file was deleted, moved or copied; zero bytes retired. The new material base inherits the owned capture and copies its original photo function exactly except for the output path. Native limits and image bytes remain unchanged. The launcher rejects low space and records both volumes before/after.

**Native resource released; fresh exact-source GO required for the remaining gates.** TERRAIN-LEAD-038 requests the next allocation after Fauna/lead priorities, provisionally17:40–18:10UTC: original600native/630outer profile for road-day,road-rain,village-rain,village-fog; then unchanged original native gates, each only if its full bound+35s reserve fits. This request is not GO. No profile, editor/import or extra gate ran under012. Product and QA are kept frozen while this documentation records actual evidence. Matched cost and original coast/terrain/bridge/travel/walk acceptance are still pending;01 results are not reused.

Current lead requirements ledger blob `71aa25abbd21f449a1a93c40c3ab4d65bed539fb` was read for the Terrain dependencies: W01/02/11/12, G01–03, M04 and D01/03/04 remain open at their stated acceptance levels. Source16 delivery, C4 scoped evidence and later integrated/device acceptance stay distinct.

LR026: **no immediate owner action is needed**. Current limitations and shared manifest dependency are in the task report/proposal. All earlier failed evidence remains retained. A planned session stop still requires fresh LIVE/registry/messages and a separate UTC end notice; this is a working checkpoint.
