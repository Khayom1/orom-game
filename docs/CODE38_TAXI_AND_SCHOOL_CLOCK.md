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

The only validated village stop remains the shared lay-by. Actual source
walking paths to homes #123/#132/#133/#134/#135 are approximately
228/119/520/442/76 metres respectively. Direct home-near bus stops require
additional curb pull-outs and full chassis/ground/collision sweep
validation; they are not represented as implemented. This van serves the
morning shift only. The afternoon shift is not assigned to it because the
timetable and capacity overlap.

Native intertown taxi regression (Yozgand spawn): 11/11; 56 dispatches and
arrivals in 1,250 game minutes, 41 actual boardings, 26 homecomings, ten
unique drivers, no duplicate passenger seat IDs. Actual moving collision
bodies at both ranks and the separate local taxi services were exercised.
Isolated reservation policy 51/51; new demand/clock policy 19/19. These
are native simulation and policy tests, not visual handset acceptance.
