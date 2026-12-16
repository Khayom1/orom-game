# LR-049 — Dry NPC gait cadence

Scope: animation playback speed only, from baseline
`6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21`. Existing Rocketbox assets
and licensing are unchanged. No user data, Android artifact, workflow or
release configuration is involved.

## What was wrong

The in-place stroll and walk clips did not share the assumed 1.4 m/s
ground speed at normal playback. Slow dry NPCs also had a 0.55× animation
floor even just before coming to a chair. The visible pelvis travels with
the real capsule, so a mismatch lets a foot translate against the ground
during stance. Correcting cadence reduces longitudinal slip without adding
predictive stairs, foot locks, additional collision queries or root motion.

The one-speed source estimates are from walking the authored GLB bone chains
at 240 samples per second. For both toe markers, estimate mean rearward
speed on the near-floor part of the loop (within 23 mm of the minimum
at the clip's proportional rig scale), ignoring forward/swing samples. The
two asset families differ, independent of any persona assigned to a rig.
The calibrated unit-scale rates are:

| Clip | A: companion/manizha/nilufar | B: visitor/kamol/firuz |
|---|---:|---:|
| Stroll | 0.94 m/s | 0.71 m/s |
| Walk | 1.25 m/s | 1.02 m/s |

An authoritative NPC accumulates its actual post-slide horizontal ground
travel, minus platform movement, during its existing animation interval.
It passes that observed speed only to the visual path. Clip playback uses
the observed speed and the current skin scale. The authored poses, existing
crossfades, foot-height IK, LOD timing and footsteps are unchanged. Route
decisions, collision shapes and slopes are not reauthored. Player, LAN
replicas, wading/swimming and chair clips keep previous behavior. Flee
still uses the original run playback rate; its short stance windows
showed no consistent gain from using the toe-only calibration.

## Native witness

Use Godot 4.6.3 on two exact-source checkouts with the same provisioned and
imported character assets. Copy this test only into the baseline tree.
Run each with isolated out-of-tree HOME/XDG directories:

```sh
# On the baseline checkout (QA witness copied read-only from the PR):
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path . --script res://qa/npc_gait_phase_test.gd -- --baseline

# On the candidate checkout:
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path . --script res://qa/npc_gait_phase_test.gd
```

Use the `OROM_NPC_GAIT_RESULT` JSON record in each transcript. The harness
runs the shipped NPC scripts, actual CharacterBody3D movement and real
AnimationPlayer skin evaluation on a disclosed flat floor collider, not a
reconstructed animation in a browser. It records time-normalized absolute
world-forward (Z-axis) speed of toe-joint markers in independently chosen
mid-support windows. This is a **toe-joint drift proxy**, not mesh sole
contact, a rendered screenshot or Android performance measurement; both
skinned shoes and turn/slope contact would need a device visual review.
The physics digest quantizes sampled transforms/velocities to 10 µm / 10
µm/s, and includes capsule centre, floor, masks, route count and seat state.

Official engine API references: [CharacterBody3D travel and velocity](https://docs.godotengine.org/en/4.6/classes/class_characterbody3d.html#class-characterbody3d-method-get-position-delta),
[AnimationPlayer playback](https://docs.godotengine.org/en/4.6/classes/class_animationplayer.html#class-animationplayer-property-speed-scale),
[Skeleton3D relative/global poses](https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html#class-skeleton3d-method-get-bone-global-pose).

## Matched results

Native Godot v4.6.3.stable.official.7d41c59c4 (Linux x86_64,
GodotPhysics3D, 60 physics ticks/s, headless, Dummy audio). Both modes
passed **16/16** and exited 0, with no reported engine or test warnings.
The six avatar models ran each disclosed straight lane. Reported values
are the mean of the six per-model mean absolute toe-marker Z speeds:

| Condition | Exact baseline | Cadence fix | Reduction |
|---|---:|---:|---:|
| Shore stroll, 0.76 m/s | 0.355 m/s | 0.111 m/s | 68.6% |
| Normal walk, 1.17 m/s | 0.262 m/s | 0.068 m/s | 74.1% |
| Shelter walk, 1.63 m/s | 0.367 m/s | 0.104 m/s | 71.6% |
| Walk with 0.74× rig scale | 0.484 m/s | 0.058 m/s | 88.0% |
| Walk at 30 m animation LOD | 0.258 m/s | 0.061 m/s | 76.4% |
| Unmodified flee/run control | 0.245 m/s | 0.245 m/s | 0.0% |

The readback comparator required at least 20% aggregate improvement in
each calibrated row, no per-model regression beyond 0.005 m/s, and
flee parity within 0.005 m/s. The chair target is a disclosed fixture
marker, not a rendered chair or a chair mesh. Both modes became seated on
tick 50 and reached the original `sit_chair_idle`; near the target the
lowest sampled stroll rate changed from 0.550× to 0.137×. The 4.9-second
authored sit-down source clip was given time to finish. Shallow water and
default/replica clip rates were unchanged. No extra physics casts, assets,
or animation updates were introduced; this is not a measured FPS claim.

- Matched sampled physics trace SHA-256: `666049903c75b6385e45b5260ba93d5abe22b71bca7ad8aba3cff80f8de31f15`.
- Exact QA witness SHA-256: `3e6061cf1da10a1ea4b727180968b6f816ab010339173becf2ac13b42ad25bf1`.
- Baseline console SHA-256: `63a0c7f018df94a6b23a95e0c26ef620c291faec9d333920faab487125ce6eec`.
- Candidate console SHA-256: `6559c3dfcd82512f7b50169c4eab15f204fd586f7bfee915deed9e35747ab9f2`.

This is an isolated native result, not integration acceptance, rendered
shoe contact, turn/slope contact, Android FPS/thermal data or a signed APK.
