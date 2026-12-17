### LR-054–112 and LR-117

The owner lines and historical report lines below refer to [LIVE_REQUESTS.md at 71b432d](https://github.com/Khayom1/orom-game/blob/71b432dc2a74fc07db9cd170cc1ce3573877d368/LIVE_REQUESTS.md). Product paths refer to PR #2 at `1cefb799` unless a different commit is specified. `R/` means `assets/rural/reference_pack_lr053/`. `E/` means `docs/evidence/lr053-rural-assets/asset-pack/`. Detached assets and source reviews remain subject to LR-131. Earlier reviewers' results describe their original scope.

| ID | Owner line and requirement | Evidence and scope | Remaining work or disposition |
|---|---|---|---|
| LR-054 | 492 · Separate J1/J2 ownership | Initial dispatch complete, lines 1036–1059 | Preserve boundaries and history under LR-103/131. |
| LR-055 | 500 · Independent rural references and assets | #49 `a930c75` adds five pairs and provenance in `R/` | Inspect in actual lighting before placing. |
| LR-056 | 507 · Final inbox check and shared rules | J2 acknowledged at 1055 and 1217 | Recheck revision at milestones and close. Respect STOP. |
| LR-057 | 514 · J2 acknowledgment and package status | Recorded at 1053–1056 and 1218 | Preserve attributable reports. Do not speak for J2. |
| LR-058 | 521 · Separate progress reports | Both delivered at 1063–1086 | Historical snapshot only. |
| LR-059 | 526 · No cross-team interference | Both acknowledged at 1073 and 1084 | Verify ownership before overlapping changes. |
| LR-060 | 531 · Local fauna, four cow and calf looks each, 12 farms | Partial. `game/rural_fauna.gd` has goats. #61 `2618c9a` proposes 48 animals and 16 enclosures in `assets/livestock/lr060_inventory.v1.json` | Complete species, rigs, calls, feeding and weather care. Verify visible ownership, save, LAN and mobile load. |
| LR-061 | 540 · J2 engineering and review staffing | Former allocation reported at 1093 and 1118 | Superseded by LR-093, 116 and 131. |
| LR-062 | 547 · Eight local trees | #64 `bdf0be4` includes eight forms and two seasonal pairs in `R/lr061/orchard` | Check placement against #94 `883ace1` before use. |
| LR-063 | 553 · Twelve ground plants plus clusters | #64 `R/lr061/riverside` contains 12 forms, four clusters and a separate willow | Compare repaired far meshes at `ce42720` with near forms. |
| LR-064 | 559 · Eight stone and gravel forms | #64 `R/lr061/stone` has eight pairs with scale and proxy records | Validate collision and scale at riverbanks. |
| LR-065 | 565 · Twelve timber and yard props | #64 `R/lr061/timber` and `props` have six pairs each | Check physical clearance and scale on occupied plots. |
| LR-066 | 571 · Reusable atlas and mobile budgets | #69 `d5ce6ed` adds `R/lr061/materials/atlas.png` and UV examples | Verify actual import, texture memory and LOD transitions. |
| LR-067 | 577 · Rolling review and backlog | J2 checkpoints at 1102 and 1217 | J2 dispatch ended under LR-131. Preserve unresolved defects. |
| LR-068 | 583 · Family history, property, calendar, weather care | Detached `a627ebd` and `dd43978` in `assets/population/`, calendar pilot `9ce00e2` in `qa/` | Bind 40 families and 12 herds to plots. Replay multi-day work, travel, water, shelter and reload. |
| LR-069 | 591 · Staffing and progress report | Delivered at 1116–1121 | Historical report only. |
| LR-070 | 596 · Vehicle dynamics and cold loads | Partial. #38 `f5a17e6` had 21 vehicles over visits. `e3a0eac` adds `game/compact_traction_split.gd`, `75d2ac8` profiles minibus | Reconcile with LR-127–130, fix rough-road and frame-time failures, exercise handling, damage, sound, saves and LAN. |
| LR-071 | 604 · Six-view art review | #79 `3326a10` adds three comparative pairs in `R/lr071` | Reassess materials and shapes in ordinary play. |
| LR-072 | 610 · Seasonal, health and age changes | #80 `0a66d68` includes 12 pairs in `R/lr072` | Integrate variation against calendar and viewing distance. |
| LR-073 | 616 · Sixteen everyday props | #82 `2f0d20e` has eight courtyard and eight utility pairs in `R/lr073` | Reconcile nursery normals at `ad1c80c` before placement. |
| LR-074 | 622 · Eight terrain material sets | #76 `84f0351` has albedo, normal and roughness in `R/lr074` | Check seams, tiling and mip cost against optional `2608206`. |
| LR-075 | 628 · Asset comparison gallery | #88 `6763d9c` ships `E/lr075/index.html` and checks | Use as reference. Verify new visuals on the game camera. |
| LR-076 | 634 · Refill visual work after review | Five asset deliveries recorded at 1169 and 1221 | J2 dispatch superseded by LR-131. |
| LR-077 | 640 · Check Persistent support | Past capability checks at 1156 and 1164 | Report only observed current support. |
| LR-078 | 647 · Allow Persistent instead of Ultra | Cost check held at 1162 and 1165 | LR-089 changed entitlement requirement. No paid fallback. |
| LR-079 | 654 · Switch only at safe handoffs | Early blocker at 1168–1171 | LR-089 and 116 supersede the earlier model rules for JARVIS. |
| LR-080 | 661 · Measurable quality improvements | Partial. #92–94 record `R/lr080` repairs and `E/lr080/placement` clearance | Recreate matched baseline and candidate scenes, profile and repair regressions. |
| LR-081 | 669 · Intake and routing | Historical checkpoint and 10-minute watcher evidence at 1180–1198 | Recheck exact revisions under current directive. No watcher restart. |
| LR-082 | 677 · Report mode transition | Zero Persistent launches then reported at 1189 and 1194 | Historical report superseded by LR-089. |
| LR-083 | 682 · Native event intake | Blocked at 1200 and 1207. PR-only events did not cover direct file updates | Keep event activation off under STOP. |
| LR-084 | 689 · Authenticate, deduplicate and bound events | Offline checks `106187b` in `E/lr084/intake` and `cd2c3f7` in `E/lr084-quality-gates` | Live sender verification and isolation unresolved. No production activation. |
| LR-085 | 698 · Separate consolidated APK approval | Standing. `.github/workflows/android.yml` takes unfiltered pull requests, plus main and feature pushes at PR #2 | Prevent incidental builds. Recheck triggers and approval before consolidated export or distribution. |
| LR-086 | 707 · Execute eligible mode transition | Initial limitation recorded at 1241 and 1244 | LR-089 records later handoffs. |
| LR-087 | 713 · Houses, shops, clinic, school and police | `E/lr087` detached homes `ec2a1e2`, stores `284c82d`, clinic `8e6b7fe`, school `fa4ccb3`, visitor office `2a20de7` | Build a distinct fictional police service. Check local architecture, doors, interiors, signs, paths and routines. |
| LR-088 | 720 · Require Persistent when supported | Blockers recorded at 1258 and 1265 | LR-089 supersedes entitlement check. |
| LR-089 | 726 · Confirm native use without charges | Earlier J2 and J1 launches reported at 1275 and 1280 | Old launches give no evidence of current mode. Preserve cost boundary. |
| LR-090 | 733 · Staffing and urgent reserve | Historical arrangement at 1276 | Corrected by LR-091. |
| LR-091 | 740 · Seven seats including coordinator | Applied at 1282 and 1287 | Reserve superseded by LR-093/094, staffing later changed by LR-116/131. |
| LR-092 | 746 · Combined candidate and regression | Partial. `87ceda1` in `E/lr092-catalog-v2`, grocery `f21a40f`, visitor overhead `6795574` | Assemble reviewed visual and gameplay dependencies. Verify doors, vehicle use, saves, startup, offline and LAN on same candidate. |
| LR-093 | 754 · Iterative quality and A35 optimization | Partial. `game/device_benchmark.gd`, `docs/PERFORMANCE_DEVICE_05.md` and isolated `5fe5ba6` | Measure matched start, fog and dense village CPU/GPU, p95/p99 and memory. Verify variant, thermals and battery on a phone. |
| LR-094 | 762 · Retest failures and mobile performance | Overlaps LR-093. `5fe5ba6` has `E/lr103/a35-readiness-v1.2` with synthetic inputs | Profile driving, streaming, NPC and fauna peaks. Validate adaptive quality against 33.3 ms budget. |
| LR-095 | 770 · Contextual Tajik dialogue and natural audio | Partial. `game/dialogue.gd`, `game/audio_manager.gd` and isolated 58 caption rules in `780b96d` under `E/lr102/dialogue-context-v2` | Reconcile rights, distinct voices, species and engine/surface sound. Exercise interruptions, memory, overload and listening. |
| LR-096 | 780 · Real available workers | Both snapshots at 1355 and 1358 | Historical reports only. |
| LR-097 | 785 · Resolve blocked asset handoffs | Six source deliveries at 1377–1382. `E/lr087` includes school `2cc0f46`, clinic `04ad538`, shop edges `73964ec`, visuals `9cf0e32`, house transport `b5a0966`. Consumer `b07e205` | Replay far visibility, entrance clearance and collision in Godot. |
| LR-098 | 792 · Three names and safe new-game start | `69432ea` in `E/lr102/village-start-v1` maps sarband → Ёҳғанд, bogiston → Чикал, chashmasor → Дебланд. Baseline `game/main.gd` starts at shore | Revalidate first village feet on exact terrain. Preserve loaded positions, IDs, signs, map, dialogue and LAN. |
| LR-099 | 798 · Tajik startup and 2–4 local players | Partial. `game/lan_session.gd` has ENet. `326613e` and `8ed819d` contain detached menu and lobby in `E/lr102`. Lobby start held | Connect solo/continue/settings and discovery/manual join. Test synchronization, fifth rejection, recovery and independent saves. |
| LR-100 | 805 · Vacancy snapshot | J2 snapshot at 1385 | J1 retired under LR-103. Do not infer current slots. |
| LR-101 | 810 · Asset fixes and compatible catalog | Six source handoffs at 1402. `E/lr101` overlay `d11bc5a`, consumer `fd78a55`, compatibility `fc9bcd9`, clinic atlas `6aedb90` | Check pinned dependencies, actual memory, regressions and rollback before enabling. |
| LR-102 | 817 · Safe transfer from J1 | J2 inventory `dc94cc7`, preflight `4db460c`, relationship preservation `b886f1a` in `E/lr102` | Preserve legacy data. Reconcile public source separately from unavailable private work. |
| LR-103 | 825 · Retire J1 and reconstruct | `a7682e9` in `E/lr103/assembly` and new-only desktop source `dce065a` | Preserve J1 work and address remaining integrated Continue and resource checks under LR-131. |
| LR-104 | 832 · Independent release-trigger audit | Historical audit at #90 `b4b69a3` in `.github/workflows/android.yml` | Repeat against target refs before every remote write. |
| LR-105 | 838 · Reserve SC-001 population validator | `942cf32` and `fc783a1` contain `tools/standard_chat/` and matching tests | Reuse existing tests under LR-112 transfer. |
| LR-106 | 844 · Connected settlements and services | Partial. `game/rural_layout.gd`, 40-family roster `a627ebd`, fleet #38, livestock #61, source-only geometry `6d1e63b`, `cdedeea`, `7e38ec8` under `E/lr106` | Check 159 people, 40 homes, ownership and 16 enclosures. Traverse roads both ways. Verify shops, school, clinic, regional health and separate safety service, saves and LAN. |
| LR-107 | 855 · Independent visual portfolio | Initial proposal at 1462, delivery at 1495–1508 | LR-109 released exact paths. LR-131 ends J3 work. |
| LR-108 | 862 · J3 protocol and first lichen asset | `2d9345f` in `assets/jarvis3/j3-001-lichen-swatch` | Retain provenance and retest on the project engine. |
| LR-109 | 871 · Six isolated nature packages | `assets/jarvis3/` has lichen, scree, reeds, water, sky and scatter on separate commits `2d9345f`, `b68ea7e`, `7e2713c`, `486bb20`, `a4f8edd`, `3b17e77` | Historical imports used 4.8. Test 4.6.3 rendering, seams and actual placement. |
| LR-110 | 883 · Per-task evidence and status | J3 at 1495–1508, J2 at 1588 | Preserve authorship, blockers, failures and scope at handoff. |
| LR-111 | 887 · Six J4 accessibility and UX tasks | Published under `tools/jarvis4/` and `assets/jarvis4/`, lines 1552–1564. Lint, icons and text fixtures delivered | Browser checks for touch layout, legend and onboarding held at 1710. Verify game UI, safe areas and scaling. |
| LR-112 | 900 · Transfer portable validators | SC-001 caretaker join `d4829ce` under `tools/standard_chat`, catalog `1951c2e` under `tools/jarvis3`, receipts, UI and schema `4ea93fe`, `055cb3e`, `fbada5b` under `tools/jarvis4` | Reuse on current data. Actual ownership, dynamic UI and gameplay integration stay open. |
| LR-117 | 907 · Separate driving rights, occupation, use and ownership | Synthetic-only `dbe31d8` in `docs/evidence/lr117-eligibility-source-review`. 84 unknown adults and 75 ineligible minors. Six transport jobs confer no permissions | Resolve p023 and property pins. Verify real service, borrowing, fallback travel, parking, authorization and per-village counts. |
