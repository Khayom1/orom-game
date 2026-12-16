# LR-121 A · native context policy

This isolated extension to J4-011 handles the interval between touching the context control and proposing an interaction. It neither owns the joystick nor selects world targets. It is a pure GDScript `RefCounted`, not a gameplay component. No game imports, nodes, raycasts, action callbacks, real services, writes to saves or production wiring.

Read-only provenance:

- J4-011 `51639c0d04396e5b233acd59849ed61bc482667b`: context contact ownership and cancellation. This package adds a decision layer after hit testing, not another router.
- #90 `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree `c22088d6472efbd1a9651ac522fd330dc6aa524b`: `game/interaction.gd` lines 56–125 and 314–330 inform visibility, range, dual clearance and target pinning. `game/touch_controls.gd` lines 6, 206–212, 237–242, 293–298 inform the 480 ms threshold and suppression of a second short action. Those files are not modified.

## Contract for a future adapter

Use one policy per local player lifetime. Tickets belong only to that instance and are not authorization tokens. A J2-owned adapter would have to supply a truthful sample, including each of these fields:

| Evidence | Required value |
| --- | --- |
| `target_id`, `target_epoch`, `action` | Displayed candidate: positive integer ID, nonnegative integer revision and supported string action. |
| `current_target_id`, `current_target_epoch`, `current_action` | Independently refreshed authoritative candidate. All three must match. Advance the revision on replacement or invalidation, including reuse of the same ID. |
| `focused`, `enabled`, `target_alive`, `visible`, `eye_clear`, `hand_clear`, `available` | All literal booleans, all true. The host owns visibility, both clearance queries, occupancy, relevant mode checks and eligibility. Unknown is not clear. |
| `distance_m` | A finite nonnegative number measured to the appropriate interaction point. |
| `hand`, `held_id` | String `free` with integer 0 or `carrying` with a positive integer object ID. The held object cannot silently change. |
| `focus_epoch`, `sample_ms` | Nonnegative integer focus revision and monotonic milliseconds. Advance focus revision on disruptions, even if focus is restored between events. |

1. `inspect(sample, now_ms)` is only a hint. Claims begin with `begin(pointer, sample, now_ms)` on an owned nonnegative mobile pointer. Keep its returned ticket; a second claimant is ignored.
2. Send `observe(sample, now_ms)` during a press **and** confirmation, including invalidations. It never proposes an action. Hints and observations accept samples up to 120 ms old. Press, release and affirmative confirmation require samples acquired at their respective event time, not a reused scan. The event and its sample use one timestamp, and consecutive edges must advance it. Same-millisecond edges fail closed.
3. Only `release(pointer, ticket, sample, now_ms)` can resolve a tap or hold. This fixture deliberately resolves holds on release, unlike #90's timer; there is no automatic action while waiting. Under 480 ms is a tap. At 480 ms or longer, only a supported hold is eligible. At 5000 ms the press expires.
4. `confirm_needed` is not a proposal. A separate positive choice calls `confirm(ticket, true, sample, now_ms)` before 3000 ms elapse. Negative or non-boolean answers cancel. A release cannot double as confirmation. The host must keep dialog focus local and call `cancel()` on dismissal, lost focus or viewport reset. For a single cancelled contact, call `cancel_contact(pointer, ticket)` instead; stale cancels cannot revoke a newer finger claim.
5. A terminal `proposed` result carries the action, gesture, ticket, captured binding and sample timestamp once. Never route its action string straight to gameplay: only an authorized host could revalidate it, apply interaction/animation policy, and perform an effect. There is no such host here.

Fixture allowlist: pickup (free, 0.85 m), place (carrying, 0.85 m), vehicle entry (free, 2.18 m; hold proposes `vehicle_hold`), borrow vehicle (free, 2.45 m; confirmation required). Placement's illustrative bound, timeout values and critical classification are not claimed as approved gameplay rules. `place` is a local intent, not a mapping to #90's secondary input. No caller label or critical flag changes the allowlist. A missed invalidation that never reaches the policy and never changes a revision cannot be inferred.

## Reproduce

From the repository root with Python 3 and an existing Godot executable on PATH, or set `GODOT` to its absolute path:

    sha256sum -c docs/evidence/jarvis4/lr121-a-context-policy/SHA256SUMS
    python3 tests/jarvis4/lr121-a-context-policy/run_native.py

The runner copies only the standalone project, policy and test script to a temporary directory, redirects the user/cache roots there, and runs `godot --headless --path <copy> --script res://test_context_policy.gd`. Nonzero exit, engine errors/warnings, partial assertion count or missing success marker fail the replay.

## Author evidence · 2026-12-16 UTC

Native Godot headless runtime, synthetic evidence dictionaries, **4.8.stable.official.6b1d9928d**. Clean copy exit 0:

    eligibility: 21
    invalid evidence across hint, press, release and confirm: 462
    tap and hold: 43
    pin, owner and cancellation: 35
    critical confirmation: 52
    time, freshness and expiry: 16
    context-policy checks=629 failures=0

Counts are assertions in six groups, not device trials. Cases include missing and malformed fields, nonfinite distance, exact thresholds, expired or reversed time, stale samples, mismatched or recycled targets and contacts, changed held item, transient occlusion, critical downgrade attempts, refusal and replay. In separate throwaway copies, shifting the hold boundary by 1 ms, removing hand-clearance gating, changing the critical action, dropping the pinned target revision, and accepting stale presses each caused a nonzero test exit. The original passed again.

**Not tested:** target Godot 4.6.3, actual world/physics data, on-screen HUD, physical touch, mobile performance or device acceptance. This is source-level integration preparation only. No CI, APK or release.
