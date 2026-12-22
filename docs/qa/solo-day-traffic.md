# A busier ordinary Solo drive

The user asked for noticeably more moving cars, not a traffic jam or another
button. This is the Solo update following code 30. The four private cars,
roads, render scale, vehicle models, lighting and sound are unchanged.

| Area | Previous | Updated |
|---|---:|---:|
| Yozgand and western neighborhood: local trips on 13 routes | 13 | 19 |
| Panj: local trips on 13 routes | 13 | 18 |
| Local active-car admission limit by day (village / town) | 1 / 2 | 2 / 3 |
| Local new admissions at night (village / town) | 1 / 1 | 1 / 1 |
| Ordinary Solo village–Panj main-road daily departures, both directions | 31 | 47 |
| Main-road physical traffic cap / close detailed model cap | 2 / 1 | 2 / 1 |

The 11 extra local drivers share the *same geometry* as the primary driver on
longer roads (at least 650 m), starting half a route cycle apart. They are not
new polygonal roads, homes or drivable player assets. Original drivers keep
their IDs and routes. On the main road the extra trips fit halfway into
alternating gaps of the existing timetable, at least 28 game minutes between
consecutive starts in the same direction. Only Solo requests the denser
timetable. Offscreen activation, the 27 m admission exclusion for local and
supplementary trips, the 32 m admission spacing from other traffic and
the existing collision/yield/observer safeguards remain in force. Getting
dark does **not** despawn a visible pair just to meet a lower admission cap.

Paired observations of actual moving bodies in the gameplay scene (not merely
a schedule count): [method, table, and limitations](street-density-paired.md),
[raw readings](street-density-paired.json). These are desktop native Godot
checks, not Android FPS, battery or multiplayer results.

## Replay gates

Run with native 4.6.3, correct shipping game resources, separate fresh user
data, the actual title menu and `-- --android-safe-profile`. Tests stage time
and viewer locations where noted; they never inject an AI car into the map.

- `qa/world_traffic/staggered_timetable.gd`: 4/4. Day-0 and day-1 Solo
  headways/IDs, preservation of all original trips, 26 unique track objects,
  37 local drivers, and half-cycle stagger.
- `qa/world_traffic/player_follow.gd`: 15/15 each in the village, Panj and
  along the connecting road. Owner's car drove 113.4, 112.0 and 96.7 m,
  respectively; all 615 sampled wheel contacts supported and all three
  followed bodies retained across the camera turn. At the short stock
  365 m regional driving diagnostic there was only one direction during
  that interval on both baseline and candidate (7/8, same unmatched check).
- `qa/world_traffic/terminal_hold.gd`: 8/8. Parked body stays until genuinely
  unseen and distant. Separate native pedestrian/vehicle yielding 15/15;
  oncoming passing 8/8; original Panj service routes 19/19.
- `qa/world_traffic/survey_local_lanes.gd`: 4,237 unique sampled hull poses,
  0 sampled static blockers, 8,474 tyre-side support checks.
- `qa/world_traffic/civic_apron_clearance.gd`: tests both hospital and public
  reception pedestrian ramp/landing rectangles in their real building-local
  frames. 45,370 positions sampled at 0.5 m on Panj local streets, the
  main-road rails and taxi/service loop; smallest center distance 7.98 m.
  Allowing 3 m for the car envelope and between-sample motion leaves ≥4.98 m.
  This does not test private driving, manually parked cars, or NPCs on foot.
