# TERRAIN-01: slope projection and surface continuity

Current milestone: COMPLETED scoped local implementation and verification. Final original9native + extra walk6 pass167/167; original5render observers pass40/40 with17original PNGs reviewed. Lead-owned shared provenance, combined release and physical-device acceptance remain pending. Historical checkpoint sections retain their original timing; see the final section below.

## Product changes

Source baseline is `1cefb799ad4b6519b02ead0aded31d546c5cdf31` (source16). Only the two owned terrain shaders and a new owned include change product behaviour. Terrain arrays, authoritative heights, physical shapes, surveyed roads, bridges, water, buildings, stream jobs/pins/coverage, worker lifecycle and all other gameplay source are unchanged.

1. Exposed upper banks and rural rock use a slope-weighted world projection. Shallow surfaces retain the original single xz projection. Steep surfaces blend xz/zy/xy; their normal samples are reoriented into the real surface basis. The exterior skirt's copied top normal is corrected from actual fragment geometry, for both projection and lighting. Its field variation also follows height. This removes the reproduced vertical texture stretching without deleting the seam-hiding skirt.
2. Rural upland uses the same field wavelengths, stone scale, muted stone tint and exposed-rock pockets as the retained upper shore. The original rural material could cover a steep hillside with a uniform, much brighter pebble layer. The matched slope pair now retains one coherent material family across the original boundary. Existing pasture/riparian tint and wetness remain.
3. The original village's final18m north exit blends its gravel colour and normal into the rural road material using already sampled maps. Coast/cabin/loop-road coordinates and their surface paths remain unchanged.

No new texture, mesh, draw submission or asset download is added by the product patch. Blended projections use explicit gradients computed before coverage discard/material branches. Protected original-shore pixels retain their original implicit sampler operations exactly. Zero-weight projections are skipped without thresholding small weights into visible seams. Rural zero-weight gravel/rock reads are also skipped. Final measured cost is reported separately; fewer reads in a particular branch is not a phone FPS claim.

## Review corrections after the first product checkpoint

The first checkpoint `aa24307d6b578fc297ab836c60db8727f751e6f9` is recoverable but was not accepted as final. Original five render observers produced four passes and one failure. `coast_surface_capture.gd` detected maximum protected RGB differences of6/255 and2/255 in its rim/coast views. The new explicit anisotropic gradients were not bit-identical to the original implicit texture calls even where the projection weight selected the original xz plane. Protected samples now retain the original `texture()` calls; only actual upper-slope blended projections use the helper. The unchanged original observer subsequently passed all18 checks, with exactly0/255 protected differences at128 rim and1270 coast samples. Original2939 and source16 shader references remain unchanged.

Direct image review also found new dark bands at internal coarse/fine skirt edges in the first north-road, village and transition pictures. Internal skirts inherit the top normal deliberately to conceal height differences. The true vertical-face projection/lighting override is now restricted to the physical world's exterior boundary; internal skirts keep the top normal and coverage/discard behaviour. Source arrays, collision and fixtures remain untouched. Matched final images and movement/profile checks assess this correction separately.

The rejected observer result, its full log, inputs, original PNGs and three shader files are preserved under `terrain-quality-checkpoints/c1-observers` in the complete evidence packet. The corrected original coast observer has a separate `c2-coast-protection` checkpoint. Neither failure is rewritten as a pass. Local final acceptance remains in progress until the remaining images, movement and profile are reviewed.

## First accepted local render checkpoint

Native Godot4.6.3 official `7d41c59c4`, executable SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. Mobile/Vulkan1.4.305, llvmpipe LLVM19.1.7. Actual full main scene at1280x720, Balanced scale0.85, adaptive disabled, uncapped, VSync disabled. Staged cameras, simulation/shader TIME frozen after streaming and content queues settle. Inspection disables save/ambient audio; no listening or shipping CPU/AI claim.

