# Solo street traffic: Yozgand, the western neighborhood and Panj

**Code 30 baseline.** The original numbers and replays below describe the first
traffic pass. For the higher-density Solo update, see [street density, before
and after](street-density-paired.md) and [the updated timetable](solo-day-traffic.md).

This added driving trips to existing, mapped streets, not new roads. The original
regional dispatcher still owns the village–Panj through road. Local cars do not
merge onto it. The main road and its junction envelope (15 m from the centerline)
are excluded from the local controller so two independent authorities cannot put
cars into the same lane. The original Panj taxi and service schedules and four
player-owned vehicles are separate. No new cars are written to the player's garage.

| Local network | Routes (includes loops) | Unique covered centerline | Slots near player |
|---|---:|---:|---:|
| Yozgand + west | 13 (2 loops) | 6,787 m / 101 of 102 eligible edges | 1 |
| Panj quarter | 13 (2 loops) | 4,038 m / 104 of 105 eligible edges | 2 in daytime, 1 at night |

The source is the game's existing road data, including mapped geometry by
[OpenStreetMap contributors](https://www.openstreetmap.org/copyright).
The counts exclude footpaths, narrow streets under 4.4 m and the regional
corridor. Lengths count each accepted centerline edge once, not each car that
can pass on it; not all roads receive traffic. Day and night schedules are
designed for gameplay, not a measurement of actual local traffic.

Run `python3 tools/geography/compile_local_traffic.py` to reproduce
`game/yozgand/local_traffic_paths.json` using the standard library. Runtime does
not parse OSM, run a path search or create off-camera cars across the whole world.
Scheduled distant trips are scalar records. Eligible cars are admitted
27–108 m from the player only outside active cameras, with minimum spacing
from other nearby traffic and owned vehicles. An admitted car close to the
player keeps its same native body through a bend or camera turn. A completed
trip can retire after 12 seconds parked when farther than 88 m **and unseen**;
active trips beyond 165 m may retire unseen. All local hulls retire beyond
205 m, outside the visible model range. Circulating routes continue around
their circuit with the same body. There is at most one full-detail local
vehicle and a nearby regional full-detail vehicle takes priority. These are
*local* density limits, not counts of every parked, service or regional car.

## Replayed checks

Headless Linux Godot 4.6.3, using stock code28 Android resources with the traffic
source overlay (not an Android handset run). Tests start at the regular title
screen and enter Solo. Use isolated user data, the project's native resources
and `--fixed-fps 60 -- --android-safe-profile`; fixed simulation time is not
measured FPS.

- `qa/world_traffic/survey_local_lanes.gd`: on all 26 local routes, staged
  world focus, then sampled 4,237 distinct positions/orientations at 4 m intervals,
  with zero static obstacles in the tested chassis volumes and 8,474/8,474
  supported tyre-side probes. This is a sampled geometric audit, not a guarantee
  that a car traversed every road continuously.
- `qa/world_traffic/terminal_hold.gd`: 8/8. A naturally dispatched car reached
  the end of its actual road, stayed parked out of view while nearby, remained
  when watched from 115 m, then released only when the observer looked away.
  Its logical identity remained registered after the physical body cleared.
- Independent player-follow replays in village, Panj and the main corridor
  offered 15/15 passing checks per region. The private Opel drove 113.4 m,
  112.0 m and 96.7 m respectively while following the same native body through
  mapped bends; the body was reacquired after a camera turn and all four private
  vehicles kept their identities.
- Original Solo through-road contact 15/15, oncoming traffic 8/8, Panj service
  19/19, full continuous main-route drive 8/8 on the final reserved-corridor
  build. This initially failed 614 m into the drive when both dispatchers used
  the same strip; the fix is ownership of that road, not a test exception or
  turning traffic off.

New *local-street* traffic is Solo only; this change does not replicate it in
Friends. It preserves the existing regional/Friends components. There is no
measurement of Galaxy A35 FPS, temperature, or equivalence to GTA.
