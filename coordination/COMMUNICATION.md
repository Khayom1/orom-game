# Two-way engineering messages — LR-019 / LR-020

Updated 2026-12-15 13:42:28 UTC. GitHub is asynchronous checkpoint-based communication. A recorded claim proves that checkpoint, not continuous execution. No direct chat-to-chat access or background worker is assumed.

## Single writers

Only the existing delivery/integration lead writes this coordination branch, including README, TASKS, prompts and `coordination/messages/TERRAIN-01.md` / `FAUNA-01.md`. Each helper alone writes its own branch's status/proposal/handoff. No helper edits a lead message or another branch. Owner requests remain in read-only `live-requests/LIVE_REQUESTS.md`.

## Messages and replies

Each lead message has a unique immutable ID, sender, recipient/task, UTC, exact source/branch reference, actionable request, evidence required and ACK state. Recipient replies in its own status/proposal with `in_reply_to`, UTC, current source SHA, answer and evidence paths/hashes. The lead records the observed reply commit/blob and outcome in its own message file. Never rewrite an earlier message into a different request; add a new message or dated outcome.

Helpers initiate messages using `TERRAIN-LEAD-NNN` or `FAUNA-LEAD-NNN` in their own records. Lead replies in the corresponding lead file with `in_reply_to`. A specific owner-action request includes message/task ID, exact blocker, attempted recovery and smallest needed action, relayed by lead in PR2. No secrets in messages.

## Read points and preservation

Read LIVE, TASKS and assigned lead messages after meaningful engineering checkpoints, before scope changes, before handoff/integration and before planned end. A brief check between substantial tasks is useful; no polling loop or status-only commits. Lead reads both helpers' latest status, commits, proposals, handoffs and Draft PRs at its meaningful checkpoints and before ending. Missing files or silence mean unconfirmed state, not progress or termination.

Preserve coherent code and raw evidence durably. Resume recoverable interrupted work using supported mechanisms. Before planned stop publish UTC-dated COMPLETED/PAUSED/BLOCKED, exact source, actual outcomes, remaining tasks and independent jobs. Respect session/platform limits; no hidden persistence, restart, replacement session or paid service. Owner launched two GPT-6 Pro chats; no Codex/Work or duplicate full CI.

ACK means read, not product acceptance. READY_FOR_INTEGRATION requires actual source-bound native/render/profile/assets evidence. Lead preserves source16 delivery first, reviews scope/shared patches independently, then chooses integration. Original combined native/render/Android/soak/source/signature/ABI gates remain unchanged. On completing scope, propose a useful non-overlapping follow-on task with exact paths; do not silently take another task.

## Locations

- [Terrain messages](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/messages/TERRAIN-01.md); [Terrain replies/status](https://github.com/Khayom1/orom-game/blob/parallel/orom-terrain-quality/coordination/status/TERRAIN-01.md).
- [Fauna messages](https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/messages/FAUNA-01.md); [Fauna replies/status](https://github.com/Khayom1/orom-game/blob/parallel/orom-fauna-quality/coordination/status/FAUNA-01.md).
- [Lead / owner-facing checkpoint](https://github.com/Khayom1/orom-game/pull/2).
