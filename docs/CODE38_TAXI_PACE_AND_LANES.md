# Code38 — individual taxi pace and two-way rural roads

The ten named regional taxi drivers now have persistent desired highway
cruising profiles from 62 to 90 km/h, with smooth position-dependent
variation rather than per-frame random speed. Faster preferences apply to
the existing open intertown trunk only. Village streets, civic loops, curves,
bus stops and terminal approaches continue to use their lower mapped game
caps. The native controller looks ahead for bends and lower limits, applies
acceleration, braking, collision sweeps and yielding. Far journeys preserve
the compressed game clock and use the same driver preference ordering;
the actual streamed vehicle remains governed by physical clearance.

Local Panj and western taxi caps also vary gently under their original low
speed limits; other civic vehicles are not given highway speed profiles.

## The road envelope

- Existing regional paved trunk: 7.10 m, one lane in each direction.
  Opposing centers are now 3.40 m apart instead of 2.96 m.
- Corridor approaches: 5.70 m, tapered to the trunk.
- Authored game streets `osm:377633438:0` and `osm:377212635:0` are widened
  from 4.60 to 5.40 m and 5.10 to 5.80 m respectively; centerline coordinates
  and destinations are unchanged. These are gameplay dimensions, not a
  claim of surveyed Tajik road widths.
- The west taxi now drives on its own right-hand half instead of an
  artificially center-hugging 0.51 m line. Public lane offsets are 1.25 m
  on its narrower streets and up to 1.70 m on the main road.
- The existing minibus shoulder envelope is preserved. No footpaths,
  narrow private entrances, or one-direction civic loop are indiscriminately
  widened. Drivers must still yield at obstructions and tight turns.

## Verification

After the denser curve/approach braking check, the final exact-route
native replay passed 11/11. Opposing fixtures reached 80.74 and 62.82 km/h,
with 3.41 m center separation, no contact, and the same collision bodies.
The faster same-lane follower slowed to the leader and kept a minimum
53.37 m center separation while continuing 196.08 m. The earlier open
straight replay reached 88.37 and 65.74 km/h. Ten driver profile maxima
range from 65.09 to 90.00 km/h on the mapped route. The western scheduled encounter passed
with two original moving bodies, 2.36 m minimum center separation,
0 interpenetration frames, no reverse manoeuvre and no mutual stop.

The geometry-only regional audit sampled 8,604 wheel supports across both
directions, with zero missing supports or static hull contacts; the old
private pre-spawn roster check was updated separately because Code38 uses
ordered cars in Solo, and the actual live-cap policy is four on the open
trunk. Final audit: 8/8, 0 private cars before and after, peak two regional
bodies within the documented cap, no unexpected private spawn. The school minibus stop audit passed 18/18, including 843 swept hull
positions and actual pupil paths. The western native encounter passed 8/8. The
final continuous taxi-board test passed 13/13 (65.73 m on foot, seated
identity and actual taxi departure at minute 747). The school minibus
roundtrip returned all six pupils with the same service ledger and passed
the native obstruction/resume check. These are native desktop Godot headless
results, not measured Android FPS, battery or road legality. Speed variation
does not promise every vehicle can pass every other vehicle on every bend.

Reproduce with isolated save directories:

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --path . \
  --script qa/world_traffic/taxi_driver_pace.gd
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --path . \
  --script qa/world_traffic/west_native_encounter.gd -- \
  --android-safe-profile --minute=473 --side=34 --rotate=.42 \
  --id=1000010 --frames=2160 --expect-two-lanes
```
