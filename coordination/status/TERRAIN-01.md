# TERRAIN-01 — OROM Terrain

State: NEAR_COMPLETION — C3 product frozen for final verification, not ready for integration or next assignment.
UTC: 2026-12-15 14:25:50 UTC
Branch: `parallel/orom-terrain-quality`; Draft PR: https://github.com/Khayom1/orom-game/pull/3
Pinned baseline: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
Previous durable HEAD: `aa24307d6b578fc297ab836c60db8727f751e6f9`; this coherent correction checkpoint follows it. Its exact commit/tree is published in PR3 after the atomic update.
Initial claim: 2026-12-15 13:36:16 UTC.

## Product and actual latest evidence

Three owned product files retain slope-aware PBR projection, coherent shore/rural rock exposure/tint and the final18m north-exit gravel join. Original shore sampling is now exact; true vertical-face lighting/projection is restricted to the outer boundary. Internal LOD skirts retain their top normals, removing the dark bands found during real image review. C3 avoids exterior-face/basis work on ordinary ground and uses exact fast paths for top-plane sampling. No new texture, mesh, draw submission, authoritative geometry/physics/bounds or shared file change.

C3 full-product Mobile capture passed58/58 checks across all9 matched views/18 original PNGs. All18 were opened/inspected. Every before/after pair has identical draws/primitives; all source/asset hashes stayed unchanged. Original shore PNGs are byte-identical. Reachable north-road dark skirt bands are gone, road colour joins smoothly, and upper-shore/rural banks share a restrained material family. Exterior texture stretch is removed, but its vertical shape remains; sparse rounded/faceted terrain and existing strong far-bank fog are not claimed solved.

[OROM-TERRAIN-01-C3-visuals.zip](https://chatgpt.com/library?file_id=libfile_23adf6e9c7f88191ac8ffae7de6db9ee&account_id=bedc8365-da9d-43be-8bce-3927852174b6), SHA256 `1e521ef6f3a19a420c88d62fb2f28424cc8685e45aa4f943e7ec57d95622baf8`,16,923,764 bytes. Original PNGs, source/asset proof, exact shader bytes and engine/Mesa receipts are preserved. Earlier first checkpoint remains in Library. Complete final acceptance/evidence is still being prepared.

All9 unchanged native gates and the real300.250m two-way walk passed on C1. Original5 render observers initially4/5: protected shore deltas6/255 and2/255 genuinely failed. C2 restored original sampling and the unchanged coast observer passed18/18 with0/255 deltas over128+1270 protected samples. Rejected logs/PNGs/shader bytes are retained. Final C3 original native/render confirmation remains pending.

C2 isolated ABBA profiles preserved all raw draws/primitives and reported video memory. Seam/road p50 fell37.36%/43.96%, but village p95 was+1.34%; a targeted repeat remained+18.60% despite a faster median. This mixed result is retained and motivated C3's bounded hot-path work. C2 timings are not C3 acceptance. C3 live rendered movement now passes6 checks:30.077667m outward/back under real keyboard input,102+102 seam physics observations with0 unsupported, maximum support-height error0.007681m and maximum physical step0.039267m. All98 actual native PNGs saved; documentary video/visual review remains. C3 profile is pending; no A35 FPS improvement claimed.

## Current source hashes / environment

- `shaders/rural_terrain.gdshader`: `0916d9d7de4f8e242e0ef3b4a0547d7a5297f3ba613e1fd33919e3fe9f6fd2d1`.
- `shaders/terrain.gdshader`: `25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635`.
- `shaders/terrain_quality_projection.gdshaderinc`: `fdcd2a8fd42392b3debd55866a46c6c88df09dd9f233efecea6777ff85dfeec9`.

Official4.6.3 hash `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`; private verified Mesa25.0.7 Mobile/Vulkan1.4.305 llvmpipe LLVM19.1.7. Own HTTPS reads use supplied CA/TLS. Connector Git writes are expected-parent/non-force. Existing licensed maps only. Local re-exported sparrow differs from original shared manifest; exact hashes are in the report and identical across each A/B. Shared manifest restored unchanged. Lead integrates using original pinned prepared bytes.

## Durable two-way replies

- ACK `LEAD-TERRAIN-001` and002 previously observed by lead. Earlier own replies001/004 and PR2 comment7737533213 retain their evidence.
- `TERRAIN-LEAD-006/007/008`, in_reply_to `LEAD-TERRAIN-003`: ACK. Own PR3 comment7737786870 and lead PR2 comment7738083632 report actual visual defects, protected-pixel correction, mixed C2 profiles and current verification. Shared provenance proposal received by lead; no shared edit. Neither outer apron nor TERRAIN-02 is activated. This checkpoint reports NEAR_COMPLETION, not READY_FOR_NEXT.
- Latest LIVE blob `c198dd89263d125fb433e5aa4d98d32f39366bbd`, LR-001–021 retained.
- Latest registry blob `dba2e361015572407975b5c89ad93b068c46124e` (14:13:01 UTC); README `0a1f3a9dd6d820283ea73b7265d27dc78ec7c8f8`; assigned messages `92d0e10bcd5818a5b17682e0ec0d0e7ad177dfed`.

## Remaining / independent work

Finish native-frame motion inspection/video, final unchanged native/render observers and isolated C3 ABBA; preserve all original successful/rejected media/logs, then publish exact frozen-code commit/tree and complete handoff. No owner action required. Lead-owned shared rural source/manifest refresh remains a documented integration dependency. Original source16 run49544759209 is SUCCESS and its delivery is independently preserved in recovery commit28a6a6fb40199e76787629eac1b7d1c459e91d0f; no candidate integration is claimed.

All helper commits carry `[skip ci]`; full combined Android/soak/signing/ABI/device acceptance remains with lead. No new sessions, hidden persistence, paid usage, other-branch writes or duplicate full CI. Before any planned end re-read LIVE/coordination/messages and publish UTC COMPLETED/PAUSED/BLOCKED in own status and PR.
