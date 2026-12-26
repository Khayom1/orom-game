# Code38 naturalness review

Three independent source reviews identified actual player/camera, NPC calendar
and steering-assembly defects. The fixes below were exercised in native
Godot 4.8 headless with the existing pinned licensed character assets.

## Original moving steering assemblies

The original steering wheel triangles are separated in seven further
orderable near cabins: Corolla (1,291 triangles), Nexia (196), Niva (154),
W202 (300), Sprinter (420), UAZ (89), IZH (383). The original body and all
selected triangles are retained at rest. Each checked source hash and exact
surface/range records the original rim, hub, spokes or controls; static
column stalks and dashboard are not included. The seven wheel pivots use
their measured model-local centre and tilted column axis; only the near tier
holds a pivot. A shared compact mesh cache preserves original indexed vertex
attributes while avoiding duplicated full body buffers per vehicle; each
car owns its own transform. The chassis's actual steering telemetry drives
rotation, with the hand targets following its direction rather than moving
the other way. Opel and Porsche already had their original rotating wheels.
BMW and VAZ are not included in this newly verified split.

## Real behavior regressions

- Solo on-foot camera preserves the current vehicle heading and retained
  pitch immediately when exiting. The exit query uses the player's actual
  1.74 m standing capsule, not a shorter 1.68 m approximation; the 4 cm
  prospective safe-foot offset is included. Crouching mid-reach cancels
  voluntary entry.
- The regional taxi's fixed morning work/pupil manifest no longer adds
  three unrelated shoppers on arbitrary days. Shopping is admitted only
  through the existing actual family calendar; weekday market workers are
  retained. No change to fares or physical local taxi routes.
- Export list: 818 explicit district resources; source steering script
  included. This is a source candidate, not a fresh Android APK.

## Verified test scopes

- Source steering: 126/126 (seven profiles, actual steering in both
  directions, triangle conservation, independent pivots, near/far lifecycle,
  evaluated driver rig and signed hand target).
- Eleven-car instrument and lamp suites: 162/162 and 147/147.
- Actual title → vehicle purchase/entry/drive/exit, crouch and ceiling
  clearance: 30/30.
- Taxi calendar and native route: 80/80 and 13/13. These cover 9 distinct
  shopping residents in the week, never a fabricated fixed dawn group.
- Physical device graphics, all-world visual perfection, multiplayer and
  phone frame-time are not certified. The desktop WebRTC extension is not
  supplied in this checkout; all listed tests are local Solo/fixture tests.
