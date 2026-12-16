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
