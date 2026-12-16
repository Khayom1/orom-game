# LR-121 A · tap-to-context integration probe

This is a narrow bridge contract exercised against a router-event double and a
context-evidence double. It is **not** a live integration. It imports no existing
router, context service, stock game, animation, phone or inventory code.
`drop` and `pocket` are generic held-prop previews; neither changes the hand,
puts away a phone, drops a body, or writes inventory. `borrow_vehicle` is a
critical preview, not permission or actual borrowing. Every result explicitly
sets `performed: false`. Test IDs, reach values and time limits are synthetic.

## What the existing packages do not provide together

- Native touch `f6b0717ca54425ebd024bdd59ce90c47f6944717`,
  `touch_router.gd` lines 160–180 and 207–213: the current drain gives an
  aggregate context counter, not a per-interaction start/terminal pair.
  A counter cannot bind a world snapshot to the particular winning finger.
  The probe explicitly rejects aggregate events. No changes to that package.
- Context policy `da1bc64504845c619cb0d678a7ca29aa844f7ebc`: expects a
  fresh pinned target sample on press/release/affirmative confirmation. A live
  integration also needs ordered hand revisions to reject an interruption with
  a held prop that looks unchanged by the next sample. The demonstration uses
  a wholly synthetic context partner, not the earlier policy or its action
  catalog. Hold resolution remains in that earlier policy, not this probe.
- Read-only #90 `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`,
  `game/product_world.gd` lines 380–409 and `game/interaction.gd`
  lines 272–281: stock paths independently recheck the intended target or
  actual hand/eligibility across transitions. Nothing here changes those paths
  or fabricates real clearance, item handling or authorization.

## Minimum handshake illustrated

| Producer | Per-event contract |
| --- | --- |
| Router double | The single owned context contact supplies `kind` (`down`, valid `tap`, or `cancel`), `role` (`context`), nonnegative `contact`, strictly increasing positive gesture `serial` on each new down (also attached to its terminal), boolean `inside`, `layout_rev`, and `time_ms`. Compute actual hit geometry in the router, not from an old radius. Change layout revision if hot-zone geometry changes. |
| Context double | The displayed `target_id`, `target_rev`, `action` must match independently refreshed `current_target_id`, `current_target_rev`, `current_action`. It also supplies `layout_rev`, `focus_rev`, `hand_rev`, `hand`, `held_id`, `distance_m`, `sample_ms`, and boolean `focused`, `available`, `visible`, `clear`, `hand_ready`. Increment revisions on invalidation even if the same ID, hand mode, or focus returns. Clearing or changing hands may not resurrect a retired claim. |
| Bridge | `edge(event, live, now_ms)` pins only a valid down and a matching tap. Press and terminal evidence must be collected at that event's time. `observe(live, now_ms)` takes no action, but revokes stale claims even while waiting for a dialog. It accepts evidence up to 120 ms old. `revoke()` clears local intent on any external interruption. If a terminal is lost, the 480 ms tap deadline retires it; a later fresh down can start a new claim without reusing an old tap. |
| Dialog | An independently focused confirmation control would call `dialog(ticket, answer, live, now_ms)`. That must happen after the touch release and before the 3 s deadline, with fresh evidence for the same target, hand and layout. Only literal `true` progresses to a one-shot preview. A tap, caller label, truthy value, stale ticket, or hidden authorization hint cannot confirm. |

Clocks and routing records in this fixture come from cooperating local test
doubles. Its validation and tickets are not a security/authentication system.
A real handoff would need a separately authorized J2 contract on current target,
radius/clearance, hand state/revision, held ID and independently authorized
action. The touch producer would need additive owned start/terminal semantics
and a known layout/policy clock. An adapter would have to wire actual display
focus and re-check on real contact or authorized execution. No integration
readiness claim beyond these precise contract gaps.

## Reproduce and evidence

From repository root, with Python 3 and an installed Godot on PATH (or an
absolute executable path in `GODOT`):

    sha256sum -c docs/evidence/jarvis4/lr121-a-interaction-probe/SHA256SUMS
    python3 tests/jarvis4/lr121-a-interaction-probe/run_native.py

Run 2026-12-16 UTC on **4.8.stable.official.6b1d9928d** headless. The runner copies
an explicit local allowlist into disposable project, home and cache paths.
Complete marker and native assertions are required; no downloads.

    held-object drop/pocket previews: 42
    typed edges, one owner, interruption and layout: 45
    stale radius, identity, hand and live evidence: 173
    critical dialog separation and negative paths: 101
    probe checks=361 failures=0

Five discarded one-defect copies failed independently on wrong-serial acceptance,
missing hand revision pinning, absent reach bounds, downgraded critical
classification, and same-timestamp confirmation. The exact original passed
again. These are synthetic assertions on an actual native engine, not device
trials. Target 4.6.3, graphical/device/multitouch, real stock, authorization,
world contact, saves and on-device integration remain untested. No APK or CI.
