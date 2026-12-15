# Host foreground control safety — isolated candidate

Base: `a49c07b5942269c959be94a8288ea4a8a02f62c7`. This candidate is separate
from the prepared, unchanged source16/a49 rural service replays. Those replays
and their original deadlines remain pending; this task does not replace them.

## Concrete inherited path

ProductWorld's physics callback returned while paused before reaching its
550ms remote driver watchdog. Vehicle focus loss reset controls once, but
subsequent legitimate remote driver packets still passed LanSession's host,
ownership, rate and finite-value checks and ProductWorld applied them. A host
engine that continued ticking while unfocused could therefore retain remote
propulsion while the watchdog/world snapshot bridge was suspended. This path
also exists in source16; independent lifecycle flags did not introduce it.

## Narrow production delta

Only `game/product_world.gd` changes:

- The existing watchdog runs before the paused early return, with its original
  550ms wall-time threshold and original remote-driver predicate
  `seat_owners.get(car_index * 4, 0) > 1`.
- While paused/unfocused, that same predicate brakes the remote-owned cars.
  The notification handler runs it immediately on entering the blocked state.
- A blocked `_remote_controls` call resets the legitimately addressed car and
  returns before refreshing its timestamp or applying propulsion.

Seat ownership, NPC reservations, passenger rules, connection state, transforms,
packet format and driver inference are unchanged. The watchdog predicate does
not select NPC-owned or passenger-only cars. Local-driver notification behavior
is retained. After both independent application blockers clear, driving needs a
new valid received packet; no blocked value is queued for later application.

## New independent regression

`qa/lan_host_focus_peer.gd` instantiates two full main scenes with real ENet.
The client stages only its initial player position beside the existing beach
car, uses the real door/seat request and ordinary W-key controls. The host's
application notifications are deliberately staged native notifications, not
claimed physical Android background events.

The sequence checks actual continued valid driver packet arrival under focus
loss, application pause, duplicate events and both partial release orders.
It observes zero propulsion/full brake, unchanged control timestamps, retained
seat ownership and no disconnect. Two quiet foreground intervals prove no old
blocked input is replayed, followed by new authorized control packets. A final
client-silence phase retains the original550ms active-host watchdog check.
Disconnect then releases the original driver claim normally.

The fixture uses inspection mode, so it does not establish ordinary ambient,
vehicle or microphone audio behavior. It collects any extant native playback
references and waits for real retirement. Existing fleet/rural/NPC-reservation
tests are unchanged and remain separate required integration evidence.

The new runner is `tools/test_lan_host_focus.py`. It requires fresh output,
an exact committed consumer, a current prepared-input receipt and the official
4.6.3 executable. It preserves source/input/engine identities before and after,
both original logs/reports and cleanup status. Native peer90s and runner105s
are bounded; use an external120s wrapper with5s kill grace. No fixed FPS or
time-scale override is added. A baseline failure is retained as a failure.

```sh
timeout --signal=TERM --kill-after=5 120 python3 tools/test_lan_host_focus.py \
  --godot /absolute/verified/Godot_v4.6.3-stable_linux.x86_64 \
  --project /absolute/fresh/consumer --commit FULL_COMMIT \
  --prepared-receipt /absolute/current/import-view-proof.json \
  --output /absolute/fresh/evidence-directory
```

Marker: `OROM_LAN_HOST_FOCUS_OK`. Each native peer must emit exactly one
`OROM_HOST_FOCUS_PEER_OK`, every raw assertion must agree with its report, and
all6 lifecycle observation phases must be present. Partial reports, missed
packets, refreshed blocked timestamps, residual throttle, missing braking,
wrong sources, errors or leaked resources cause refusal.

## Evidence status

This initial checkpoint is source/static preparation only. The25 synthetic
positive/negative receipt checks passed on15December2026,17:58:14UTC, with a
clean `git diff --check`. Their raw output SHA256 is
`ded9572cfa68313d09318c17a208bcf26ca480dc6e7d28e80680f22f7853da52`.
The final negative case prevents zero-gas packets from being presented as a
real propulsion challenge. These Python fixtures are not network evidence.

No native process, import, original baseline reproduction or candidate LAN
run has yet occurred. Native results and exact raw failure/success hashes
must be added only after the parent grants an exclusive engine slot.
