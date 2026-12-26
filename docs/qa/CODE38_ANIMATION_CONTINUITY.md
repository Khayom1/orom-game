# Code38 — stock gameplay motion verification

Isolated base: `a4231a480b2b4cee9fcddf26d591736ebbf98dce` (`jarvis/code37-review`). Native Godot 4.6.3 stable, headless, desktop physics and actual Rocketbox skins. These are **not** phone FPS, an Android APK, a commercial-game rating or proof from the Android renderer.

The player still uses the shipped Microsoft Rocketbox human and its licensed locomotion/seated clips (see assets/characters/README.md and LICENSE-MICROSOFT.md). No proprietary commercial motion was extracted. The scene uses its existing fictional gesture, not a new damage or weapon system.

| Same test input | Base | Patch |
|---|---:|---:|
| Crouched movement, joystick toggling just above/below 0.90 m/s: clip switches in 75 measured frames | 75 | 0 |
| Ordinary walking in the same threshold test | 0 | 0 |
| Landing: time of maximum knee/hip compression in sampled 60 Hz fixture | 150 ms | 100 ms |
| Airborne overlay after immediate vehicle seat selection | 1.0 | 0.0 |
| Old scenery gesture weight after that seat selection | 0.85 | 0.0 |
| Resident walk/idle clip changes on intermittent single blocked frames (each of 6 active residents, both authored LODs) | 28 | 0 |
| Frames to idle after a real sustained obstruction at 60 Hz | 1 | 6; gait clock stops immediately |

Crouch and carried-item walking use the same phase-matched, speed-calibrated streak of authored gaits as unencumbered locomotion; support does not spend intended but blocked travel. The car still attaches immediately, respects original local wheel, roof and foot anchors and does not delay input or create a path through a closed door. A short torso weight transfer is presentation-only; it is not a full mocap door traversal. On entry/exit the previous floor/air/turn/gesture contact caches are cleared. The fictional punch retains the original controller, contact timing and target; its torso and offhand now ease out with the displayed hand instead of retaining full additive strength until cutoff.

## Reproduce

Restore pinned player/arms assets in the normal project (`tools/fetch_character.py`), import the project with Godot 4.6.3, and run:
```sh
godot --headless --path . --script res://qa/code38_animation_continuity.gd
godot --headless --path . --script res://qa/code38_resident_walk_stability.gd
godot --headless --path . --script res://qa/yozgand_authored_gait_test.gd
godot --headless --fixed-fps 60 --path . --script res://qa/jump_motion_test.gd
```
For matched baseline use the same new test scripts against the base and pass `-- --baseline`. The player harness also writes the actual evaluated head, pelvis, hands and feet trajectory in metres to `user://code38-animation-fixed.json`. Native results: player continuity 11/11; stock 6×2 resident cadence 24/24; existing ground gait 32/32 (models 0 and 4); existing real physics/jump motion 15/15. The seated root remained still; the fixture's pelvis drift across its settled final four updates was 0.027 mm. Hands and floor motion were measured, not inferred from clip names alone. Visual review in the full district on a physical Galaxy A35 remains outstanding.
