# LR-123 C5 · Ground, Air, Rest

An original, metric low-poly human motion study built and run in native Godot 4.6.3. It includes breathing/stand, blended walk/run, takeoff/air/landing, sit/rise, a small-prop shelf reach/lift/hold, and a right-hand phone-to-ear/return. The 19-bone rig has 32 rigid mesh parts and six sockets. It is standalone and ready for adapter review, not ready-made character gameplay.

![Seven sampled human poses projected from the actual native skeleton](poses.svg)

The seven panels are CPU projections of triangles read from the posed Godot fixture, with simple orthographic lighting and centroid sorting. The chair diagram is illustrative. This is not a GPU screenshot, visibility benchmark, or playtest.

## Run

Use Python 3.10+ and the official [Godot 4.6.3 Linux x86-64 executable](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable). From this branch's root:

```sh
P=prototypes/jarvis3/j3-123-human-motion
T=tests/jarvis3/j3-123-human-motion
python3 -B "$T/replay.py" --godot "$GODOT"
python3 -B -m unittest discover -s "$T" -p 'test_*.py' -v
python3 -B -O -m unittest discover -s "$T" -p 'test_*.py' -v
# Optional, on a graphical desktop:
"$GODOT" --path "$P"
```

The studio runs an authored demonstration automatically (Space pauses; R restarts). Its floor and chair are fixed, its jump trajectory is illustrative and externally applied, and the phone is a local stand-in. The studio is not the integration entry. Replay uses disposable project copies and isolated user/cache folders, pinning the binary hash and engine version. It imports, exercises the actual configured main scene headless for 900 frames and matches two stage probes around eight intentional faults. A second minimal Godot host proves namespaced module loading and typed seat contacts even with conflicting generic script names at its root. `--capture NEW_DIRECTORY` writes evidence separately; normal runs compare the [receipt](receipt.json) and diagram byte for byte.

## J2/J4 adapter review

Use [interface.json](../../../../prototypes/jarvis3/j3-123-human-motion/interface.json) and instance `human_rig.tscn`. Copy just the scene and its five GDScript dependencies into one namespaced directory. Resources resolve relative to each other; leave the demo project and studio files out of the host. The subtree `Rig/Skeleton3D` is generated on entry. Add the instance to the tree before calling `advance(frame)` once per visual tick in its owner. `frame` is the `motion_input.gd` type; the return is a new `motion_readback.gd` value. Use the six `Rig/Skeleton3D/<socket>/Anchor` markers for presentation. They match the current pose without waiting for the next engine frame. Coordinates are metres, +Y up, -Z forward, +X actor-right. The local ground plane is y=0. The host can place or yaw the rig. No global pose, camera, body velocity or world state is owned by this adapter.

- **Frame contract.** `delta_us` is 1–50,000, and speed is a finite 0–6 m/s. `grounded` is supplied by the host. Use an increasing positive integer token for each non-`NONE` command, zero otherwise. A valid new token is consumed even if the command is denied; send a fresh token for a deliberate retry. Do not echo the last accepted command each frame. Invalid frames are rejected atomically with no clock, token or pose change. Readback separates rejected frames, consumed tokens, accepted visual commands, mode/stage, and contacts.
- **J2 owns physics, behavior and objects.** Component blends in place, without ground raycasts, floor adaptation, foot lock in world space, an impulse, lift movement, terrain IK, seat reservation, navigation, or object inventory/ownership. `JUMP` starts only an anticipatory pose; `grounded=false` drives airtime, and returning to ground triggers landing. A takeoff that never leaves the ground times out. Use an externally checked seat surface at local height 0.41–0.52 m, within 0.12 m of the reference X/Z origin; `SIT` requires grounded, not busy and both raw/smoothed speed ≤0.15 m/s. The seat stays latched through the ease, with speed >0.42 m/s or loss of ground cancelling the seated state. Host-supplied anchors outside that narrow static envelope are not snapping targets.
- **J4 owns input/camera.** Map approved player commands or interaction intents into typed command edges, not keyboard bindings from the studio. No J4 camera contract, mapping, or possession state is modified. A host must clip input into bounds before calling and independently gate gameplay actions.
- **Hand channel.** `PICKUP` only starts grounded and near rest, with a finite permitted right-side palm target in a narrow shelf-height reach window (X 0.115–0.35 m, Y 0.83–1.19 m, Z −0.41 to −0.13 m, with an additional reach-margin test). The cue binds only after the native hand reaches the authored target; airborne interruption of the reach cancels it. `PHONE` toggles hand-to-ear/hand-to-hold only after a hold is available and while near rest. `RELEASE` eases the visual hand back. `held_preview` and `grip_target_contact` describe presentation, not safe collision, an object transfer, permissions, ownership, phone operation, or completion receipt. The prop-bearing hip/body is never moved by this channel. No floor pickup or two-hand interaction is claimed.
- **Contacts.** Native two-link chains preserve authored thigh/shin and arm/forearm lengths. Support cues use the current sole points (within 1 mm of local y=0); a sitting cue uses the pelvis-to-seat and palm-to-thigh proxies. At rest, sole points remain in local ground contact; gait soles sweep fore/aft relative to this in-place root. No externally moving support or collision solver is present.

## Evidence at the public entry

The 10 ms fixture steps test 1,310 accepted frame packets through `advance()`, plus six malformed packets and guarded command edges. It uses a translated/yawed actor and compares 6,550 returned points against same-frame visible socket nodes; it checks actual translated sole/seat vertices, lap-triangle heights, native bone chains, the known pickup point and right-ear point.

| Measurement | Result in this fixture |
| --- | --- |
| Breathing movement at head marker | 24.364 mm |
| Walk/run peak local sole lift | 78.000 / 174.443 mm |
| Walk double support / run both feet lifted | 75 / 8 sampled poses in their steady windows |
| Jump tuck peak local sole lift | 230 mm, with no air support cues |
| Lowest measured ground offset | 0 μm rounded, within 20 μm tolerance |
| Maximum chain and same-frame marker errors | 0 / 1 μm rounded |
| Largest tracked socket step | 53.022 mm per 10 ms step, including guarded action changes |
| Palm proximity to modeled top of thighs when seated | ≤2.604 mm |
| Pickup and phone cue global-to-local endpoint error | 0 μm rounded |

The hostile copies reject detached bone sockets, an airborne action guard bypass, a seated command accepted while moving, missing hand IK, a penetrating sole, frozen breathing, an unbounded gait phase and wrong phone-state selection. No stock, J2, J4 or game files are loaded or changed. No cost, build pipeline, cloud workflow, Android/Galaxy A35, or GPU verification was performed.

## Deferred before integration

1. **Swimming** remains fail-closed as `UNSUPPORTED`. J2 needs to supply validated water/support, velocity and phase-transition semantics before adding a buoyancy-compatible visual mode; J4 owns the resulting input/camera state.
2. **Vehicle entry/exit** remains fail-closed as `UNSUPPORTED`. Require J2/J4 agreed door, sill and seat anchors, movement/collision and possession handoff. This generic chair is not a vehicle seat state.
3. Where the host requests them, add world-relative foot lock, terrain and moving supports, body/floor-aware lifting, grip typing for non-phone props, voxel/mesh collision checks, and a skinned rig if selected. Verify rendered framing, motion quality and target performance on the authorized build and device before product acceptance.
