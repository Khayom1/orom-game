# TERRAIN-02 — porous wet terrain and continuous road materials

Source preparation checkpoint: **2026-12-15 17:02:19 UTC**.
Assignment: LEAD-TERRAIN-010 / LR027–028. Status: **IMPLEMENTING_SOURCE, native/visual/cost acceptance pending allocation**.

## Problem and actual prior evidence

The original C4 native `world-stream-wet.png` shows broad near-white highlights across sloping ground that hide the photographic soil grain. The actual main seam-rain image is less extreme under its cloudy natural lighting; both witnesses remain necessary. A wet isolated challenge is not the complete game or an A35 performance observation.

C4 source and all evidence are frozen at2f18169628f0843695582b35fd88b07c4748dd59. Lead reports product4c35 integrated into62e8, while combined acceptance remains pending. The C4 travel pair's234.278s/240s narrow margin and all historical failures remain retained. No new success is claimed here yet.

## Candidate implementation and rationale

The rural shader previously lowered broad wet ground toward roughness.24 and normal depth.25 while raising its specular response. The new shared material function distinguishes porous soil, compacted gravel and exposed rock using the existing surveyed road/rock masks and already sampled fields. Rain still darkens the albedo; grain remains readable. A small road film uses existing macro/detail and slope drainage instead of a continuous mirror over every wet hill.

This is an authored material response, not a measured physical BRDF. Specular is never globally disabled. Candidate wet roughness targets are.71 for porous soil,.61 for compacted gravel,.49 for exposed rock; the limited road film blends toward.46. Normal detail stays at.56–.68 instead of broadly flattening to.25. The modest nonzero specular range.16–.30 and absorption tint remain continuous with moisture. All values require actual native visual review before acceptance.

The existing last18m north exit now uses the rural surveyed3.3m half-width coverage and edge-wear response, blends the full soil/gravel shoulder rather than just its centreline, and shares absorbed moisture plus endpoint rural roughness/normal depth. This addresses a wet-material boundary without moving the road, changing physical ruts, adding geometry or modifying climate. Upper land uses the new response; actual low shore/swash film, cabin and protected path regions retain the original code path. The shared projection include remains byte-identical to C4.

No additional texture sample, texture asset, mesh, draw submission, geometry, collision, environment or HLOD coverage is introduced. This source analysis is not measured cost proof: arithmetic/branch cost will be checked with the actual raw paired renderer observations.

For engine semantics see the official [Godot4.6 spatial shader reference](https://docs.godotengine.org/en/4.6/tutorials/shaders/shader_reference/spatial_shader.html): material output roughness and normal-map depth affect lighting; changing global lighting or disabling all specular would not establish a plausible wet surface. Local constants are explicitly artistic choices, not claimed measured water/soil optical coefficients.

## Prepared acceptance, not yet executed

Exact C4 shader references are new owned QA files copied verbatim from the frozen Git objects. The new full-main fixture inherits the previously verified settling/photo/ABBA methods. Original90s readiness/readback,24minimum/12stable/60maximum photo draws and24warmup/60measured frames per ABBA block stay unchanged. Each case holds geometry/camera/climate/texture inputs fixed across baseline/candidate.

Twenty full-main cases cover protected shoreline, north-road dry/rain/real drying, village day/rain/fog/drying and dry/wet dusk/night road cases. Dusk/night moisture-only stresses are explicitly flagged; they do not pretend the real climate produced rain at that time. The source climate dictionary and effective terrain moisture are both recorded. Repeated cases at one observer keep the same settled geometry.

The isolated white-hill witness retains the original camera,63-degree field of view, procedural sky, sun rotation and1.35energy. It uses unchanged75s readiness, then fully settled geometry and five diagnostic moisture inputs0,.88,.44,.16,0. Exact dry-return checks detect hysteresis/history artifacts; matched draw/primitive/texture/buffer metrics protect the budget. Original captured PNGs will be inspected directly. Any image statistics will be described as image measurements, not automatic artistic or physical acceptance.

The strict launcher requires a fresh unique output prefix, a frozen candidate, exact official engine bytes, source hashes before/after, original complete hard bound fitting the granted UTC slot, clean log/marker plus a fresh parseable complete JSON and no remaining local engine. Failed native outputs remain intact. `--prepare-only` prints the planned argv without launching an engine. The evidence reader hashes all original PNGs and keeps the fixed white-hill lower-half RGB diagnostics separate from aesthetic acceptance. Profile summaries identify the control as C4, preserve every raw interval and include all block drift/maxima. All117original QA files were byte-compared with source16 and none changed. The Python AST and whitespace/diff checks passed at preparation; no GDScript/native result is inferred.

Lead resource messages014/015 authorize a new role-specific evidence directory on the separate `/home/agent` volume. `/home/agent/orom-terrain-02-evidence` passed the actual write/fsync probe with approximately4.75GiB free; the source and import/shader caches remain at `/tmp/orom-terrain-recovery`. No old evidence, duplicate archive or cache was removed or moved. The new `terrain_quality_material_base.gd` retains the original photo body byte-for-byte except for the PNG destination line. Both source/cache and evidence free space are guarded and recorded in each proof. This path change is not a cache reset, new runtime or relaxation of readiness/readback limits.

## Scope and sequencing

The additional native launcher runs the original coast, terrain, water, bank, travel and walk fixtures without editing their assertions, output paths or original hard bounds. It protects each previous fixed-path report in a verified, fsynced copy before the fixture runs; accepts only a new complete report and clean native exit; then restores the previous report bytes and mtime. New reports/proofs live on the separate evidence volume with exact source and engine hashes. The original240s travel and180s walk still use their original fixed60 simulation strictly for physics behavior, never as a rendered-performance claim. Only its AST and no-engine argv preparation have run at this checkpoint.

TERRAIN02 is the only current implementation. TERRAIN03 bank/stream and TERRAIN04 vegetation assignments are real queued packages with dependency freezes, not parallel processes. Their new path grants are acknowledged in own status files. Existing shared layouts, water authority, bridges, nature/orchard adapters, save/LAN, workflow/export and Android controls remain with their designated owners.

Lead reserves native/editor/import/profile resources through17:10UTC and requires actual release plus fresh explicitGO. Static preparation continues without claiming background runtime. The next review must produce actual original wet/day/dusk/night/drying pairs, raw same-scene cost and retained coast/travel gates before02 completion. No owner action or new paid/session resource is needed now.
