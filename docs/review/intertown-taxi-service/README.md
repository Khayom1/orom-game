# Real intertown taxi progress

Original stock Solo native reproduction: the old paired dispatch required
two loaded outgoing taxis at different terminals and two arrivals near their
ranks at the same instant. A missed passenger, an empty cab or late arrival
could freeze both terminals. All six nominal transit vehicles stopped
advancing through 375.5 game minutes of the tested day, even though ten taxi
identities and phase counts still existed.

The fix:
* At each of the two physically mapped bays per terminal, reserve one real
  approaching taxi. Dispatch independently when that bay needs turnover;
  bounded loading and empty reposition prevent starvation of the other trip.
* A reserved arrival waits for the preceding real taxi to clear 8.5 metres;
  actual road clear/swept collision checks stay intact. Loaded taxis can
  leave on a finite ordinary headway if the incoming trip is delayed.
* One stable four-passenger slot policy; count the actual local player claim
  and existing rider slot IDs, never assign the same place, never seat
  under-18 or school-category riders in front. Preserve a locally occupied
  chassis and hold destination departure until the arriving rider has
  safely exited. Bounded curb wait does not leave every cab stuck.
* Preserve original surveys, two bay positions, car art, collision bodies
  and engine/road speed controls. Offscreen taxis on the same physical trunk
  account for cross-bay lane headway before virtual movement.
* Startup waits for logical rank initialization only, bounded to 30 otherwise
  ready checks. It does not require a particular blocked car to appear.
  Existing opaque title loading can pre-admit nearby real parked art.
* Panj waiting riders walk west of the two physical bays and use the mapped
  civic crosswalk. The old diagonal let two real shoppers freeze a taxi,
  even while a player was aboard, and an expired door approach did not
  send the pedestrian back. The new paths use capsule-tested western
  waypoints around actual furniture, unique queue places and explicit
  physical retreat to the queue. No collision layer, road shape or actor
  was removed, teleported or hidden to make a departure succeed.

Native stock Panj final scheduler 12/12 checks. Over 1250 normal game-minute schedule
progression using existing offscreen travel:
* 24 to 56 dispatches and arrivals each.
* 36 to 45 actual passenger boardings; 18 to 28 homecomings.
* All-idle interval 375.5 to 0 minutes; 313/313 four-or-more rolling checks.
* Two bays maximum at either rank, ten unique named drivers, stable identities,
  four passengers maximum and final 2+2 ranks / 3+3 directional transit.
* Actual native 60 Hz body departure: Yozgand 12.0111 m, Panj 12.0215 m,
  same taxi body and wheel travel, maximum step 0.0563 m.
* The separate existing local Panj and western services were also observed
  moving +4.0375 m and +4.0443 m respectively; local rank distance from the
  nearest intertown bay 2.775 m in Panj (lateral separation) and 233.43 m
  in Yozgand. These are separate routes, not additional intertown bays.

Actual final player integration at stock Panj: 20/20, taxi identity 2
moved 12.0094 metres in ordinary inbound dispatch, same passenger attachment
with zero drift; both formerly blocked pedestrians still have collision
layer 4 and left the actual swept departure path on foot. The initial
failure stood 129.93s at zero speed despite valid ground. Native capsule
survey: 4458/4458 support, 0 static intersections across 24 rank/slot/purpose
walks (two ranks x four waiting places x three destinations). Rejected
intermediate route candidates registered 70 and 36 real furniture contacts;
the final exact sparse detours eliminate them. Stock Yozgand startup-only
3/3: all ten logical taxis were ready at initial reveal, all fence queues
zero, 6.534s native headless preparation (not Android launch timing).

The separate school Sprinter keeps six actual rear-seat pupils and one adult
driver in its own verified ledger. General cabs consult its real ready-route
reservation rather than permanently excluding children; see SCHOOL_MINIBUS_ROUTING.md
and the combined native intertown school-claims QA. The first actual
combined overnight test exposed an independent role conflict: the dedicated
school driver could be booked as an ordinary shopper on a long prior-day
taxi trip, so the bus could not reserve its pupils at dawn. A real ready
school bus now keeps its own working driver out of ordinary passenger
bookings (like the ten named taxi drivers). If the school controller is
absent/unready, that resident remains eligible for civilian journeys. No
pupil is permanently excluded, and no active trip is erased.

Final exact combined two-day stock Yozgand regression: **7/7**; actual
native 1998 joint state samples, zero duplicate claims, 210 morning pupil
reservation samples, 6/6 school deliveries before lessons, 6/6 home returns,
12 actual morning/return boardings, zero late riders and 47 independent
general taxi departures during the school day. The shift releases all
leases and rear seats. The earlier combined 5/7 (only three pupils on day
two, no dawn reservation) was rejected rather than published. Combined stock
Panj player test with both dispatchers mounted passed 21/21 before this
narrow driver-only eligibility correction; its physical path/HUD/seat code
is unchanged. Combined school seat policy 1938/1938 and reservation 51/51.
Verified export membership appends only four required scripts (781→785),
no asset, setting, package or signing change.

This scope is Solo. The existing Friends room does not mount this intertown
controller; its compact service wire replicates only three municipal roles.
Real Friends support needs a bounded capability-compatible authoritative
host taxi/rider state stream and authenticated passenger lease/curb exit
handling, not an independent local guest taxi. No claim of Friends or
physical Android FPS is made in this source-only change.

Reproduce with original imported project and Godot 4.6.3 native:
```sh
env TAXI_SPAWN=panj TAXI_RESULT=/tmp/taxi.json godot --headless --path . --script res://qa/world_traffic/intertown_taxi_service_regression.gd
```
TAXI_BASELINE=1 records the old scheduler without asserting the fixed metrics;
TAXI_SPAWN=yozgand selects the other stock spawn; TAXI_STARTUP_ONLY=1
checks the bounded initial rank readiness. In the integrated source, run
both services on their actual clock/roster:
```sh
env TAXI_SPAWN=yozgand TAXI_RESULT=/tmp/transit.json godot --headless --path . --script res://qa/world_traffic/intertown_school_claims.gd
```
These native headless time/trajectory checks are not physical Galaxy A35
measurements.
