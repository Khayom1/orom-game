# LR-048 · The ordinary-play parked fleet

Isolated review scope on PR #30 `e9421b6f6cc0d0ed65f31fcba5396abb15728cd9`.
The new vehicles are **offline-first**, not new LAN protocol slots. Existing
beach SUV, Navruz SUV, Bahrom wagon and Aziz pickup keep their IDs,
authorities, ownership flows and four wire slots. Opening LAN from the normal
menu checkpoints and removes the new offline bodies before negotiation.
New service-pool cars do not unlock any legacy owned vehicle.

## Product

Seventeen authored bays in seven neighborhoods offer two additional SUVs,
two pickups, four hatchbacks, four sedans, three minibuses and two light trucks.
With the four original placements that is 21 physical instances across seven
distinct classes. White, silver, gray, black, navy and beige are original
color choices, not extra classes. No car spawns beside a player just to be
counted. The phone map denotes actual saved or authored parking records; a
loaded car replaces its cold marker rather than appearing twice. Types whose
factory is absent never register or appear as phantoms.

A coordinator admits one body at a time at the nearest clear parked location.
It checks native floor and water, actual static/character/vehicle clearance,
and streaming readiness. A car gets native suspension contact before it is
frozen at rest; walking up and briefly pressing the normal door button boards
it, and the normal exit restores the player. The four-body resident limit does
not include the four original slots. Parked vehicles retain static collisions;
moving or occupied ones cannot be retired. Their exact changed pose and doors,
access and cargo persist before safe retirement. No frame uploads, global
position resets, road replanning or hidden UI replacement.

The authored level, road and housing-clearance survey uses the reviewed
district. Bogiston's stations avoid the reserved LR-049 z=792–808 infill.
Changing homes, vehicles or terrain may invalidate a bay; a blocked or wet
bay remains dormant instead of displacing someone. Added parking spots remain
within PR #30's playable world; PR #31's Highland work is independent.

## Dependency ledger

| Scope | Approved immutable head |
|---|---|
| #32 passenger minibus | `0e6b29994b6282f8194fc3f72d4512ea5ca07420` |
| #33 distinct hatchback and sedan | `eafc276291f114621ba5e8ee8b537d994f291b0a` |
| #35 persistence with catalog provider and cargo/access state | `3eb3697fa74cdc956dfe2bc9ccdbc55a7255c26f` |
| #36 genuine light cargo truck | `5ce7694cdb916ccb17ed50106fada118d40abcfe` |

The dependency checkpoint copies only those four PRs' explicitly reviewed
paths. It does not import their ancestor branches wholesale. The placement
checkpoint owns the catalog, coordinator, narrow ProductWorld wiring,
three parked-fleet fixtures and a guard that checks cached bird-sensor
references **before** casting freed car bodies. The bird cap and reactions
are unchanged. Before the guard, native generation really reached the 21
cars but retiring one produced a freed-object engine error; that is not valid
acceptance evidence.

## Reproduce

Use official Godot 4.6.3 with already-authorized sources/imports and a
disposable test profile. The full Main fixture changes only the visitor's
starting location between neighborhood inspections, not the locations of
cars or safeguards. No existing user save is read or overwritten. The
driver fixture uses ordinary movement, context, throttle, brake and exit.

```sh
godot --headless --path . --script res://qa/fleet_parking_catalog_test.gd
godot --headless --fixed-fps 24 --path . --script res://qa/fleet_parking_main_test.gd
godot --headless --fixed-fps 24 --path . --script res://qa/fleet_parking_driver_test.gd
```

Default QA strictly requires 21 and 7. The explicit
`--allow-pending-truck` fixture option is for an intermediate six-type staging
run only and must not count as release evidence. This work does not verify
simultaneous multi-device use of the new offline vehicles; the added roster
is intentionally not active in LAN. Require the LR-047 full combined gate,
old-save and client/host regressions, rendered comparison and physical
Galaxy A35 evidence. A bounded number of bodies does **not** imply acceptable
frame pacing. Native cold construction has already exceeded the 33.3 ms
frame budget; construction pacing remains a concrete pre-release blocker.

## References and assets

- The Tajikistan Agency on Statistics' official
  [2025 road passenger report](https://www.stat.tj/en/passenger-transportation-in-2025-by-all-modes-of-transport-increased-by-10-9-percent/)
  and [freight report](https://www.stat.tj/en/freight-transportation-volume-in-tajikistan-increased-by-15-2-percent/)
  motivate passenger and work transport alongside privately familiar body
  styles. They do not establish the prevalence of any particular rural model
  or color. The roster does not copy a regional market-share claim.
- Godot Engine 4.6 documentation:
  [RigidBody3D](https://docs.godotengine.org/en/4.6/classes/class_rigidbody3d.html)
  for frozen static support and [PhysicsDirectSpaceState3D](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectspacestate3d.html)
  for real, bounded ray/shape checks. Sources checked 2026-12-16 UTC.
- Artwork and model provenance remain with the exact vehicle PRs. No assets,
  names, badges or color samples from a manufacturer were added here.
