# Boghiston household 01 — distinct technical bases and Rustam R12 review

Canon source: [frozen roster](https://github.com/Khayom1/orom-game/blob/a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e/assets/population/roster.v1.json), blob `7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0`. Four separate working physical shapes now exist; this is not a completed household. Ages in the roster describe fictional people, not validated anthropometry.

| Actor | Technical status, not art acceptance |
| --- | --- |
| `bog_rustam` / Rustam, 38 | R12 short-cropped review with R9 eyes, matte dermis and existing clothing and 22-joint gait |
| `bog_mavluda` / Mavluda, 36 | Separately shaped neutral adult female fit, rigged and tested; person-specific appearance and clothing are not complete |
| `bog_family_01_n01` / Mahina, 12 | Independently shaped neutral adolescent fit, rigged and tested; no finished look or choreography |
| `bog_family_01_n02` / Mehrzod, 8 | Independently shaped [C8 fit](https://github.com/Khayom1/orom-game/commit/376405037c3624a19db9276db38f328c82738513); C10 is deliberately not assigned to him |

## Rustam

Raw R12 was 29,557,884 B, SHA-256 `dd8a7b36c2283d0f8b9aab3d526f1774a62132017b870a2ab99988dcb2d8c7d3`. Exact compact GLB **23,103,268 B** (about −21.8%), SHA-256 `14575b5b37b3b44baf600158a596037ada83dd8e0aab07543f830eef45b36704`. Decoded texture hashes and dimensions are matched in Godot 4.6.3; lossless WebP under its supported extension, no 4K near-head downsample. All seven settled Mobile/Vulkan software view PNGs (including walking) independently matched the source byte-for-byte. All 465 detached gait results match the prior R7E controlled result except artifact hash. Unlike R10/R11, R12 removes the original scalp highlight patch and retains a coherent short silhouette: prior highlight ROI pixels above 150 luma moved 11.51%→0%; aligned micro-shift p95 residual across three jumps was 11.42/2.88/11.66→1.95/0.98/2.01 in 8-bit display codes. The crop deliberately lowers the silhouette about 15.9 mm; this is not pixel equivalence to the old haircut. Temple shading, sparse top specks, brows/stubble and fixed facial expression remain limitations. Preferred for review only, not photoreal sign-off or mobile hardware validation.

## Individual neutral fit controls

Mavluda input GLB `4bf34d0984f82ee114727d69f16169413ef2193ddbf56e53481cd30162e6b8ff` (1.5891 m technical height; capsule 1.65 m × radius 0.29 m). Mahina GLB `e6c855e8cd3464eb790771f93f199d0be6097d975fcdd96280768024efeffa00` (1.3121 m technical height; capsule 1.38 m × radius 0.24 m). Separately morphed and fitted with CC0 [MPFB data](https://github.com/makehumancommunity/mpfb2/blob/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/LICENSE.md), age authoring values .58461538 and .22916667; all 53 local rest transforms differ across the pair despite compatible name order. At equal height their topology-matched vertex RMS difference is 14.31 mm; Mahina also differs from almost equal-stature generic C10 by 8.718 mm RMS and 53 rest transforms. No reuse of someone else’s facial identity.

Both separate Godot checks replayed exactly byte-for-byte: 368 assertions, 118 settled floor ticks, wall stops .90929 m and .95901 m respectively, within 1 mm of the fixture limits. C8’s distinct 368-check fit is also independently verified. These are technical, unclothed non-image controls with fitted geometry and detached neutral ground support, not walk tests for these identities. The technical body files are not published with this evidence.

The generic C10 motion and clothes were deliberately tested together in a separate scratch scene; P1 is improved but still has heel-roll and residual flexion defects, so it is not the completed Mehrzod model. The prior R7E review archive remains on the detached GitHub branch. **0/40 households are finished.** No world, stock/runtime or main branch changes, merge, APK, hardware or distribution.
