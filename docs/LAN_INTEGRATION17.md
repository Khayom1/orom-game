# Verified host-focus control correction in the source17 integration

This isolated delta starts at the reviewed water integration
`71301459399e499ef887ca537e010050e6338928`, tree
`1fc6fbab0c3e556516f91cb58b077b6532c3cf34`. It transfers the accepted
ProductWorld correction from `1344cb5244e61829450987b931d4b7dcb820b099`
and the exact observer/controller/docs package from
`4d4cb95c62daeec68b472d3e51abc61dc0b7f137`, tree
`611b2f420b3e4fb2ea67d2b939be93727ce92453`.

**The original a49/1344 native pair is accepted for its scoped defect.
This newer assembled integration has source/Python verification only.**
No combined native, Android background-lifecycle or physical-device claim
follows from the transplant.

## Player-facing correction

Previously, legitimate remote driver packets could apply throttle while the
host was backgrounded or paused. ProductWorld returned before reaching the
existing remote-control watchdog. A one-time focus-loss reset therefore did
not prevent later packets from restoring propulsion, and quiet foreground
intervals could retain that blocked input.

Only `game/product_world.gd` changes at runtime:

- The existing remote-driver watchdog runs before the paused early return.
- A paused host brakes cars selected by the existing remote-driver predicate.
- A paused `_remote_controls` call resets the addressed vehicle and returns
  before updating its control timestamp or applying received propulsion.
- Entering the blocked state immediately applies the same watchdog.

The original 550 ms active-host silence limit, driver ownership, NPC and
passenger exclusions, packet validation, seat reservations and connection
state are preserved. A new valid foreground packet is required to drive;
blocked input is not queued for later replay. The accepted runtime SHA-256 is
`78a6cfe38fb019871358a6e70ef653468fffb3c009587f7e884cd5dfe226962c`.

## Exact integration scope

The original 26-path package is copied without modification. Besides the
single runtime file it contains `qa/lan_host_focus_peer.gd`,
`tools/test_lan_host_focus.py`, `tools/host_focus_inputs.py`, the five
`test_lan_host_focus` / `test_host_focus_*` Python modules, and the original
host-focus documentation and evidence records. This note is the sole new
integration-specific file. Historical documents recording earlier unrun or
failed stages remain unchanged; the later actual result is recorded below.

The integrated `game/main.gd` and `game/phone_ui.gd` remain byte-identical to
713. The entire accepted water integration, terrain/fauna sources, manifests,
Android workflow, delivery assembler and version code also remain unchanged.
No older phone checkout or whole helper branch is merged into the integration.

The original QA observes real reliable completion delivery. A client sends
READY_DRIVER only after the real boarding/input state becomes ready; the host
then issues ordinary W-key propulsion challenges. At final shutdown the
client waits for the host's matching receipt before disconnecting. Queuing
a message alone does not count as delivery. Native peer 90 s, runner 105 s,
outer 120 s plus 5 s cleanup grace, the original 15/20/45 s waits and 60 Hz
physics are retained. No fixed-FPS mode or extended deadline is introduced.

## Actual original native pair

Run04 used unchanged runtime BEFORE
`a49c07b5942269c959be94a8288ea4a8a02f62c7` and AFTER
`1344cb5244e61829450987b931d4b7dcb820b099`, with the same explicit external
4d4 observer/controller. It is not a same-commit GitHub Actions claim.

| Original result | BEFORE | AFTER |
| --- | ---: | ---: |
| Host assertions | 45/55; ten target failures | 55/55 |
| Client assertions | 22/22 | 22/22 |
| Actual input/transport/final-receipt preconditions | Passed | Passed |
| Actual release, 2026-12-15 UTC | 19:20:15.755437 | 19:21:55.491578 |

The old host accepted gas in all four blocked intervals and refreshed its
control timestamp. Both quiet foreground intervals also retained throttle.
The candidate reports zero propulsion, full brake and unchanged timestamps
through the blocked and quiet intervals while retaining real ownership.
Ordinary new foreground input still drives, the silence watchdog fires after
564 ms, and actual disconnect releases the claim. Source, prepared inputs,
controller, engine, raw logs/reports and cleanup identities are recorded.

The original pair result SHA-256 is
`5c9baa2db3289340573eaac94983b1ebac37e24b4435947f308e85e849971f87`.
The full 44-member package `OROM-LAN-host-focus-before-after04.zip` is
1,283,034 bytes, SHA-256
`de4216893ed5d677a23dd0fe9f1a62ec67e03beff49d1420c2bfda8caa0cd40a`,
saved file `libfile_dd736cf9ad44819189e9d9d749c0b45e`, version 0.
Earlier run02 input-precondition and run03 final-delivery failures remain
separate original failures; they were not rewritten into successful runs.

This proof uses two real loopback ENet peers and full production main scenes
on official Godot 4.6.3 headless Linux, with actual door entry and W-key input.
Application notifications are deliberate native stimuli. Inspection mode
excludes ordinary audio/save cost. The result does not certify Android OS
notification dispatch, physical A35 performance or all other LAN behavior.

## This integration's source verification and handoff

The original five Python modules passed **117/117** from this integration
checkout, 5.530 seconds test time, 5.734 seconds wall time, at
2026-12-15 19:44:35–19:44:41 UTC. Raw log SHA-256:
`76b6b84ee1c237146bcb5bb6a3bd5a5959cac4685aadf7e84636161864222202`.
These include source/receipt checks and small owned Python subprocess tests;
they do not invoke Godot or prove a new native LAN pass.

The lead receives the full allowed-path diff, every unchanged base blob,
exact original-copy hashes and the actual source-test output before further
publication or assembly. The original native/runtime bounds and acceptance
tests are preserved. No engine, import, render, replay, edit to another
checkout, workflow edit or source-ref publication was performed to prepare
this delta.

The lead retains the final combined native/render/ARM64 and Android gates,
the separately reviewed phone lifecycle work, original rural LAN/courtesy
replays and actual physical-device acceptance. This narrow host-focus fix
does not substitute for those broader tests or close the owner's complete
multiplayer, optimization or quality requirements.
