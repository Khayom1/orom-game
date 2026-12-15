# Sarband 4x4 · OROM 0.5

## What exists

The shipped car is an original, unbranded, full-size SUV inspired by the proportions
of a Land Cruiser 200-class vehicle. It is **not** an exact Toyota or a Prado model.
`tools/build_vehicle.py` authors the 2.17 MB glTF in metres. The 57,804 source
triangles include an arched roof, creased bonnet, open wheel wells, exterior and
interior door surfaces, four independent side doors, bonnet, luggage hatch, engine
bay, two rows of bolstered seats, centre console, instrument dials, steering wheel,
mirrors, wipers, treaded tyres and split alloy spokes. No downloaded model or logo
is used. Godot imports mesh LOD. Cabin details cull at 34 m; whole assemblies at
105 m. Decorative interior/lamps/wipers do not cast additional shadow passes.

`game/vehicle.gd` uses a 2,600 kg RigidBody3D and four ray-contact spring/damper
suspensions. Tire patches apply longitudinal and lateral forces at their world
contact points. Forward/reverse engagement, brakes, rolling resistance, aerodynamic
drag, wet/sand/gravel grip, a low centre of mass and axle anti-roll use forces;
the moving car is not translated or assigned a driving velocity each frame.
Speed is limited by tapering torque, not an instantaneous velocity clamp.

Five original offline Vorbis sounds are produced by `tools/vehicle_audio.py`:
engine, rolling tyres, latch, opening mechanism and horn. They are deterministic
synthesis, **not field recordings from a Toyota engine**. Engine pitch follows
RPM/load, road noise follows speed/wetness, and sources are spatial. The source
files and hashes are retained. Sound decoding and playback state are testable;
subjective realism and loudspeaker quality require listening on the phone.
`qa/vehicle_audio_test.gd` additionally captures actual Godot mixer PCM. Five
checks passed: non-silent engine, driving RPM/pitch and rolling output, horn,
out-of-range attenuation, and mute. Near-engine RMS was ~0.168, versus 0.0 out
of range and muted; no clipping was observed (peak below 0.45). The 5 generated
WAV excerpts and JSON are under build/vehicle-audio*. Dummy is the audio device,
but these are real engine-mixed samples, not manually spliced source OGGs.

## Integration contract

The vehicle joins `orom_vehicle` for phone Maps. Add it after configuring a
terrain-height Callable; the body origin is about 0.65 m above a level road.
`configure(height_function, climate_model=null)` stores dependencies;
`set_weather(wetness, rain)` updates tyre wetness and automatic wipers.

Four `orom_mechanism` side-door nodes return `vehicle_enter`. `use(actor, action)`
opens the chosen door and emits `board_requested(actor, seat_index)`; it does not
secretly seat the actor. `hold_use(actor)` only toggles the door, and never emits a
seat request. The HUD owns press duration and consumes a long-press release.
`board(actor, seat)` validates distance, speed and occupancy. Root integration
animates the actor into `seat_transform(seat)` and disables its standing collision.
The player model uses its feet origin; driver feet are local (-0.49,-0.31,-0.03).
`get_seat_position()` returns the cushion/contact position for reach checks.

Indices: 0 driver/front-left, 1 front-right, 2 rear-left, 3 rear-right. A driver
starts the engine; a passenger does not acquire driving controls. `set_drive_input`
(and alias `set_controls`) accepts signed throttle, signed steering and brake.
`reset_controls()` applies the brake and clears throttle/steering on focus loss.
`camera_transform(interior,seat)` provides an interior eye position or an exterior
collision-aware follow view. `steering_hand_targets()` returns right then left
world targets following the actual steering-wheel angle.

The integrated interior view is attached directly to the current cabin eye.
Only the external chase view uses world-space position smoothing. An actual
moving capture exposed an earlier 0.525 m rearward camera lag: the eye passed
behind the headrest and the seat filled the screen. A mesh-ray diagnosis found
opaque upholstery 0.110 m ahead of that wrong eye. The corrected integrated
check measured 0.0 m eye error at 4.78 m/s; `qa/product_test.gd` now covers this
moving case, in addition to the static cabin render.

`safe_exit_position(actor,seat)` returns a ground-supported, non-overlapping feet
position, or a non-finite Vector3 if none exists or the car is moving. Root must
validate this result, animate egress, call `leave()` and restore the actor body.
`request_exit` emits `exit_requested` after that check. Leaving the driver seat
switches the engine off and applies the parking brake. Light, horn and wiper
switches have explicit methods. `radio_requested` allows the phone Music player
to remain the single audio source.

