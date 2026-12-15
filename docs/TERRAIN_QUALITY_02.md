# TERRAIN-02 — porous wet terrain and continuous road materials

Actual image checkpoint: **2026-12-15 17:26 UTC**.
Assignment: LEAD-TERRAIN-010 / LR027–028. Status: **143 native image checks passed;50 original PNGs directly reviewed; original gameplay and raw cost still pending**.

## Problem and actual prior evidence

The original C4 native `world-stream-wet.png` shows broad near-white highlights across sloping ground that hide the photographic soil grain. The actual main seam-rain image is less extreme under its cloudy natural lighting; both witnesses remain necessary. A wet isolated challenge is not the complete game or an A35 performance observation.

C4 source and all evidence are frozen at2f18169628f0843695582b35fd88b07c4748dd59. Lead reports product4c35 integrated into62e8, while combined acceptance remains pending. The C4 travel pair's234.278s/240s narrow margin and all historical failures remain retained. The following new image evidence belongs to tested02 source d964731b51d2ebe6df500731193ad194baf840f0, not to the earlier01 acceptance.

## Candidate implementation and rationale

The rural shader previously lowered broad wet ground toward roughness.24 and normal depth.25 while raising its specular response. The new shared material function distinguishes porous soil, compacted gravel and exposed rock using the existing surveyed road/rock masks and already sampled fields. Rain still darkens the albedo; grain remains readable. A small road film uses existing macro/detail and slope drainage instead of a continuous mirror over every wet hill.

This is an authored material response, not a measured physical BRDF. Specular is never globally disabled. Candidate wet roughness targets are.71 for porous soil,.61 for compacted gravel,.49 for exposed rock; the limited road film blends toward.46. Normal detail stays at.56–.68 instead of broadly flattening to.25. The modest nonzero specular range.16–.30 and absorption tint remain continuous with moisture. These values were reviewed in actual native before/after imagery; they are not measured water/soil optical constants.

The existing last18m north exit now uses the rural surveyed3.3m half-width coverage and edge-wear response, blends the full soil/gravel shoulder rather than just its centreline, and shares absorbed moisture plus endpoint rural roughness/normal depth. This addresses a wet-material boundary without moving the road, changing physical ruts, adding geometry or modifying climate. Upper land uses the new response; actual low shore/swash film, cabin and protected path regions retain the original code path. The shared projection include remains byte-identical to C4.

No additional texture sample, texture asset, mesh, draw submission, geometry, collision, environment or HLOD coverage is introduced. This source analysis is not measured cost proof: arithmetic/branch cost will be checked with the actual raw paired renderer observations.

