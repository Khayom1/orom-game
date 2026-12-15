# Live gameplay quality corrections — 2026-12-15

Official owner inbox: [live-requests/LIVE_REQUESTS.md](https://github.com/Khayom1/orom-game/blob/live-requests/LIVE_REQUESTS.md).
Read the current branch again after significant engineering stages and before
finishing. Never merge or edit the owner's inbox branch. The main chat has
independently acknowledged LR-001, LR-002, LR-003 and LR-004. This document is an
engineering evidence ledger, not a replacement for the owner's request text.

## Source and platform boundary

The immediate parent is `2d3a7975eedab6211e6c18e5c08ae5f4d1ce36d2`.
This checkpoint uses APK version code10. The latest fully accepted Android
recovery baseline is `15aa5d200590c773afb73d49235f07c763a1eaeb`, Actions
[49500119146](https://github.com/Khayom1/orom-game/actions/runs/49500119146).
Its native gates, actual Mobile/Vulkan renders, ARM64 export, Android x86_64
input/media/two microphone calls, movie and eight software profile scenarios
passed. Independently downloaded artifacts and the v2/v3 APK signature match
that source. APK SHA256:
`2e778026339b1f5920395a58b9618f2ead1a7a041c32eb0260f8c2ff45bf7092`.
It does not contain the subsequent water, herd or live quality corrections.

The parent2d3a Actions run49504597962 stopped because its runner received a
shutdown signal, before Android/export/render acceptance. Raw logs retain that
infrastructure failure; no new APK is inferred from it. The workflow will build
and validate the new exact source. No physical Galaxy A35 is available.

All local captures below use the official Godot4.6.3 binary SHA256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`,
verified before and after rendering. Local OpenGL/llvmpipe is a visual and
functional check, not device FPS, battery, temperature or acoustic proof.

## LR-002: implemented corrections and retained verification

| Reproduced defect | Durable change | Actual evidence |
| --- | --- | --- |
| A phone that was correct while idle left the hand during movement and pocketing. | Evaluate the handset and hand targets after the actual body heading, in the same physics pose; reach the accessible pocket before showing the phone; retain contact while lowering it. | 300 moving samples, maximum wrist error0.44mm; native held-pose21, retained Product45, Phone50 and Hand16. Rendered AFTER grip review is tracked in the linked hand document. |
| A stone sat on the back of an open hand. | A palm-up cupped grip follows the evaluated hand; pickup revalidates actual contact before attaching the same finite stone; placement raycasts a real supporting surface. | Actual pickup contact12.9mm, supported release85.6mm above the surface, physical throw12.17m/s; retained Interaction25. |
| Stationary SUV and pickup slid down a modest cross-slope. | Tyres counter bounded contact forces at low speed, with contact-point velocity relative to the centre of mass and surface-dependent grip. No body freeze or velocity reset. | Dynamics36 covers18 parked variants and18 dynamics cases; actual-main parking9. Default parked drift fell from0.30257m to0.000089m over10 simulated seconds; real35-degree wet sliding and airborne gravity remain. |
| Jump had straight legs and an abrupt wing-like arm pose. | Physics-timed anticipation, takeoff, ascent, descent, impact and recovery; two-bone leg solve uses real joint lengths and a forward knee pole. | Native jump15, retained Movement23 and imported-character112; actual input/render5 with inspected standing and running sequences. Rise0.95076m and run travel4.6667m; landing emits one bounded event. |

Details: [phone and stones](HELD_POSES_LR002.md),
[vehicle parking](VEHICLE_PARKING_LR002.md).

`game/jump_pose.gd` and `game/limb_ik.gd` are original procedural code, not a
new motion-capture asset. A grounded50ms preload preserves the existing5.7m/s
launch,18m/s² gravity, coyote/buffer behavior and multi-touch control. Ceiling,
air-repeat, landing buffer and cancellation checks remain required. The actual
standing and running camera sequences are in `qa/jump_capture.gd`; they use
normal input and the complete scene. Fixed simulation rate is explicitly not a
measured frame rate. Silent clips made from these frames are not audio proof.

Initial grip/jump inspection cameras collided with a cabin wall. Those captures
were rejected and retained separately. The replacement cameras passed a real
physics visibility check from an open stretch of beach. No bad view is counted
as an accepted before/after comparison.

The broader audit also found and fixed the double advancement of a connected
guest's climate in the parent checkpoint. Current review reproduced upright
deep-water locomotion and excessive exposure of skin in local GL views. Water
is handled under LR-004; lighting needs a matched renderer/camera comparison.
The actual held-object AFTER capture passes6 action/visibility checks; close
inspection confirms the movement/pocket synchronization improvement, but finger
contact around the case and stone centering still need a bounded calibration.
Those images are an intermediate correction, not perfect grip acceptance.
LR-002 remains active until its remaining visual and exact-source platform
checks are accepted. Existing features and regression assertions are retained.

## LR-003: actual foot contact, lighting and decay

The old effect was visible in daylight in the reproduction, so the literal
"daytime absence" is not claimed as reproduced. Its unshaded night edge did
brighten391 of3800 affected pixels and its contact offset could hover13mm.
Distance events could also stamp while both animated soles were above ground.

The new lit surface uses actual evaluated sole contact, terrain conformity,
per-foot spacing and bounded pooling; it has no emission. Sand retains marks;
air, idle, wood, gravel, grass and submerged ground do not. Native20 and
retained Climate15 passed. Actual render14 passed after independent visual
inspection of day, night and expiration. Day:2780 changed pixels/0 brightened.
Night:2641/0. At16s contrast is54.4% of its initial value; at37s the expired mark
and same-time hidden control are pixel-identical. A first fade comparison used
an outdated sky reference; the failed result is preserved and the corrected
fixture compares at the same time without relaxing the assertion.

Actual centre projection error was0.223mm, maximum sole gap1.518mm; terrain
triangle clearance stayed0.854–1.816mm. Sixty slots reuse10.8KB of tread data.
See [the full footprint record](FOOTPRINTS_05.md). Local implementation/render
acceptance is complete; the new commit's Mobile/Vulkan/Android gates are still
required before packaging its final APK.

## LR-004: observed, implementation in progress

A full-scene shore→wade→swim→turn→idle→shore route now captures the actual
old behavior, using ordinary movement/look input after the initial placement.
The deep-water head sits0.867m above the surface with an upright body and
`idle_breathe` animation. The existing mode flag and lateral motion therefore
do not constitute credible swimming. This checkpoint does not claim to fix it.

Next integration uses local bed and water height, threshold hysteresis,
surface-relative buoyancy, a pitched body/collision shape, coordinated strokes,
idle treading and a head-aligned camera. Raised bridge support, water below
bridges, shallow creeks, carried-object ownership, NPC and LAN behavior must
all retain their tests. Actual before/after entry, turning, idle and exit views
are mandatory before accepting LR-004.

## Completed prior stream-bank work

The already-started [bank vegetation](RURAL_BANKS.md) is integrated rather than
abandoned: deterministic sparse rushes and dark irregular pebbles near eight
water reaches,1024 bounded instances, staged creation, no extra physics and
explicit road/bridge/home/drinking-corridor exclusion. Native24 and actual
paired-render8 passed. Its soft work budget is not a hard real-time guarantee;
the documented software-render scheduling spike is retained. New source hashes
are pinned by `tools/rural_assets.py --check`, with the existing CC0 geometry
license and material lineage.

## Continuation and acceptance

1. Preserve this working checkpoint and update Draft PR2; read the live inbox.
2. Complete/inspect held-object AFTER views, then integrate and actually render
   LR-004 without overwriting the preserved player/hand/foot changes.
3. Address concrete additional visual defects found by matched scene review.
4. Run the full new-source Actions pipeline and independently verify artifacts,
   logs, signatures, source identity, native Android input/media/two calls and
   gameplay audio/video. Publish the final exact commit and SHA256.
5. Compare the final software coast profile with the freshly recovered0.4
   sample under the same renderer/settings; make no A35 performance guarantee.
6. Re-read the live inbox immediately before final delivery. Keep unimplemented
   production art, natural voice, advanced traffic and hardware verification
   gaps explicit in the requirements ledger and final handoff.
