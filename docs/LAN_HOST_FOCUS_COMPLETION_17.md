# Wait for the final host receipt before leaving the LAN fixture

This observer/controller correction follows the actual run03 against old
runtime `a49c07b5942269c959be94a8288ea4a8a02f62c7`, using controller
`4d6f0a3e7e93816fa471d87a69b9fe69c0d2edd0`. That source and its raw failed
observations remain preserved. The production candidate is still the unchanged
`1344cb5244e61829450987b931d4b7dcb820b099` patch. This change contains no gameplay,
prepared asset, import, networking protocol or ownership policy modification.

## Actual original result

Run03 began at 19:08:22.962093 UTC on 15 December 2026. Both owned native groups
had been reaped and were confirmed absent at 19:08:50.073911 UTC. The outer
invocation took 27.195 seconds; neither peer timed out. The host exited 1 and
the client exited 0. Source, prepared inputs, controller and the official engine
were identical before and after. Both raw logs exactly match their reported
checks and contain no parse, runtime or resource-retirement errors.

Real connection, ordinary door entry, READY_DRIVER and all three captured W-key
propulsion challenges succeeded. All six lifecycle phases were reached. Nine
host assertions reproduced the actual production defect: all four blocked
intervals accepted propulsion and refreshed their control timestamp; the second
quiet foreground interval retained throttle 1 with brake 0 without a new packet.
These observations remain failures, not a successful baseline test.

One additional, independent fixture failure occurred at final shutdown. The
client successfully queued `HF_ACK:7`, marked itself done and immediately called
`lan.leave()`. The host never observed that acknowledgment before disconnect,
so its unchanged `acknowledged client DONE` assertion failed. The old fixture
mistook successful queuing for delivery. The complete old result is 44/54 host
checks and 21/21 client checks; its raw proof SHA-256 is
`e3ed9881dc220e9d7cc1d0ddacde27557e31eace3f4870e0f715bcf798e7ce50`.
The candidate was not executed with this known independent shutdown race.

## Minimal final handshake

The client now records the identifier of its successfully queued DONE
acknowledgment and continues its existing bounded completion wait. After the
host has actually received that acknowledgment through the ordinary chat
channel, it sends `HF_RELEASE:<same identifier>`. The client marks completion
only when this explicit matching host receipt arrives. It then performs the
original seat, audio-retirement, source-integrity and disconnection checks.
The host retains its original assertion that real disconnect releases the
driver claim.

This uses the same real reliable messages and existing rate spacing. It adds no
sleep, forced flush result, direct acknowledgment assignment, new timer or
network shortcut. Losing a final message remains a failed bounded run. All old
54 host and 21 client assertions remain; a successful run additionally observes
the host's release send and the client's matching receipt. Original 15/20/45
second waits, 90-second peer limit, 105-second runner limit, 120-second outer
limit with 5-second termination grace, 60 Hz physics and the 550 ms production
watchdog are unchanged.

An additive controller validator requires the actual host DONE acknowledgment
before release and disconnect, and the matching client receipt before client
completion. It runs after the unchanged original `verify_peer` validator for
each peer. The original source/input validator, READY_DRIVER validation and
existing Python tests remain unchanged. New synthetic receipt tests reject the
observed queued-ACK race, missing or premature confirmations, wrong or reused
command identifiers and early retirement. These fixtures cannot establish a
native gameplay pass.

## Native status

The revised GDScript and final handshake are **not yet parsed or executed by
Godot**. A new exact controller checkpoint and root-reviewed launch plan must
bind this observer to the unchanged a49/1344 runtime views. A fresh native grant
is required for each authorized phase. No automatic replay or assertion
relaxation follows a failure. The original source16/a49 courtesy replays remain
separate, pending and unchanged.

## Actual source-only verification

The focused suite retained all 101 prior tests and passed 16 additional delivery
receipt and controller-wiring cases: **117/117**, exit 0, 5.555 seconds of test
time. It ran from 2026-12-15T19:13:16.198822+00:00 to
2026-12-15T19:13:22.003328+00:00. All checked source bytes were unchanged
during execution; `git diff --check` passed. The raw Python log SHA-256 is
`855cdfe97c30b8c30ca0136a872cb7536ab934fe6ed02eca3aebf7137d699fe6`. The existing Python process cleanup tests
use real small Python children; all native report inputs in this suite are
explicitly synthetic. This paragraph was added after the source-only run and
does not change the tested fixture or controller. Native validation remains
pending.
