# Resident and player animation: observable changes

In build 32 a local resident chose a walk playback rate on the **first** frame of a gait change, usually while still accelerating. They kept that rate for the entire walk. Switching from the street rig to the close rig also restarted idle; turning to a conversation partner could snap the whole character by half a turn in one frame.

The fix keeps the current clip and normalized phase across both mesh tiers. Playback follows **distance actually travelled**, scaled to each skin's measured support stride. A stopped capsule cannot continue marching against a wall. Residents turn toward a conversation partner gradually. The player's articulated spine/head respond briefly to starts, braking and turns; that layer stays out of first-person, seated, swimming, phone, prop and other explicit poses. The Solo unarmed gesture adds an original curved pickup and recovery with motion across the upper torso and free arm. The contact event, duration, reach, gameplay rules, input and collisions are unchanged.

## Native comparison

Tested in headless Godot 4.6.3, using the resources from Android Preview code 32 (donor APK SHA-256 `558f3a9157bbee2a28bd9dd96f3284921884a817cf447e52f8dd4a05e655bbf8`), baseline vs updated scripts. Six authored residents started from rest, followed their normal character-body physics over a flat sidewalk and stopped at their destinations. A low shoe moving backwards relative to the rig is sampled at actual animation updates. Lower median world-space translation while that shoe is planted means less visible sliding.

| Skin | Before (m/s) | After (m/s) |
|---|---:|---:|
| F01M01 | .4540 | .0014 |
| F01M02 | .4058 | .0015 |
| F01M03 | .5860 | .0006 |
| F01M04 | .7015 | .0010 |
| F02M03 | .1617 | .0016 |
| F02M04 | .3551 | .0017 |

- `qa/district_people/sidewalk_stride.gd`: 36/36, including controlled turns of six residents; `--baseline` runs the same travel comparison on build 32.
- `qa/district_people/gait_continuity.gd`: 37/37, gait response, both rig changes and return to idle on six skins.
- Stock Title → Solo, `qa/yozgand_solo_punch_skin_test.gd`: 10/10 across third-person skin and first-person arms. Extended wrists were .026 m/.029 m from the animated target, visible in the appropriate camera and returned to locomotion.
- `qa/yozgand_authored_gait_test.gd`: 32/32; `qa/district_people/shared_resident_view.gd`: 9/9 for the isolated replicated-display module (not a two-device test).

These are controlled measures of motion, not a GTA comparison, an assertion that every animation was replaced, a physical Samsung performance measurement, or a claim that all uneven terrain supports have been fixed. Skin geometry and textures were not changed.
