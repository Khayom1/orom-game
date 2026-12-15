# Rural LAN integration validation

`qa/rural_lan_peer.gd` and `tools/test_rural_lan.py` run two complete production
main scenes connected through real loopback ENet sockets. Each process uses a
separate temporary user-data directory. The host and client initially occupy
Bogiston and Chashmasor, about 1,027 metres apart.

This is a native Linux integration test. It does not establish physical Android
Wi-Fi range, Galaxy A35 frame rate, microphone quality, or two-device behaviour.
The retained Android voice/input and other LAN gates cover their own explicitly
reported environments.

## Reproduction

Prepare and import the project's ordinary assets with the pinned Godot 4.6.3
engine, then run from the repository root:

```sh
python3 tools/test_rural_lan.py --godot godot
```

The peer has a 205-second overall deadline; the runner has a 220-second deadline
and kills unfinished children during cleanup. CI may wrap the runner in a
240-second command timeout. No fixed-FPS clock is used for this integration gate.
Acceptance requires both processes to exit zero, both structured reports to
pass, and no script errors, native engine errors, MTU warnings or ObjectDB leak
warning in their verbose logs. The combined success marker is
`OROM_RURAL_LAN_OK`.

Evidence is written to `build/rural-lan/host.json`, `client.json`, `results.json`,
`host.log` and `client.log`. Staff progress traces include their actual position,
route length, duty goal, hunger, fatigue and arrival state, so a closed service
cannot be mistaken for a transport failure.

## What the gate exercises

- Both distant real settlements and all twelve physical rural residents on the
  host; local-only rural physics on the client; actual ground readiness for both
  host observers and subsequent movement between the two villages.
- Real host time, the phone map's village/home/pickup entries, and bounded full
  world snapshots. Public records exclude private inventories and encounters.
- A remote forged door request that is too far away, followed by a reachable
  bedroom door opened through the ordinary gaze/context action and the host's
  physical door animation.
- Staff walking from their homes to their duty positions before either service
  opens. The test selects an existing dry day in the climate cycle and leaves
  time advancing. It never assigns staff to a counter or forces an arrival flag.
- A rejected distant bread request; an actual tea counter; one finite bakery
  portion; and eating through the host's private service response. The peer's
  food and visits remain separate from the host's inventory and survive public
  world snapshots.
- Actual contextual conversation with Somon. His authored introduction returns
  to the requesting client; a private encounter is recorded for that peer; the
  host's own encounter and relationship remain unchanged; the speaker's gaze
  observer is the actual remote actor.
- The production pickup controller reserving the owner seat, walking and
  boarding, moving the physical vehicle more than three metres, and safely
  braking and exiting. A legitimate nearby client seat request is rejected
  specifically because the NPC owns the reservation. The client's named owner
  occupies the replicated cabin while local vehicle physics remains disabled.
- Disconnect and restoration of the guest's original offline inventory, followed
  by real native audio retirement and complete world teardown.

## Disclosed fixture setup

The player positions are staged rather than driven or walked across a kilometre.
A staged capsule is temporarily suspended until the actual streaming worker has
built and attached its destination collision. Ordinary production traversal has
advance ground readiness checks; a test teleport bypasses that lead time. The
terrain and buildings themselves are never replaced with test planes.

The test closes two bedroom doors before testing door authority. It tries real
collision-clear approach positions and ordinary camera aiming to select the
intended interaction target; it never assigns `Interaction.target` or bypasses
range/visibility checks.

For the reservation phase, the pickup owner is staged beside his real vehicle,
automatic delivery dispatch is disabled, and guest borrowing permission is
explicitly enabled in the fixture. That separates an NPC-reserved-seat rejection
from the unrelated locked-vehicle rejection. Walking, doors, boarding, suspension,
movement, replication, braking and exit all use their production implementations.
This short reservation test does not claim to validate a complete automatic
flour-delivery cycle; dedicated driver/delivery gates exercise those routes.

## Issues exposed during development

The integration gate caught a production type error in the fleet authority table:
`npc_driver_reserved` contains the actor ID string, and constructing `bool` from
that string raised a native GDScript error. The bridge now tests the nonempty ID
explicitly, so seat claims and world synchronization continue while an NPC drives.

