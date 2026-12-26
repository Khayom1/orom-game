# Regional taxis and school minibus

The taxi controller uses ten persistent driver IDs, two existing intertown
rank paths, actual boarding and named passenger/seat ledgers. The current
change attaches each taxi's canonical household resident rig to the driver
seat, prevents another controller's lease from being adopted/released, and
retries a daily manifest passenger only when a distinct queue berth and
resident lease become available. Late school bookings expire rather than
materializing a child at noon. Additional errands still use bounded daily
selection, and warm-start passengers are not seeded outside service hours.
The service's empty repositioning at night and a fully staffed overnight
depot are not solved by this patch. The game has no fare economy or
door-to-door player destination request.

The existing real six-seat Sprinter transports its six named morning
pupils, not randomly generated passengers. The return eligibility uses an
absolute shared game-clock timestamp: at least 300 in-game minutes after
school-side arrival, never before the existing dismissal, and with a
bounded real boarding interval. A session opened during class uses the
scheduled school-bell reference, not a fictitious morning trip. The same
pupils retain their individually mapped home walking endpoints.

Native world roundtrip on Godot 4.6.3: 12/12 checks, six real morning
deliveries before bell, six return trips (and six recovery returns),
zero late riders, actual seated occupants on collision-aware moving
chassis in both directions. The observed day-one outbound left 06:50,
school-side arrival 07:12, pickup became eligible 12:26, return departure
12:42, shared village rank arrival 13:04, home walking complete 13:11.
That is a five-hour minimum school-side waiting period, not a promise of
exactly five hours door-to-door regardless of route or class duration.

At the initial clock-policy revision, the only validated village stop was the shared lay-by. Actual source
walking paths to homes #123/#132/#133/#134/#135 are approximately
228/119/520/442/76 metres respectively. Direct home-near bus stops require
additional curb pull-outs and full chassis/ground/collision sweep
validation. See the independently tested southern stop follow-up below. This van serves the
morning shift only. The afternoon shift is not assigned to it because the
timetable and capacity overlap.

Native intertown taxi regression (Yozgand spawn): 11/11; 56 dispatches and
arrivals in 1,250 game minutes, 41 actual boardings, 26 homecomings, ten
unique drivers, no duplicate passenger seat IDs. Actual moving collision
bodies at both ranks and the separate local taxi services were exercised.
Isolated reservation policy 51/51; new demand/clock policy 19/19. These
are native simulation and policy tests, not visual handset acceptance.

## Calendar-led demand follow-up

Optional shopping demand now derives from the actual household calendar's
outbound Panj bazaar journeys, ordered by arrival time and stable resident
identity rather than a rotating list of arbitrary shoppers. Warm start
reconstructs only matching active regional journeys and no fictional early
market visitors. This intentionally reduces traffic passengers where the
household timetable does not have a legitimate trip.

A seven-day policy sample produced nine real scheduled shoppers and 39
matching time samples; 59/59 policy checks passed. Re-run of the native
Yozgand intertown regression: 11/11, 51 dispatches, 50 arrivals, 11 actual
boardings, seven returns, stable identities and collision-body movement.
This is a stricter demand policy rather than a count increase.


## Near-home southern stop follow-up

An additional **inbound-only** minibus lay-by now serves the three actual
pupils from homes #133 and #134. The audited pull-out is on the right of
the existing return lane near base station 13,602m, displaced 3.4m with
a 28m smooth entry/exit taper. The ordinary sedan routes are unchanged.
Map changes outside the measured anchor fail closed. Pupils leave the
same vehicle ledger one at a time and follow measured gate paths while
the van continues with the other three.

The actual native child capsule paths are 121.12m for both #133 siblings
(previously about 520m) and 42.65m for #134 (previously about 442m).
The new route passed 281 full-hull positions, swept collision checks and
four-wheel support tests, with zero failures; 2,397 sampled pedestrian
positions across the three actual children were clear. Native separate
stop/path QA 11/11; native school roundtrip 13/13, six early drop-offs
across two tested returns, all twelve homecomings and zero late riders.
At the southern-stop revision, the inspected near-gate pull-out for
#123 did not meet hull clearance; #123, #132 and #135 still used the
northern shared lay-by, pending broader shoulder screening. These are valid measured
game-space positions, not an assertion of surveyed roadside infrastructure.

## Final verified near-home stop expansion

Broader native clearance screening and child-sized pedestrian path
correction enabled two more intermediate return stops: #135 and #123.
The ordinary shared northern rank remains the safe stop for #132.
All six assigned pupils now reach their actual home gate with at most
approximately 121.2 game-space metres of walking from their assigned
return stop:

| House | Pupils | Walking distance from return stop |
| --- | ---: | ---: |
| 123 | 1 | 57.7 m |
| 132 | 1 | approximately 119 m (shared rank, unchanged) |
| 133 | 2 | 121.1 m each |
| 134 | 1 | 42.6 m |
| 135 | 1 | 43.2 m |

The exact new route checks cover three intermediate shoulders, 843 actual
hull positions and swept collision checks, with zero contacts, sweep
failures or wheel-support failures. 3,254 child-capsule path samples
for the five earlier drop-offs are clear. Candidate #132 shoulder
positions that failed native hull/support checks were deliberately
rejected rather than placed on the road. The minibus visits the
intermediate stops in route order, releases pupils individually, and
reaches the shared rank with the final pupil. No sedan route, application
identity, save path or Android package changes.

Final native Godot 4.6.3 world tests: 18/18 shoulder/path checks and
13/13 full school roundtrip checks. The two tested returns account for
10 intermediate drop-offs and 12 actual homecomings, no late riders,
and clean final claims/seats. The additional stops bring the normal
observed game-clock homecoming completion to 13:24 (departure from Panj
12:42), without shortening classes or speeding a visible physical bus.
