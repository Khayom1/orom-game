# Host-focus fixture: wait for actual client driver input

This is a QA-only successor to controller
`6d6a3fd12bf10c72c76131c6c735618e86a75fb7`. The production candidate remains
the unchanged ProductWorld patch from `1344cb5244e61829450987b931d4b7dcb820b099`.
No production file, prepared asset, import, physics input rule or lifecycle
implementation changes here. The revised native fixture is **unrun**.

## Actual failed precondition

The authorized run02 used old runtime
`a49c07b5942269c959be94a8288ea4a8a02f62c7`, controller6d6a and original fixture
SHA256 `8b0a78e7882805ee1bc44f761f9ed6f31801db1f0cc69db1387c7f7969473621`.
Fresh preflight verified657/663 tracked files across the two prepared views,
1260 prepared entries,395 native resources,274 raw/import MD5 bindings, and
the official engine. Only the BEFORE process pair was launched.

The actual two-peer invocation ran from18:37:46.653133 to18:38:44.898817UTC on
15December2026:58.245689911s. Real ENet connection, ordinary door entry and
authoritative driver ownership succeeded. The host then received122 genuine
control packets, all with gas0.0. Its initial foreground drive assertion failed
before any host-background phase. The later client timeout/ownership assertions
are consequences of that host teardown, not independent production findings.
Both peers exited1 with no native parse/import/runtime/resource-leak errors.
Both groups were reaped/gone; source, prepared inputs, controller and engine
hashes were unchanged. Release was18:38:52.551069UTC.

This result **does not reproduce the proposed background-control defect** and
does not accept the production fix. The candidate was not launched or retried.

The original client log places `HF_ACK:1` before its completed driver-entry
assertion. The source explains the race: the host waited only for authoritative
seat ownership, which can precede completion of the client's1.10s boarding
transition. `TouchControls._input` returns while input is disabled. Consequently
the fixture's single early W keydown was discarded. Early received packets had
brake1/gas0, followed by brake0/gas0 when the boarding transition completed.

## Minimal sequencing repair

The client retains its existing15s entry wait, now also checking actual enabled,
vehicle and driver input flags, with Phone Focus absent. It observes those
states and sends a real `HF_ACK:READY_DRIVER` through the existing chat channel.
The host includes this acknowledgment in its existing20s authoritative entry
condition. It then sends the original first DRIVE command.

Each DRIVE still submits an ordinary `InputEventKey` W through
`Input.parse_input_event` and waits the existing3 physics frames. An added
observation requires that W actually reached `keyboard_keys` and that the normal
`drive_input()` returns propulsion without braking. The fixture does not assign
those fields, invoke a production shortcut, or directly set vehicle controls.

The native report validator adds a readiness check: host acknowledgment must
precede its actual first DRIVE message; client state must precede READY_DRIVER;
all three distinct genuine key challenges must follow it. All original packet,
ownership, timestamp, brake, lifecycle and watchdog checks remain intact. The
donor input checker is unchanged, and a source guard verifies the old native
validator body unchanged except for the added readiness-validation call.

Peer90s, runner105s, outer120s plus5s cleanup grace,60Hz physics,1.10s authored
boarding,15s client entry,20s host entry,45s client completion and the550ms
watchdog are unchanged. No fixed FPS or time-scale change is introduced.

## Source-only validation

All101 focused Python tests passed, including the previous81 checks plus20
sequencing/input-contract cases. The suite ran18:43:03.961216–18:43:09.984753UTC
(5.642s test time,6.023s with receipt wrapper). Source hashes remained identical
and `git diff --check` exited0. The raw log SHA256 is
`170c18628c9de6c6dcc774ebb46aabd606eb317423d90192346c89bccb814ec9`.

Negative cases reject a missing/late READY acknowledgment, still-active boarding,
disabled/passenger/phone-owned input, a key before readiness, zero gas, gas
without a captured key, braking, missing/reused commands and nonfinite values.
These are synthetic receipt and small Python subprocess tests, not native game
success. The updated GDScript has not yet been parsed or executed by Godot.

## Preserved evidence and next replay

The15-member original run02 packet is saved as
`OROM-Host-Focus-Run02-Precondition-Failure.zip`,545740bytes, SHA256
`32913a961b542c19e3d43a572fdcd43347c34363e06116bc7a8985acff3c8dc8`,
Library ID `libfile_7f56bc092b448191b5bbe8f8311fb686`, version0.
Its CRC and every member's bytes were verified; the actual save receipt is
recorded in the adjacent evidence metadata. Raw native evidence is not also
committed to Git.

A new exact launch plan must pin this revised fixture/controller over the same
immutable a49/1344 runtime views and repeat the full fresh preflight. An old
runtime failure must reach the actual background packet/throttle/brake/timestamp
checks before it can establish the proposed defect. Setup, transport or input
precondition failures stop the pair; there is no automatic retry.

The old70d3 plan is unrun/superseded. Plan02 and run02 remain immutable; their
candidate half is unrun. Original source16/a49 courtesy plan311433 remains
unchanged and pending. A separate explicit engine grant is required for the
next pair; the previous allocation ended after actual release.
