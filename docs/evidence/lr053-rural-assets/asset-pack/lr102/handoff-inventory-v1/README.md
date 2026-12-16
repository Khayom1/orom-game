# LR-102 · safe handoff inventory and exact-ref preflight

**Coordination accepted; exclusive writer and native lease remain unverified.**
The [owner transfer at d8eed3e9](https://github.com/Khayom1/orom-game/blob/d8eed3e95dd37abbb869b0a371568a380a96ec4b/LIVE_REQUESTS.md#L817-L822)
authorizes safe intake, not assuming a prior writer stopped or overriding LR-085. This source inventory records one dated read of 185 branch heads and 97 open drafts, with 27 detailed source and workflow checks. It makes no claim about unobserved local or private worktrees. The later owner ledger can change, so this is not a live roster.

## What can be used now

| Public exact anchor | What it supports | What it does not establish |
|---|---|---|
| [#90 `b4b69a39`](https://github.com/Khayom1/orom-game/pull/90), on [#41 `1b0cf1f7`](https://github.com/Khayom1/orom-game/pull/41) | Scoped headless Main: matched core routes/house and 22/22 hens, plus the frozen Highland reference | The private extended core, whole integrated game, A35 or APK |
| [#38 `f5a17e69`](https://github.com/Khayom1/orom-game/pull/38) / [#95 `c315ef73`](https://github.com/Khayom1/orom-game/pull/95) | 21 instantiated vehicles across seven classes on separate native visits; source-only minibus layout diagnostic | All simultaneous/online bodies or a fix for the reported 103.337 / 204.480 ms peaks |
| [#96 `a551db3e`](https://github.com/Khayom1/orom-game/pull/96) / [#97 `c1a12391`](https://github.com/Khayom1/orom-game/pull/97) | Exact sheep type correction and separate source survey of Chashmasor p033 home | Current-head passing sheep Main, current lease release, house occupancy or placement |
| [#83 `8df4e6ee`](https://github.com/Khayom1/orom-game/pull/83) | Older local QA identified the 11.7 mm physical calf overlap; latest source fixes a separate observer type issue | Resolution of pair motion. [Existing run 49739808527](https://github.com/Khayom1/orom-game/actions/runs/49739808527) fails at licensed-asset preparation, not a gameplay verdict; no ARM64 artifact |
| [#46 `b77b9e99`](https://github.com/Khayom1/orom-game/pull/46) | Pure isolation/lease fixtures (12/12 reported), exact scoped Linux headless smoke on #30 | Permission to start another Godot process, the actual current holder or release |
| [#2 `1cefb799`](https://github.com/Khayom1/orom-game/pull/2) / [#21 evidence](https://github.com/Khayom1/orom-game/pull/21) | Historical source16 only. The exact Dec 15 [push run 49544759209](https://github.com/Khayom1/orom-game/actions/runs/49544759209) passed build and offline soak and lists a named ARM64 archive. The matching [PR run 49544771248](https://github.com/Khayom1/orom-game/actions/runs/49544771248) separately skipped | Any APK for the later #90, private LR-092 candidate, or physical A35 pass. This inventory did not download or inspect the APK |

A GitHub PR branch-head timestamp, Actions result, native receipt and physical device evidence are different facts. The PR #90 file changes explicitly do not rerun full Highland/save/LAN testing. The ledger describes a later **private** `2e6aa94fff9b4564c575fc302b00125c340fbe25` tree: all 812 frozen #90 files plus three typed Highland QA/evidence additions, 48 bakes, 22/22 hens, 13/13 typed shoal, 495 stock supported ticks, 25/25 checkpoint and 14/14 private LAN restore. Its public Git tree lookup returned 404, meaning not accessible there, not proved absent. Do not recreate it as a substitute for the previous writer's handoff.

## Stop lines for the next owner

- **LR-092:** continue exact input/ownership reconciliation, not blind integration. #30, #90 and #38 each have different `game/world_save.gd` bytes. #30, #90 and #42 each have different `game/rural_world.gd` bytes. Compare the inherited exact blobs, not PR filenames or mergeability badges. The required functioning households, real world/fauna/vehicles, J2 placement/collision, controls/audio, same-source saves/LAN and device test remain open. Scoped evidence from different candidates cannot be added together.
- **LR-094:** desktop/mobile-renderer proxies, old source16 settings and private profiler work do not establish A35 behavior. Recover the exact worker output before any overlapping profiling work. The 30 FPS/33.3 ms target is not a result.
- **LR-095:** existing worker dispatched privately; earlier livestock Foley and background audio are not natural Tajik NPC dialogue, rights or listening acceptance. Keep audio, Main and save changes held pending the scope receipt.
- **LR-098:** previous worker received a private spawn/map/labels assignment. Preserve stable identities and existing saves; provisional labels were Ёҳғанд, Чикал and Дебланд, with ёзғанд vs Ёҳғанд explicitly distinct pending clarification. No fourth village, no evidence of a completed new-game spawn here.
- **LR-099:** previous native engineer dispatched for startup/menu/settings and offline LAN. Earlier public ENet foundations and private LAN restore are not real 2–4-player shipping flow, multi-handset tests, or a new menu. Main/save/ENet overlap LR-092 and LR-098.

The last dated J1 roster at 08:30:19 UTC counted six active, not six currently accessible or quiescent. The last named single Godot lease holder at 07:25 UTC was the #96 sheep lane. Current writers and native lease both remain **unknown**. Recover exact writer/lease dispositions, paths, heads, receipt and test scope together. If unavailable, keep affected integration deferred and work only in genuinely separate read-only or independently isolated, non-overlapping scopes. No forced stops, no extra spend and no APK/CI/PR/merge authorization.

## Replay offline

Python 3.10+ standard library. Use the exact bound ledger at owner commit above, not a contemporary branch name. If the object already exists locally, `git --no-replace-objects cat-file blob d8eed3e95dd37abbb869b0a371568a380a96ec4b:LIVE_REQUESTS.md` reads the byte-exact file. Place it in a private path and reference it as `$LEDGER`.

```sh
python3 -IB check_handoff.py --ledger "$LEDGER" | cmp - receipt.json
python3 -IB test_handoff.py --ledger "$LEDGER"
python3 -IB check_handoff.py --ledger "$LEDGER" --require-transfer
```

The checker is always read-only and never contacts GitHub, claims a lease or launches Godot. The optional `--local-git` mode independently rehashes all 27 commit objects and shared runtime file witnesses in a preloaded repository; it refuses missing objects and forbids lazy fetch. Supply `--current-refs` for fresh branch/PR mappings in the same `branches` / `open_pr_index` format as `handoff.json` → `public`. Supply `--current-ledger` independently; changes make this historical snapshot stale, even for a later benign acknowledgment.

`--proposal PATH.json` evaluates `request`, `kind`, `base_pr`, `head`, `tree` and `paths` against the pinned handoff. `inspect_read_only` and a strictly proposed `prepare_isolated_evidence` folder can pass. They do not grant new write authority. Exclusive scope, native, runtime, integration, APK, CI, PR and release claims are held. Exit **0** = read-only snapshot or proposal accepted, **1** = invalid/blocked input, **2** = handoff/authorization held, **3** = stale current comparison. The 58 refusal controls verify labels, exact refs, conflicts, unknown writer/lease, unrelated path rejection and old APK evidence containment. No runtime verification was run in this handoff audit.