For engine semantics see the official [Godot4.6 spatial shader reference](https://docs.godotengine.org/en/4.6/tutorials/shaders/shader_reference/spatial_shader.html): material output roughness and normal-map depth affect lighting; changing global lighting or disabling all specular would not establish a plausible wet surface. Local constants are explicitly artistic choices, not claimed measured water/soil optical coefficients.

## Image methodology, actually executed

Exact C4 shader references are new owned QA files copied verbatim from the frozen Git objects. The new full-main fixture inherits the previously verified settling/photo/ABBA methods. Original90s readiness/readback,24minimum/12stable/60maximum photo draws and24warmup/60measured frames per ABBA block stay unchanged. Each case holds geometry/camera/climate/texture inputs fixed across baseline/candidate.

Twenty full-main cases cover protected shoreline, north-road dry/rain/real drying, village day/rain/fog/drying and dry/wet dusk/night road cases. Dusk/night moisture-only stresses are explicitly flagged; they do not pretend the real climate produced rain at that time. The source climate dictionary and effective terrain moisture are both recorded. Repeated cases at one observer keep the same settled geometry.

The isolated white-hill witness retains the original camera,63-degree field of view, procedural sky, sun rotation and1.35energy. It uses unchanged75s readiness, then fully settled geometry and five diagnostic moisture inputs0,.88,.44,.16,0. Exact dry-return checks detect hysteresis/history artifacts; matched draw/primitive/texture/buffer metrics protect the budget. All10 witness and40 full-main original PNGs were opened directly. Image statistics are image measurements, not automatic artistic or physical acceptance.

The strict launcher requires a fresh unique output prefix, a frozen candidate, exact official engine bytes, source hashes before/after, original complete hard bound fitting the granted UTC slot, clean log/marker plus a fresh parseable complete JSON and no remaining local engine. Failed native outputs remain intact. `--prepare-only` prints the planned argv without launching an engine. The evidence reader hashes all original PNGs and keeps the fixed white-hill lower-half RGB diagnostics separate from aesthetic acceptance. Profile summaries identify the control as C4, preserve every raw interval and include all block drift/maxima. All117original QA files were byte-compared with source16 and none changed. The later actual native results below establish compilation/capture success; preparation checks alone did not.

## Source-bound image results and limits

Tested HEAD d964731b51d2ebe6df500731193ad194baf840f0 / tree ce664d9a0332e3cf35fb1b24fb4fce32ba2a4bab. Explicit LEAD-TERRAIN-012 granted the two unchanged commands. Witness ran17:17:36.417897–17:18:21.904211UTC and passed32checks; full-main pairs ran17:21:09.452915–17:25:18.762518UTC and passed111checks. Both exited0 with clean logs, exact official4.6.3/private Vulkan and all inputs unchanged. Display cleanup completed and actual resource release was reported in PR2comment7743697744; no extra gate/profile was launched.

All50 original images were reviewed. The white-hill wet challenge no longer has the same broad saturated-white sheet: ground grain remains visible, rather than being hidden by dark masking or disabled specular. Controlled drying returns exactly to each material's initial dry image. At the original north-road join, the bright abrupt grass wedge gives way to a coherent soil/gravel shoulder. Actual day/rain/drying and explicitly flagged diagnostic dusk/night comparisons retain ground detail. Protected shore-day/rain original PNG hashes match exactly; all pairs retain equal draw/primitive/texture/buffer counters.

For the original lower-half rectangle at moisture.88, encoded luma p95 changes222.643→161.562 and p99 255→187.065; allRGB>=240 changes2.77199%→0%, with zero allRGB<=16 pixels in either image. Mean horizontal/vertical luma gradients change2.100/2.331→2.621/2.756. These narrow encoded-image diagnostics accompany direct review; they are not physical reflectance, a whole-game quality score or a performance measurement.

The old distant fog sheets remain obvious in the road/village rainy and drying images, and the baseline night is still dark. Existing sparse tree silhouettes, soft middle-distance ground and terrace geometry are visible. Terrain02 does not claim those separate atmosphere, geometry or vegetation issues solved. The lead's newer shared lighting/fog candidates are not part of this isolated tested source. Original motion/collision gates, matched raw renderer cost and combined Android/device acceptance remain outstanding.

Raw evidence stays in `/home/agent/orom-terrain-02-evidence`: `terrain-quality-material-witness-t02-c1` and `terrain-quality-material-pairs-t02-c1`, each with original PNGs, JSON, proof, clean log and verified summary. Witness report SHA256 c8ef6d0cef9bcd07f05c74445e2880c714b48789cd017a801c33aaf46a0c92f7; pairs559fae639d29c7fbd77d0fdd1e65a805123cd8a27e28add6516eb3ec1f98770f. Pair largest child RSS2225068KiB is a descendant peak, not aggregate RAM. No A35/FPS/thermal claim follows.

Lead resource messages014/015 authorize a new role-specific evidence directory on the separate `/home/agent` volume. `/home/agent/orom-terrain-02-evidence` passed the actual write/fsync probe with approximately4.75GiB free; the source and import/shader caches remain at `/tmp/orom-terrain-recovery`. No old evidence, duplicate archive or cache was removed or moved. The new `terrain_quality_material_base.gd` retains the original photo body byte-for-byte except for the PNG destination line. Both source/cache and evidence free space are guarded and recorded in each proof. This path change is not a cache reset, new runtime or relaxation of readiness/readback limits.

## Scope and sequencing

The additional native launcher runs the original coast, terrain, water, bank, travel and walk fixtures without editing their assertions, output paths or original hard bounds. It protects each previous fixed-path report in a verified, fsynced copy before the fixture runs; accepts only a new complete report and clean native exit; then restores the previous report bytes and mtime. New reports/proofs live on the separate evidence volume with exact source and engine hashes. The original240s travel and180s walk still use their original fixed60 simulation strictly for physics behavior, never as a rendered-performance claim. Only its AST and no-engine argv preparation have run at this checkpoint.

TERRAIN02 is the only current implementation. TERRAIN03 bank/stream and TERRAIN04 vegetation assignments are real queued packages with dependency freezes, not parallel processes. Their new path grants are acknowledged in own status files. Existing shared layouts, water authority, bridges, nature/orchard adapters, save/LAN, workflow/export and Android controls remain with their designated owners.

The first image slot has been released. The next requested allocation is provisionally17:40–18:10UTC after Fauna and lead priorities, for unchanged600native/630outer raw cost across road-day,road-rain,village-rain,village-fog and original native gates as their complete bounds fit. Only fresh explicit exact-source GO can start it. Each original bound plus35seconds is retained, and no slow interval is removed. No owner action or new paid/session resource is needed now.
