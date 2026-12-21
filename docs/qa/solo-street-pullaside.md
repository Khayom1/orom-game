# Opposing drivers: give way where there is physical room

Solo existing-screen gameplay only. A sedan and an oncoming traffic car can
both stop on the same motor road. The civilian looks for an actual bay behind
its current position, backs slowly into it, waits until the other car has
passed, and smoothly returns to the same route station. Existing taxi and
service driver braking remains authoritative. A West taxi keeps priority and
stops with additional headway on a conflicting approach. A civilian pair has
a deterministic initial priority; a single manoeuvre may be active at once.

This does not add traffic, spawn a replacement car, alter the player, turn
off collision, or let a car squeeze through if there is no room. A bay path
must remain on mapped motor carriageway (or the bounded native unpaved
western verges beside it), clear the other car's actual projected route,
support all four tire positions, and sweep a collidable vehicle body.
Wheels and transforms continue while backing and rejoining. Only the
measured accepted path is traced, at no more than 1.65 m/s. Collision and
wheel support are checked again during the manoeuvre. If blocked, stop;
do not clip through, guess a new route or disappear to resolve the queue.
The named verge sites are limited to one side and at most 0.50 m beyond the
authored dirt strip, not pedestrian paths or a general terrain allowance.
No change to network/multiplayer traffic ownership.

## Native replays (Godot 4.6.3; desktop/headless)

- `qa/world_traffic/west_native_encounter.gd`: fresh title to Solo, only the
  observer and clock staged. At 07:53, existing West taxi and actual local
  trip 1000010 stop. In the old density build both stayed stationary for
  over 22 seconds. With recovery, the same sedan reverses 8.03 m, waits for
  the actual taxi to pass, then returns and resumes. In 2,000 physics
  samples, the measured route progress was 51.57 m and 71.71 m respectively,
  with no body identity replacements, overlap or unsupported recovery step.
  In a separate 19:22 replay (trip 1010013), the sedan reverses 12.02 m
  and then resumes with the original taxi (35.42/123.90 m measured trip
  progress). Zero overlap, unsupported recovery frame or body replacement.
  Before the actual hull clearance check, this pair remained stuck because
  the conservative look-ahead envelope, but not the physical shell, touched
  its opponent. Only the original oncoming car can qualify for this
  separation, and it remains in both the exact hull and swept queries.
  The naturally spawned fork-approach pair at 16:10 and 16:11 also pass
  in both replays after reversing 8.03 m (36.85/101.73 m and 38.56/111.06 m
  resumed progression over 2,380 samples, respectively). Neither overlap
  nor unsupported movement occurred.
- `qa/world_traffic/west_exact_fork.gd --parked`: the observed fork location
  was localized by the minimap. The staged 21:45 fixture starts both drivers
  on their original paths near the same corner and stages one stationary
  existing gray Opel on the other verge, then does not move any car manually.
  Stock yields for 2,464 frames (41.1 s); corrected run clears after yielding
  for 334 frames (5.6 s), reversing 8.03 m and waiting in its verified bay
  until the same taxi passes. Both continue +90.73 m/+209.19 m. All 786
  manoeuvre frames supported; no overlap, relocation, actor loss/body
  replacement or private Opel movement. This exact-area replay is 6/6.
  The full network is not certified.
- `qa/world_traffic/pullaside.gd`: 8/8 in the controlled staged native-road
  replay using the actual West taxi and civilian sedan; `--closed-bay`: 8/8.
  The closed shoulder produces zero reverse/overlap across 2,520 native
  physics frames, not a forced pass.
- These are not handset FPS, GPS survey, actual driver's manual encounter or
  multiplayer results.

Example:
```sh
godot --headless --single-threaded-scene --fixed-fps 60 \
 --script res://qa/world_traffic/west_native_encounter.gd -- \
 --android-safe-profile --minute=473 --side=34 --rotate=.42 --id=1000010 --frames=2000
```
