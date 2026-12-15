# OROM parallel engineering coordination

Prepared 2026-12-15 13:22:35 UTC for **LR-016**. This branch contains coordination only; it is not merged into the game or the owner inbox.

## Source and actual readiness

Both helper branches were created from `1cefb799ad4b6519b02ead0aded31d546c5cdf31`. **Owner-launched claims verified at 2026-12-15 13:42:28 UTC: TERRAIN-01 and FAUNA-01 have each written their own status and reported initial shell/GitHub access.** Registry records observed HEAD/status blobs. Claims do not prove product improvements or continuous execution. Lead did not launch chats. Source16 Android acceptance continues independently; native/render/export/soak stages passed.

[Two-way protocol](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/COMMUNICATION.md) · [Terrain messages](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/messages/TERRAIN-01.md) · [Fauna messages](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/messages/FAUNA-01.md)

- [Complete OROM Terrain launch prompt](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/prompts/OROM_TERRAIN_START.md)
- [Complete OROM Fauna launch prompt](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/prompts/OROM_FAUNA_START.md)
- [Machine-readable task registry](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/TASKS.json)
- [CI policy](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/CI_POLICY.md)
- [Lead / source16 delivery](https://github.com/Khayom1/orom-game/pull/2)
- [Owner-controlled live inbox](https://github.com/Khayom1/orom-game/blob/live-requests/LIVE_REQUESTS.md)

## Ownership and concurrent writes

TERRAIN-01 owns only the precise terrain/shore paths in its prompt. FAUNA-01 owns only the precise animal/animation/audio paths in its prompt. All shared files and the lead's delivery/recovery branches remain forbidden to helpers. Both prompts are standalone and include exact tests, interfaces, constraints and known limitations.

Only the lead changes this branch's README/TASKS/prompts. Helpers write status, handoff and proposals **in their own branches**, at the three task-specific paths in TASKS.json. This avoids a shared status document and competing branch ref writes. Initial status files are intentionally not claimed on behalf of an unstarted session.

- [Terrain live status location](https://github.com/Khayom1/orom-game/blob/parallel/orom-terrain-quality/coordination/status/TERRAIN-01.md) — actual claim read directly; see latest file for subsequent progress.
- [Fauna live status location](https://github.com/Khayom1/orom-game/blob/parallel/orom-fauna-quality/coordination/status/FAUNA-01.md) — actual claim read directly; see latest file for subsequent progress.

Read the latest file/branch before writing; use a fresh content SHA or current parent and non-force fast-forward. Never reset another change. If a ref advances unexpectedly, inspect the new state rather than overwrite it.

## Protocol

1. Claim: helper records task ID, UTC, branch/current/base SHA, actual environment and CLAIMED/IMPLEMENTING in its own status.
2. Work: implement inside ownership; run meaningful existing/new scoped regression, actual render/play/inspection/profile. Preserve raw failures and source/asset/license hashes.
3. Checkpoint: coherent commit/push, then update own Draft PR/status with actual source/evidence, unresolved issues and next action. LIVE and registry are re-read after important milestones and before ending.
4. Additional work: autonomous within owned paths. Outside them, record a proposal with exact paths, dependencies, proposed owner and acceptance. Do not implement until lead records ownership grant/transfer here. A transfer requires exact source/diff/evidence and acknowledgment by the receiving role.
5. Blocker: report exact error, affected scope, last durable SHA, recovery actually attempted and any needed action. Continue unaffected useful work; no busy waiting, hidden processes, paid service or limit bypass.
6. Handoff: exact final commit/tree, files, behavior changes, actual tests/raw logs, original media hashes, profile environment, licensing and shared-file patch. READY_FOR_INTEGRATION is not release acceptance.
7. Session end: read LIVE again; UTC-dated COMPLETED/PAUSED/BLOCKED in own status and PR, with remaining scope and independent CI. Completed scope does not mean completed OROM. No uninterrupted/background execution promise.

The owner launches two independent GPT-6 Pro chats manually. No Codex/Work is requested. No additional paid service or account-limit workaround is authorized.

## Integration

The lead keeps source16 delivery work active. Preserve its exact-source accepted APK/evidence first. Review helper diffs, source/asset provenance and real scoped results independently. Integrate using a new non-skip commit; no direct helper merge or feature push. Resolve shared patches deliberately, run the original combined native/render/Android/soak/signing/ABI/privacy/persistence/LAN gates. Helpers must not alter workflows or lower gates to obtain PASS.

The current workflow has an unfiltered pull_request event. Draft status alone is insufficient to avoid a duplicate full run. Read CI_POLICY.md before opening/synchronizing a helper PR. Helper skips remain pending and cannot count as release approval.

## Rolling continuity — LR027/028 (supersedes LR021 portfolio cap)

[Rolling backlog and transition gate](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/ROLLING_BACKLOG.md) now records three substantial assigned open packages per existing lead/Terrain/Fauna role. Exact scopes/dependencies/acceptance are in TASKS.json.portfolios and latest messages. Queued work is not a live session. Prior proposals and unfinished requirements remain traceable; actual resource reservations, safe handoff and no-restart/no-cost rules remain. The comprehensive requirements ledger is docs/OROM_REQUIREMENTS_LEDGER.md on integration/orom-17-quality.