Three fixture issues were also kept distinct from runtime defects: initial
teleportation onto unbuilt ground, a 55-second wait shorter than the real staff
commute, and aiming at one worker while a neighbouring worker won the ordinary
context score. Their failed logs were preserved during development; the fixture
now waits for real collision and staff arrival and checks the actual selected
person before invoking the action. Staged moves also wait for a host acknowledgment
that the actual remote capsule reached the published point; panel attempts use
the production wall-clock rate interval rather than counting physics callbacks.
A brief extra fixture assumption that every coworker would finish his commute
within eight more seconds was removed: conversation is allowed while walking,
and the service already requires actual staff arrival. No interaction, service, ownership or physics
acceptance criterion was weakened.

## Pasture authority and offline restoration

The gate now retains its original rural sequence, then visits the pasture after
the NPC driver has completed its supported exit. Only the visiting player's
position is staged. Host animal positions, goals, needs and physical arrival
flags are never assigned by this phase.

The added checks require all four authoritative goat capsules to activate from
the remote human observer while the host's own player remains over 500m away.
The client must receive four validated native records and interpolate four
visible bodies whose collision layers and masks are zero. Several real world
packets must arrive; the complete world keeps the existing 48,000-byte raw
limit. The first observed fauna packet was 1,568 bytes inside a 24,548-byte raw
world compressed to 4,827 bytes, so production uses reliable ENet fragmentation
rather than assuming one UDP datagram.

A malformed animal position must leave the whole live herd unchanged. The
client cannot publish an authoritative world through the public service API,
and receiving animal snapshots cannot overwrite its private food inventory or
enable guest world saves. Departing the pasture must retire both local visual
bodies and host physical bodies, along with their refuge.

Before joining, the client fixture gives its own valid offline herd a distinct
clock and needs marker; no position changes. This disclosed marker distinguishes
restoring the local checkpoint from accidentally keeping the host's animals.
After disconnect, the test waits for the real WorldSave terrain-ready restore,
then verifies the local needs/clock and absence of remote pasture physics at
the restored coast. Standalone cold-save and actual drinking tests remain
separate evidence.

## Guest clock regression exposed by the extended run

The first complete extended run passed every fauna check but failed the retained
client-clock comparison: 101/101 host checks and 126/127 client checks. Both native
processes exited cleanly and the verified executable hash remained unchanged.
That failed run is preserved under `build/rural-lan-before-clock-fix/`.

The main scene advanced the client climate by its local wall interval after the
host snapshot had already installed authoritative elapsed time. A slow client
frame could therefore add the same elapsed period again. The deterministic
`qa/clock_authority_test.gd` reproduced this through the real main climate path
and ProductWorld snapshot callback: a 1.25-second guest frame advanced the
received clock by 1.25 seconds. Four of its ten checks failed before the fix.
This harness explicitly stages the guest role; it is not presented as socket
transport evidence. Its host branch uses a real local ENet listener.

The narrow correction passes zero foreground advancement to the climate while
the local session is a connected guest. Host/offline time still advances at the
original rate, and the next host snapshot updates both guest time and weather.
The deterministic gate passes all ten checks with a clean exit; the original
0.5-second network assertion remains unchanged and now records exact clock
values and the last frame interval on failure.

```sh
timeout 35 godot --headless --path . --script res://qa/clock_authority_test.gd
```

Marker: `OROM_CLOCK_AUTHORITY_OK`. Reports are
`build/clock-authority-before.{json,log}` and `build/clock-authority.{json,log}`.
A complete actual LAN rerun was required after this fix; the failed extended
run alone did not satisfy acceptance.

The subsequent complete rerun passed **228/228** checks: **101 host and 127
client**, both native exit 0, no script/native/MTU/leak errors, in **143.55s**
runner wall time. It preserved the original rural checks and their thresholds.
The unchanged clock comparison measured identical local/snapshot values even
after a 298.886ms frame. All new pasture, guest-save, private-inventory,
interpolation and offline-restoration checks passed. The observed full payload
was 24,536–24,548 raw bytes and 4,814–4,845 compressed bytes; maximum measured
client goat interpolation distance was 0.0340m. These are bounded integration
observations, not worst-case network, hardware FPS or Android guarantees.

The private executable's SHA-256 was unchanged before and after the run:
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
`build/rural-lan-engine-integrity.json` records the source hashes too. Its
`source_stable` is deliberately false because another agent corrected two LAN
transport comment lines during execution. Replacing exactly those comments
reconstructs the recorded starting SHA; code and protocol 10 are identical.
That explicit review is in `build/rural-lan-source-change-review.json`.
The resulting commit still requires its own complete CI run.