Hinges have actual AnimatableBody3D colliders. A swept incremental overlap query
stops the next opening/closing step at an actor, wall or obstacle; it resumes when
clear. The bonnet and hatch have their own context actions. Held-door action and
seat entry are intentionally different intents.

## Network ownership

`get_network_state()` contains transform, velocities, steering, compression, panel
fractions/targets, engine and lamps. It never carries a client-authoritative seat
map. LAN owns seat assignment and driver permission. Root publishes host state
and forwards controls only from the accepted driver. A replica calls
`set_network_authority(false)` and `apply_network_state()`; it freezes local force
integration and interpolates received state, with at most 100 ms extrapolation.
Non-finite or malformed transforms are rejected. `assign_network_occupant(actor,index)` reconciles an already authorized host seat
map for late join/disconnect without replaying user-action speed/reach checks.
Calling it with a null actor clears a seat; it does not teleport the actor.
`occupants` is local actor coordination, not a substitute for LAN authorization.
`movement_speed()` uses the host velocity on frozen replicas, so a moving replica
rejects entry/exit before a network request. Unchanged authority does not reset
controls. Interpolated remote actors carry `network_proxy` metadata and retain
chassis/panel collision exclusions through seat release; otherwise interpolation
from an occupied seat could inject a false physics impulse. Suspension support
rays exclude the human collision layer, independently of those body exclusions.

## Actual checks

`qa/vehicle_test.gd` ran in Godot 4.5.1 using real physics. It checks four loaded
spring contacts, rest height, tap/hold separation, independently colliding panels,
real hinge obstruction/recovery, occupancy rejection, passenger independence,
steering hand contacts, acceleration, wheel rotation, coasting, braking, reverse,
steering, attitude, moving-exit rejection, focus-loss braking, clear exit placement,
dry/wet and sand/track grip, lamps, bonnet/hatch, five decoded sounds, independent
replica World3D restoration, invalid transforms and a solid wall stopping the car.
The test writes `build/vehicle.json`. The most recent full run passed all checks.
Measured examples in that fixture: approximately 17.9 m forward in 4 s with 0.85
throttle, 7.89 m/s at the end, 9.44 m reverse displacement, and braking to less than
0.002 m/s. Those are simulation behaviour measurements, not a device FPS claim.

`qa/vehicle_capture.gd` renders the actual shipped asset from front, rear, driver
seat, open panels and luggage viewpoints. Local captures are Godot 4.5.1
Compatibility/OpenGL with Mesa llvmpipe. A requested Vulkan renderer fell back to
OpenGL because this local image has no Vulkan ICD. This is visual evidence, not
Galaxy A35 or ARM64 runtime evidence.

## Honest limits

The car is an original authored alternative with visible simplification, not a
photogrammetric Toyota. Mirrors are reflective materials, not live rear-camera
viewports. Interior seats use the game's existing seated human clip and procedural
hand targeting; final ergonomic judgement requires integrated gameplay capture.
The powertrain is a physically driven approximation, not an engineering replica
of a Toyota transmission. The brake/differential/suspension model has no wear or
damage subsystem. Tyre contact uses rays; collisions against tall obstacles use
chassis geometry. Long high-speed handling, full A35 thermals/FPS and two physical
Android devices have not been certified by the standalone test.

### Cabin framing review

Four full-world rendered views compared the old 69° level-eye framing with modest
downward pitch and wider lenses. The selected interior default uses 78° and a
0.18 rad downward pitch; it shows both analog dials and more of the console while
keeping the road clear. The eye remains fixed in the cabin and exterior cameras
retain 69°. The initial view also exposed an unreachable seated rig: the imported
sit clip placed shoulders about 0.50 m too far behind the cushion, so both wrists
missed the wheel by about 0.41 m despite an active solver.

`SEAT_ANIMATION_OFFSET` now compensates only the occupied-vehicle visual. Actor,
collision, seat, eye and exit anchors remain unchanged. ProductWorld applies the
same offset and driver pose to occupied remote witnesses, follows the cabin with
their visual, and resets it for all nonvehicle poses and exits. The integrated
actual moving-player check places the pelvis within 1 cm of the cushion centre
and both wrists within 0.1 mm of their targets; a different remote model also
reaches its wheel targets within 0.3 mm. Full and first-person poses agree. The
native cabin image now shows both hands, the wheel, dials and road. Finger curl is
procedural and does not constitute professional captured driving/entry animation.
