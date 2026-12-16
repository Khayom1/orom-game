# LR-102 OROM composition preflight — exact selected-slot binding

**Exact, opt-in source rehearsal. Actual integration is held.** This utility checks how four independently reviewed source lanes could be connected to the historical #90 base, while refusing to modify, activate, stage or run a playable project. It reads only the selected source/evidence bytes, never executes component GDScript/Python, and models a receiver without creating a Game, opening a socket, rendering, saving game data, or playing audio. The only opt-in output is an atomic set of four JSON receipts in fresh private scratch.

| Pinned group | Exact immutable source |
| --- | --- |
| Historical #90 | [`b4b69a39`](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1), 16 stock verification preimages; not the current private checkout |
| Village v1 | [`69432eae`](https://github.com/Khayom1/orom-game/commit/69432eaea5f79a9b4d0a1de514861b37e6639320), 14 published files |
| LAN v2 | [`8ed819de`](https://github.com/Khayom1/orom-game/commit/8ed819de6afc63da540a7e416cab421b20fa8bd9), 11 published files |
| Tajik startup menu v3 | [`326613e9`](https://github.com/Khayom1/orom-game/commit/326613e95d31ff640d1da04733f39d4c8b8e65f9), 12 published files |
| Contextual captions v2 | [`780b96dd`](https://github.com/Khayom1/orom-game/commit/780b96dd8d5342334182140685a2074ed3650bc8), 15 published files |

`upstream.lock.json` records repository path, exact commit/tree/parent, Git blob SHA-1, SHA-256, and byte length for all 68 files. Build a clean local input directory containing exactly `base`, `village`, `lan`, `menu`, `dialogue`; in each place the locked relative paths using bytes from that row’s exact commit, not the current branch. The raw input bundle is not part of this deliverable. Missing, extra, wrong-version, altered, linked or nonregular data refuses the whole plan. The executable separately pins this input lock and the rehearsal model.

## Read-only replay / optional receipt staging

```sh
python3 -IB preflight.py inspect --bundle "$BUNDLE"
python3 -IB preflight.py demo --bundle "$BUNDLE"
python3 -IB test_preflight.py --bundle "$BUNDLE"
# This deliberately exits 2 after exact inputs verify:
python3 -IB preflight.py integration --bundle "$BUNDLE"
```

An exact demo records **31 relational source preimages** (names, source identities, exact markers and source lines), **four scenario traces with 47 events**, and eight unresolved integration holds. The 132-control author run includes three optional prior-source replacements: pass `--old-menu`, `--old-lan`, and `--old-dialogue` with files matching the refusal specimens in `source-replay.json`. Without those extra specimens the other 129 controls still run. Replaying with `-OB` yields the exact same count receipt when given the same inputs. No engine or runtime evidence is implied.

To materialize only portable receipt JSON, use a brand-new `0700` scratch directory owned by the current user on the same local filesystem. Do not pass any project, existing debug directory, worktree or user-data folder:

```sh
SCRATCH=$(mktemp -d /tmp/orom-compose.XXXXXXXX)
python3 -IB preflight.py stage --bundle "$BUNDLE" --scratch "$SCRATCH" --opt-in-source-rehearsal
python3 -IB preflight.py verify --bundle "$BUNDLE" --scratch "$SCRATCH"
python3 -IB preflight.py rollback --bundle "$BUNDLE" --scratch "$SCRATCH" --opt-in-source-rehearsal
```

Stage exclusively writes and verifies the private temporary receipt set, revalidates source inputs, then publishes the complete set using a single directory rename inside scratch. `verify` is read-only. An explicit exact rollback retires the complete set with a single rename; the original active location becomes absent and all receipt bytes remain in `retired-preflight-evidence`. A changed byte, unsealed input, wrong path or pre-existing scratch contents refuses mutation. This is an evidence transaction between compliant invocations, not a playable installer, a crash/power-loss proof, or an isolation guarantee against an arbitrary other process using the same UID.

## Required real-Main wiring — not installed here

1. **Admission and shutdown.** Keep the immutable owner lease, scene nonce, menu ticket, current storage path and source digest bound together. `intent_requested` is preparation (no load/create/enter). The symbolic admission API compares the independently observed current canonical slot basename and a typed nonzero opaque reservation together with its checked digest, original resident flags and exclusive lease evidence. A different numbered slot is refused even if both are empty and have the same digest; a replayed or changed same-slot reservation is also refused. These are fixture values, not a proof of the real private directory, storage identity or filesystem reservation. Make the exact recheck before the one-shot `world_entry_approved` result and again in the held receiver. Back, detach, timeout or cancellation first retire local route/auth/ready/start/discovery tickets; invalidate the outstanding caption in its original audience; deactivate controls and disk writers; close the old transport without letting its synchronous callbacks reenter the next scene; only then release reservations. Do not read a real user save for this source harness.
2. **New and Continue.** Actual #90 `WorldCheckpoint.setup` resets `enabled` and can immediately load; setting false before the stock call is insufficient. A reviewed managed constructor must bypass/split that call, retire the stock direct-boot fallback in managed mode, hold `Player` and `TouchControls`, and lock exact `LivingWorld` and `VillageResidents` instances before attach/setup. The symbolic New forwards `new_game` to `start_from_locked_boot(game, "new", "create_distinct_new_slot")` after held exact source proof; never substitute the occupied legacy/default slot. The adapter's `place_once` is one-shot, not permission to autosave. Continue has no village placement, delegates the original stock decoder/migrator on the exact selected data, and must interpose input holds on both `_abort_restore` and `_finish_restore` because the stock implementations enable the player. Managed saving cannot reopen until the separate slot-scoped relationship/migration result preserves stock sidecar-only relationship floats. Legacy sidecars and incomplete temp files stay untouched; either protects an unresolved default.
3. **LAN remains a view.** Exact menu v3 intent tickets stay local and separate from v2 wire identity. Menu open does not host; terminal discovery requires original route and scan; keyed join preserves the advertised key. `lan_set_ready` must dispatch only the captured generation/room/epoch/local-peer/revision and an epoch rebase expires the old action. The render-free bridge model also mints a strictly increasing private dispatch serial, so an identical same-cohort retry cannot inherit a late failure from the preceding attempt. Published menu v3 has no integrated ingress to consume a correlated local dispatch failure or timeout; the future receiver still needs that hook. This serial is local model/bridge state, not an extra field on the LAN wire. Propagate immediate adapter failures (including rejected port or interface) and eventual timeout only to the exact originating action; some Ready requests may be rate-limited with no new snapshot, never fabricate an ACK. Exact host start may be vetoed by the four known local same-lobby reasons; start/caption local identities cannot be reissued and changed accepted readiness retires a pending start, even within the same epoch. Only same roster/epoch `lobby` → `start_pending` with revision +1 → `start_held` with that same prepared revision and `gameplay_permitted:false` qualifies for display. The old `started` and any truthy permission refuse, always. Neither host nor guest enters the world or consults a solo checkpoint here.
4. **Captions only.** Bridge local host facts (current site, distance, line of sight, audience and event context) to `prepare`. An offer is not output. Re-evaluate the same proofs and reserve the authoritative target presenter before `accept_offer`; cancel exact scoped offers before detachment, and never replay them into a different context. No guest/lobby, audio, network/privacy, physical listening, lip sync, or final captions acceptance follows from the synthetic replay.

The actual game still needs a reconciled authorized current checkout, native roster/token bridge verification, held startup/restore integration, isolated runtime/physical evidence, and a separately approved release. This plan neither upgrades the older public base nor proves the current writer is idle.

Deliverable allowlist: `README.md`, `preflight.py`, `model.py`, `test_preflight.py`, `upstream.lock.json`, `source-replay.json` only.
