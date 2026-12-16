# LR-121 B · Handset synthetic tap gate

This is a native, standalone integration-readiness fixture, not an OROM
handset patch. One release-mode native button lives in a disposable
SubViewport. Its click counter shows only the outcome of invented inputs.
No real phone input, scene routing, gesture arbitration, player data,
storage, media, network, personal APIs, or stock files are used.

## Read-only orientation

Exact #90 source: [`b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1).

- `game/phone.gd:275–346` gates input and projects a point. Its map-owned
  touch forwards a typed touch and explicit cancellation if outside.
  The regular touch branch creates synthetic left mouse events without
  copying the cancel bit. Stock behavior was not run here.
- `game/phone.gd:133–170,349–363,701–719` clears pointer owners/hover at
  several lifecycle transitions and cancels map gestures. Clearing
  owner state is not a confirmation of native ordinary-button cleanup.
- `game/phone_ui.gd:131,142` uses focus-disabled stock action buttons;
  this fixture does not change keyboard/accessibility, text entry, swipe,
  quick settings, scroll, slider, multi-touch, or map gesture behavior.

## Proposed seam

`begin(contact, point, canceled)` checks the already-projected finite
point against the half-open intersection of the viewport and one target.
It returns an opaque, disposable permit; no native down is injected yet.
`move` trips cancellation on leave, nonfinite coordinates, or explicit
cancel. `finish(permit, contact, point, canceled)` consumes the original
permit and allows exactly one completion inside the still-current target.
Wrong, foreign, duplicate and stale permits cannot clear or complete a
new active press. `invalidate()` must be invoked on app/overlay change
or replacement of the target even when the rectangle is unchanged;
closed/hidden/disabled/detached routes deny activation. Changes in actual
geometry invalidate the permit, as does the target's native `tree_exiting`
signal, even when the same target is added back between two samples. The
gate also rejects queued-for-deletion and freed targets.

**Host policy:** all changes to target availability or action mode must
use `set_target_enabled(bool)` and
`set_target_action_mode(BaseButton.ActionMode)` (or invalidate the route
immediately before any such change). These typed setters invalidate on
change, including a disable/re-enable or press/release round trip with
no input between them. A raw native property write that immediately
reverts is not observable here: Godot does not provide a dependable
dedicated transition signal for these two properties. Do not mutate them
out of band. A raw change still present at a sample fails closed if the
target is disabled or not release-mode.

Only a permitted commit generates the balanced native mouse pair.
This intentionally does not provide continuous pressed feedback or hold
semantics for synthetic input. A future owner must supply causal tokens
from the original down, enforce target identity and raw-input ownership,
and report all focus/closure/replacement edges. The permit protects against
a different or obsolete permit, not a caller supplying a newly looked-up
**current** permit for a stale raw release with the same contact index:
that release has no independently verifiable origin. Focus-in cannot replay an
old permit. Simultaneous real pointer/UI streams and arbitrary widgets
are not supported by this one-target demonstration.

## Run and evidence

```sh
sha256sum -c docs/evidence/jarvis4/lr121-b-handset-input-gate/SHA256SUMS
python3 tests/jarvis4/lr121-b-handset-input-gate/run_headless.py
```

The runner launches an isolated copy using the existing Godot on PATH.
For an interactive view, copy the four tool files to a fresh directory
and start `godot --path <copy>` with a display. Try the four Tajik-labeled
test controls. Only the valid sequence advances the counter.

On **Godot 4.8.stable.official.6b1d9928d**, the real standalone project
booted and returned **HANDSET_GATE_PASS 44**. The isolated native
BaseButton witness reproduces an ordinary mouse-up without the original
touch cancellation as one click. In the new fixture, cancel, outside,
outside-and-return, reopened route, view/target hiding, layout change,
disabled or detached targets generate neither a native down nor an action.
Valid cold-start and post-reattach clicks each fire once. An independent
review reproduced three transient target-state leaks against the parent
`ead2b292173730d20d39768e245a6d28d1597933`. The updated native suite checks
the two round trips through the typed gateway and the actual native
same-target detach/re-add, with no pointer sample during any transition.
Old leases stay retired and a fresh lease still produces exactly one click.
This is native
headless synthetic evidence: not a stock bug reproduction, exact Godot
4.6.3, touch A35, visual-render or assistive-technology proof. No APK,
remote action, dependency download, paid resources or shared integration.
