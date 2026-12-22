# Panj outpatient entrance: gray Opel / rail pinch

The user's screenshot matches the *hospital*: the white ҚАБУЛГОҲ sign has a heartbeat on both sides and the open glass door has repeating heartbeat stripes (hospital exterior art source). The police building uses the same word but its unrelated dark sign lacks this pattern. No picture supplies an exact distance; use the measured in-game collider positions and test a range.

Godot 4.6.3 Linux headless. Real normal title → Solo, primary gray parked Opel, instanced hospital mesh/collision RailR. Only the initial condition is staged. The Opel faces across the ramp with its driver's side facing the end of the rail. The player starts on open ground; after that, uses ordinary movement controls. No body reposition, missing rail, ghost collision, jump or special UI. Checks: the visual roster’s car does not change, the real collision remains enabled, body steps stay continuous, and a 25mm-inset core of the physical capsule never interpenetrates the two blockers in any tested frame (the inset excludes the solver's numerical contact tolerance).

* 46 cm nominal end gap: the native right rail and Opel lower collision both contact the player. Old build: while pushing, 141 consecutive stationary ticks until the input changes. Reversing was **already effective**; this is not a claim of an irreversible trap. New: 16 consecutive stationary ticks, then a collision-tested side/back step with the stick still held. It moves 28.9cm by tick 89 (21 ticks after observing the stationary position at 68). After release and normal steering the walker gets clear. Peak step 4.81cm in both builds. This measures playable input, not injected script velocity or a collision-layer change.
* 35 cm control: contacts the solid Opel alone. No injected lateral step; reversing along the free side works, as before.
* 60 cm control: the walker passes the rail tip and can turn up the open hospital ramp without assistance, as before. Holding a different direction into a solid rail can and should still stop progress: this assist is for actual multi-obstacle pinches, not universal navigation or ghost mode.
* Three separate near-rail parking poses with real seat/context/exit controls showed the existing driver door is usable and the occupant can walk 1.22–1.27m into open space. No reason was found to change door selection.

Compare the candidate JSON with the old run. All three stock/candidate walk conditions pass their defined before/after expectations (25 checks per build). Local desktop solo evidence, not an A35 or multiplayer claim. QA scripts belong in the repo only, not the APK.

```sh
godot --headless --single-threaded-scene --fixed-fps 60 --script res://qa/clinic_side_clearance.gd -- --android-safe-profile --kind=hospital --gap=.46 --dx=.21 --dz=.15
# For the pre-fix build add --expect-stock. Repeat with --gap=.35 and .60.
godot --headless --single-threaded-scene --fixed-fps 60 --script res://qa/clinic_door_walk.gd -- --android-safe-profile --gap=.46 --dx=.50
# Also cover the original unmodified door at --dx=1.16 and --dx=1.54.
```