`qa/terrain_quality_capture.gd` checks exact source16 shader hashes. Every side waits at least24 actual draws and12 consecutive identical pixel observations, bounded by60 draws/90 seconds. The first accepted candidate run has22 checks across three pairs: reachable side seam, elevated shore slope, and the explicitly unreachable exterior diagnostic156m beyond the southern world bound. All six captures were opened and inspected. Draw calls and primitives match within each pair. `qa/coast_boundary_equivalence_test.gd` also passed8/8 exact native comparisons.

The exterior diagnostic confirms removal of long vertical texture streaks. **The finite outer boundary remains geometrically vertical.** This patch is not a natural apron or enlargement of the physical world. An apron follow-on needs explicit geometric and visual acceptance; see the proposal.

Eight required native gates had passed at this first checkpoint. Original full-product vehicle travel and the new real two-way walking gate, six further day/night/wet pairs, all five retained render observers and isolated ABBA profiling are still being completed. This section is a checkpoint, not final release acceptance. Android, combined integration and physical A35 acceptance are pending with the lead.

### Preserved evidence

[OROM-TERRAIN-01-first-render-checkpoint.zip](https://chatgpt.com/library?file_id=libfile_0b136b7f317881918916547ff0983202&account_id=bedc8365-da9d-43be-8bce-3927852174b6)

Archive SHA256: `1ce03a7a60876bddd9b4a2b8158679e58949a1509a8947c12079fa9b10ebf374` (7,833,500 bytes). Contains original PNGs, JSON readiness/resource/source hashes, raw logs, official engine/Mesa integrity receipts, and both rejected attempts. Source16 shader copies and their original Git blobs are pinned in `qa/terrain_quality_source16.json`.

| View / variant | Original PNG SHA256 | Draws | Primitives |
|---|---|---:|---:|
| seam / before | a30ef3ba561f053849e8963d2854d40a489a7a812de77ca03cbe041d5bdf5b25 | 60 | 215453 |
| seam / after | 1c2774f62def18cede766d54cf82dd42d1c5896c0d9fd21c7dde8406d7af2bdd | 60 | 215453 |
| slope / before | db971377816a5f6728cd5aae6cdc3869045bf8e86817cde5ce77349df492c8dd | 82 | 187519 |
| slope / after | 825237ae996f18d05a1ca8201f52fd0ab9e0810f61ba9be4cc596b421ca8fc1a | 82 | 187519 |
| exterior-diagnostic / before | 55bc8056a0cacfc8688127f40cb6df48114eb11a17e16802e76e4e24fcc0df52 | 207 | 246981 |
| exterior-diagnostic / after | 97d9af1e69952157373e413395b1802a827b6329dc7305e62a7427a4486bcaf1 | 207 | 246981 |

### Rejected attempts retained

- The first new capture fixture kept dynamic colliders active while freezing time; non-finite transform errors followed. Interrupted and rejected. The fixture now follows the existing coast observer: retain only static support, cross a physics/process boundary, then freeze time. Corrected runs have no such runtime errors. This is a fixture correction, not a modified gameplay system.
- The first candidate compiler rejected reuse of one sampler-argument helper with different filter/texture hints (linear field versus source-color rock). Interrupted and rejected. Separate linear-field and source-color functions now satisfy actual Godot4.6 requirements. A clean error log is required independently of any PASS marker.

## Preserved pre-optimization render profiles (C2)

The C2 product shader SHA256 values are rural `8b6ce1028ee5d1b95569a786d48834b426757d7e9dce4d94a49b16f0c00addc6`, original shore `25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635`, and include `b536d37a5876e55f01caec8b82827d4cdc582448f3c79fa1337e3a3463c30391`. No other Godot/Blender work from this session ran during these profiles. Host load outside this session is uncontrolled.

Fresh exact-source16/candidate ABBA:24 warmup draws and60 timed actual draws per pass, four passes per view. The table pools120 actual intervals per material/view; p50 is the median and p95 is sorted index114/120. Raw individual blocks are retained, including slower intervals. Captures/readback and fixed-fps are excluded from timed intervals. Same camera, scene, geometry, climate, shader TIME and scale within each pair; simulation/AI paused. This measures isolated render cost, not live gameplay speed or physical A35 performance.

| View | Source16 p50 / p95 ms | Candidate p50 / p95 ms | p50 / p95 change | Draws | Primitives |
|---|---:|---:|---:|---:|---:|
| Reachable side seam |217.397 /318.702|136.180 /198.381|−37.36% /−37.75%|60|215453|
| North exit road |345.142 /563.973|193.432 /291.426|−43.96% /−48.33%|66|193921|
| Bogiston village |174.356 /251.414|166.671 /254.778|−4.41% /+1.34%|143|406701|

Every raw draw/primitives observation within each view matches across all four passes. Reported video memory is identical across materials:177.656MiB seam,178.029MiB road,187.647MiB village. Engine static ranges are157.827–157.881MiB,159.584–159.629MiB and166.657–166.702MiB respectively, including the accumulating test records. These counters do not measure driver/process memory or device battery/thermals. All timed terrain queues remain settled. The clear improvement is on the terrain-heavy seam/road views; village tail latency is not claimed improved. The single targeted village repeat retained the same settings and source. It measured source16 p50/p95 178.694/215.325ms and C2 138.300/255.383ms: a faster median, but an18.60% worse tail. Draws143 and primitives419115 matched within that repeat. Its separate frozen scene had12414 more visible primitives than the village cut reached after the other two views, so the two trials are not pooled and are not claimed to be the identical whole scene across runs. Report SHA256 `bac94149fb948654bbb47b9b6511d5799e9f73e759ab00498d806806d507f3c8`. The tail result is retained as a measured limitation, not renamed a speedup.

This motivated the C3 bounded shader work: calculate exterior-face/basis correction only on the real outer edge, use direct top-plane field reads for ordinary ground, and give flat rock an exact single-projection early return. All explicit gradients remain computed before divergent coverage branches. No quality, scene, geometry or texture resolution reduction is used. Final C3 captures/profiles are verified separately; the C2 timings are not its acceptance evidence.

Evidence: `terrain-quality-profile-c2.json`, its full input proof/log, and `terrain-quality-profile-c2-summary.json`. JSON report SHA256 `c0e3e31475fb4ba07146c3a7a23cd383f1a2559ed5586a77a1e0d08231f797e5`.

## C3 matched visual milestone

The final hot-path candidate passed all58 checks across9 matched actual views in378.887 seconds, with unchanged source/assets and identical per-pair draws/primitives. All18 PNGs were opened and reviewed. Original shore images are byte-identical, SHA256 `1ee821db87cbf9aadab9d8447444ae9314b94b82f2c6cbb56f0a9be406cf1f5e`. North-road before/after hashes are `583705fd87693addc1a7a3429c89a04d3a465c075db8a1c831dd1ccc7be01f57` / `7721e0ded6e9de1af817a6f83d9294c36d05ee5e26392902b60b485e5a7244e8`: original colour discontinuity softened and the C1 dark skirt bands removed. Full per-view hashes, cameras, climate, queue readiness and geometry counters are in the report.

[OROM-TERRAIN-01-C3-visuals.zip](https://chatgpt.com/library?file_id=libfile_23adf6e9c7f88191ac8ffae7de6db9ee&account_id=bedc8365-da9d-43be-8bce-3927852174b6), SHA256 `1e521ef6f3a19a420c88d62fb2f28424cc8685e45aa4f943e7ec57d95622baf8`,16,923,764 bytes. Source bytes and full input/engine/Mesa proof are included. C3 live rendered two-way movement also passed6 checks over30.077667m with98 original native PNGs,102+102 seam physics observations and0 unsupported frames; maximum support-height error0.007681m, maximum physical step0.039267m. Motion visual review/encoding and final C3 native/original-observer/profile checks remain. Neither this visual milestone nor C2 timing implies Android/device acceptance.

## Source/asset provenance and bounded scope

Existing maps only: Poly Haven CC0 `forrest_ground_01`, `coast_sand_02` (Rob Tuytel), `sand_01` (Rob Tuytel), `dry_river_pebbles` (Amal Kumar), plus the existing OROM field and ridge atlas. Original source URLs/raw hashes/processed hashes remain in `assets/visual/asset_manifest.json`, `assets/surfaces/sources.json` and `assets/surfaces/distant_ridges.json`. Existing mipmaps and compression were configured using the unchanged preparation scripts. No new asset license/notice is required.

Generated local wildlife raw source verified, but re-exported sparrow.glb has SHA256 `29d9dea2cb6cafdfb3ecf34455ef768eda000d802635a785442e162b7d959d09`, different from the shared manifest's source16 derivative `7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947`. Its generator rewrote the manifest; that local generated manifest was preserved in build and the shared tracked manifest restored exactly. Both sides of each terrain A/B use the same local bytes. This is disclosed environment provenance, not a complete cached-asset/source16 release equivalence claim. Terrain does not edit Fauna's source or shared manifest.

The shared rural manifest pins the changed rural shader and therefore requires an integration refresh. Its generator does not currently pin the new include. The exact small proposed integration change is in `coordination/proposals/TERRAIN-01.md`; no shared file is edited here.

## Reproduction

Prepare the existing licensed assets/imports/48 settlement bakes as in the unchanged pipeline. Set `OROM_GODOT` to the verified4.6.3 executable and, for a private software Vulkan setup, `VK_ICD_FILENAMES` to the verified local ICD. Then:

```bash
python3 tools/terrain_quality_verify.py --engine "$OROM_GODOT"
python3 tools/terrain_quality_render.py pairs --views=shore,seam,north-road,slope,village,bridge,seam-wet,seam-night,exterior-diagnostic
python3 tools/terrain_quality_render.py observers
python3 tools/terrain_quality_render.py profile --views=seam,village,north-road
```

Run the profile alone, without another Godot/Blender process. The runner rejects runtime/shader/leak errors and hashes actual runtime/assets/import settings before and after. ABBA uses24 warmup draws then60 actual post_draw wall-clock intervals per pass, no fixed-fps/MovieMaker/readback during timing. Raw samples, scale/cap/camera/climate, queues, engine memory, draws and primitives are included. Software-renderer timings do not establish A35 performance, thermals, battery or touch ergonomics.

Original gates and workflows remain unchanged. Every helper checkpoint carries `[skip ci]`; a Draft PR alone would not suppress the unfiltered pull_request build. Only the lead may integrate and run full unskipped source/native/render/Android/soak/signature/ABI acceptance.

## Engine references

- [Godot4.6 textureGrad and explicit gradients](https://docs.godotengine.org/en/4.6/tutorials/shaders/shader_reference/shader_functions.html#shader-func-texturegrad)
- [Godot4.6 spatial NORMAL, tangent basis and compressed normal maps](https://docs.godotengine.org/en/4.6/tutorials/shaders/shader_reference/spatial_shader.html)


## C3 fog cost, recovery and C4 equivalent-pixel correction

C3 recovered actual village at14.65h natural post-rain fog passed17capture checks, with four original stills directly opened. Then the same frozen scene/camera/light/weather/geometry disabled only Environment.fog_enabled for a diagnostic; no game setting is changed. All141draws/415973primitives match across8ABBAblocks and both fog states. Each state/material pools120raw actual intervals, no outliers removed; p99 uses sorted index118/120. Readback occurs outside the timed blocks, followed by24warmupdraws.

| C3 scene | source16 p50/p95/p99 ms | C3 p50/p95/p99 ms | change p50/p95/p99 |
|---|---:|---:|---:|
| Natural fog |212.201 /434.467 /590.124|197.489 /452.653 /724.351|−6.93% /+4.19% /+22.75%|
| Same scene, fog-disabled diagnostic |234.391 /434.537 /531.665|187.657 /356.374 /730.527|−19.94% /−17.99% /+37.40%|

These are mixed tails, not unqualified optimization acceptance. Whole-host/driver tail noise is uncontrolled and120samples are a short observation. Dense fog visibly leaves inherited pale flat hill silhouettes; no claim of complete fog art-direction repair. The four originals,480raw intervals, source/asset proof, full logs and C3shader bytes are preserved in terrain-quality-checkpoints/c3-fog-cost. Do not pool with older C2 or the incomplete three-view attempt.

The original workspace mount entered ext4 emergency_ro. Both shell and apply_patch failed withErrno30; statvfs still reported11.2GBfree and no read-only flag, while /proc/mounts identifiedemergency_ro. The then-running three-view profile returned120 after8completed seam/road blocks, without final report/proof/marker. Its incomplete data is retained and excluded from final acceptance. Supported same-session/tmp staging copied only this session's own project; all1014runtime/asset/import inputs match prior C3visual proof, git fsck passes and official engine/Mesa bytes match. Original read-only tree retained; no remount, new session or paid environment. This does not establish causality for native travel timing or a game deadlock.

C3 final original native replay passed8gates and a300.250741m actual keyboard walk6:696/696bridgecontacts,409+409seam observations,0unsupported,maxsupporterror0.023914m. Original vehicle travel hit unchanged240s twice; recovered attempt's final printtick15600 was37.94m from destination. Those are FAIL, unlike the separately preserved earlier C1PASS223.94s. A source16shader control is prepared with exact reference hashes and finally-restoration; no third identical C3retry, physics edit or increased bound. The actual original rural provenance check also exits1 against the deliberately unchanged shared source16manifest; lead-owned refresh remains mandatory.

C4 changes only the rural shader's execution order. Explicit world gradients remain before divergent coverage discard; normal/projection/lighting work now runs only for surviving fragments. The world tangent basis is constructed only when rock-normal projection actually blends multiple planes; exact flat normal samples are reused directly. No sample scale, pixel formula, texture resolution, physical array, world content, climate or draw submission changes. Rural SHA25666f940835ec4206afd3e409addef2aa92a717e203ea2baae702165aa3db8c224; coast25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635 and includefdcd2a8fd42392b3debd55866a46c6c88df09dd9f233efecea6777ff85dfeec9 unchanged.

Actual C3/C4 comparison passed33checks in251.3s for seam,north-road,village-fog,exterior-diagnostic. Four pairs have identical originalPNGbytes; four unique after-images were directly reviewed. Baseline C3rural reference is byte-identical to committed b3e62ff and its coast/include dependencies are hash-guarded. This is visual equivalence, not a speedup claim. Final C4 isolated cost and originalnative/5observer checks remain pending. All prior failures and known art/device/provenance limits remain visible.


Resource qualification (LEAD-TERRAIN-006): prior isolated timing excluded other engines only within Terrain, not across the apparently shared host. Peer overlap was not excluded, so C2/C3 timing and timeout attribution remain inconclusive. C4capture ended15:04:45UTC; no Terrain engine active since. TERRAIN-LEAD-016 / PR2comment7739768266 supersedes the unacknowledged15:10–15:20request with15:25–15:35UTC after Fauna's proposed15:18–15:24replay. Await coordinated ACK; record actual launch/end and any overrun/release. ACK LEAD-TERRAIN-005/006; LR024 foundation and no next assignment retained.

Owned render/native wrappers now record actual UTC start/end, exact Git/source/input identities, slot/peer message, host memory and hashed boot identity. RUSAGE_CHILDREN CPU deltas and cumulative largest descendant peak RSS are recorded with their scope; peak is not simultaneous summed usage. Exposed cgroup files may be absent, in which case no limit is invented. The source16 travel control records its start and finally-restoration of exact C4bytes, with the same original240s bound. Summaries require a passed complete wrapper proof as well as a passed capture. These metadata changes do not alter the original tests, sample count, warmup, scene or product. A slot alone does not establish host exclusivity or physical-device performance.

C4 product is frozen at4c35cce813c30798ce52deed14fee8e61f04ab94/tree77017cbc06afc46a53108420c0e1999291428934. [OROM-TERRAIN-01-C4-checkpoint.zip](https://chatgpt.com/library?file_id=libfile_5b2be55346648191aa751f5d9fa4cad8&account_id=bedc8365-da9d-43be-8bce-3927852174b6) preserves79files/10,025,286bytes,CRC verified,SHA2564e549c138e4a35ddc85e17ad02e5a780877720efd48b06d39fd931870b17e5e1. Final resource-bound timing/original gates remain pending.


## C4 coordinated cost and three original guards — 15:41UTC checkpoint


Tested runner/source HEAD d26103bc0be0b12b465e2f8a9057012575d090a1; product4c35 unchanged. LEAD-TERRAIN-007 ACKed15:25–15:35UTC. Fog ran15:25:00.390–15:27:32.056,17checks; seam/road15:28:18.943–15:31:35.356,6checks. All wrappers pass with clean exits and exact input/engine stability. Four ABBA blocks/scenario,24warmup+60timed actual post_draw intervals/block,120intervals/material/scenario,960total. No outlier removal. Official4.6.3/Mobile/Vulkan llvmpipe,1280×720,Balanced0.85,adaptive/cap/VSync off. p50 is median; p95/p99 sorted zero-based floor(.95N)/floor(.99N).

| Scenario | source16 p50/p95/p99 ms | C4 p50/p95/p99 ms |
|---|---:|---:|
| Natural village fog |143.127 /283.265 /450.741|123.7055 /172.653 /199.164|
| Same village, fog-disabled diagnostic |148.1785 /263.368 /317.970|137.688 /258.524 /278.073|
| Seam |186.0915 /295.188 /355.674|120.1635 /183.412 /207.320|
| North road |278.076 /609.603 /822.206|180.3165 /324.695 /493.283|

Fog141draws/416393primitives, seam60/215453, road66/193921 are identical within each comparison. Reported video/texture/buffer memory unchanged; static memory is not claimed identical. Largest descendant peakRSS2,104,796KiB and1,825,828KiB respectively, not summed simultaneous RSS. Baseline fog maximum1901.948ms is retained and block drift remains visible. These favorable short software observations do not establish a universal causal percentage, physical A35 FPS or sustained30FPS. Earlier mixed C2/C3 tails and failures remain preserved; different frozen scene geometry is not pooled.

Sequential original world-stream/coast-boundary/coast-surface observers all pass, ending15:34:38.120UTC. Their11original PNGs were directly opened; coast-surface18checks keep128rim+1270coast protected samples exactly0/255 different. Four original fog-profile PNGs were also opened. Upper-bank projection/material is more coherent, while broad smooth sparse/faceted hills, bright wet specular highlights, abrupt outer geometry and pale fog-bank sheets remain visible. Wet observer is unpaired, so no causal regression verdict is invented. No whole-game cinematic acceptance.

Window released in TERRAIN-LEAD-021/PR2comment7740348233; no Terrain engine remains active. Fauna reports end15:20:55. Same boot hash/distinct PID namespaces confirm shared host context, but unrelated host load remains unverified. Lead15:35–15:45 is respected. Request019 for15:45–16:00 source16control/finalnative/twoobservers still awaits ACK; no unacknowledged launch.

Durable [OROM-TERRAIN-01-C4-cost-and-guards.zip](https://chatgpt.com/library?file_id=libfile_1081f9b4e8b88191a0a22901b0e1a5a9&account_id=bedc8365-da9d-43be-8bce-3927852174b6):57entries/11,111,986bytes,SHA25659ffd06b48006158f68ad03a44cdec8f81cd162d6bc486e30d1d4ca0bf325a90. CRC/every entry SHA verified; all960intervals,15originalPNGs, source/QA/runner, full logs/input/UTC/resources/peer proof and direct-review record. [OROM-TERRAIN-01-motion-originals.zip](https://chatgpt.com/library?file_id=libfile_92e2af5bb78081919e99c9d1973d01c0&account_id=bedc8365-da9d-43be-8bce-3927852174b6):110entries/109,905,537bytes,SHA256fe1403ceb65fc757ae91165374723ba894b3f52c468a409b217ff9cb3f40438f, all98original frames and exact C3source. Ten selected originals inspected, not the entire continuous movie. Ownership verification confirms all117original QA files identical to source16.

ACK LEAD-TERRAIN-007 and LR-025 in addition to previous ACKs. LIVE7710c43c1eea38e7f3bf81537473b747f132396d, messages4e85b652acd8a7ebaf61618945892b446d1bdf25, registry74f5afa003d7c7dcf8131ec728c5fbd86949b462, README0a1f3a9dd6d820283ea73b7265d27dc78ec7c8f8. LR025 foundation-first/explicitLR010unfinished accounting retained: reachable hill geometry/dressing, fog/wet art, outer apron, connected larger Tajik world and device performance are not completed by this material patch. Root owns its shared capsule optimization; no Terrain attribution or edit. TERRAIN-02 remains unassigned.

Next after coordinated ACK: exactsource16travel control with finally-restoration; final C4originalnative+walk and remaining rural-terrain/rural-banks observers; preserve complete final evidence/handoff and any unresolved gate. Shared manifest still fails its original provenance check pending lead integration. No owner action, duplicate fullCI, helper merge or next assignment. Final UTC COMPLETED/PAUSED/BLOCKED notice remains required before planned stop.


## Final completion and handoff — 2026-12-15 16:20:00 UTC



- Original native gates: **9/9**, **161 assertions**. Additional actual two-way walk: **6/6**, making **167/167** in the final C4 native aggregate.
- Original rendered observers: **5/5**, **40 assertions**, all **17 original PNGs directly opened**. Protected coast samples: **1,398**, maximum difference **0/255**.
- Exact source16 shader travel control: **10/10**, **227.093481 s**, original **240 s** limit, **1,547.544257 m**, three bridges and safe driver exit. Its fresh JSON is retained separately and exact C4 restoration is verified.
- Final C4 original travel: **10/10**, **234.278385 s**, same **240 s** limit, **1,547.539852 m**, all three bridges, tyre-contact ratio **0.9993793061**, maximum surveyed-road deviation **0.83029175 m**, and safe exit. Peak resident/physics cells **150/14**. Log SHA256 `40c2ddc5d44c16971545408a09ed68b081311f7eff6164c16e1d308d995a5ae7`.
- C4 walk: **300.250678 m**, maximum support error **0.02374763 m**, maximum step **0.04708074 m**, **696/696** physical bridge contacts and **409+409** seam observations with **zero unsupported**. Elapsed **97.791806 s**, original **180 s** bound. Log SHA256 `957c15f7753378975f44baf5382639491e5683b6c6a5997e4700a82ca1d4bb24`.

The C4 travel gate is **7.184904 s (+3.16385%) longer** than the single sequential source16 control, leaving only **5.721615 s** to its hard limit. This narrow margin is explicit. Native fixed-simulation wall duration is not a render/FPS benchmark; this pair does not establish shader causality or explain the two earlier C3timeouts. The lead must preserve the original limit in combined integration acceptance. No optional repeat was used to select a faster result.



Full durable packet: [OROM-TERRAIN-01-final-evidence.zip](https://chatgpt.com/library?file_id=libfile_b99153ba6d3c8191b803a35bbd07afd5&account_id=bedc8365-da9d-43be-8bce-3927852174b6),125,746,779bytes/423entries, SHA256 `de96e1442d3ec4c65415d6b168789b840a9ef294e08fcc54856fee891cadf73d`; CRC/payload hashes verified. All98motion originals remain in the separately linked109,905,537byte archive. Current exact source, implementation, results, failure/provenance qualifications and integration commands are in `coordination/handoffs/TERRAIN-01.md`.

Last engine ended16:14:06.560949UTC; foreground sequence16:14:06.711859, no active local engine and no further planned run. ACK LEAD008/009 and LR026: no immediate owner action. Current scope is frozen; no TERRAIN02 assignment, helper merge, fullCI duplication, new session or paid resource. Physical A35, complete world/AAA/art/commercial acceptance remain pending with the lead.
