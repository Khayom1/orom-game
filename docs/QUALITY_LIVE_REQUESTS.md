# Live gameplay quality corrections — 2026-12-15

Official owner inbox: [live-requests/LIVE_REQUESTS.md](https://github.com/Khayom1/orom-game/blob/live-requests/LIVE_REQUESTS.md).
Read the current branch again after significant engineering stages and before
finishing. Never merge or edit the owner's inbox branch. The main chat has
independently acknowledged LR-001 through LR-006. This document is an
engineering evidence ledger, not a replacement for the owner's request text.

## Source and platform boundary

The immediate parent is `bdcf3bfa4d929734fb8f9b6c13fb22777e8bbfcc`.
This checkpoint uses APK version code14. The latest fully accepted Android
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
verified before and after rendering. Both earlier OpenGL and newer
Mobile/Vulkan llvmpipe evidence record their actual backend separately. Neither
establishes device FPS, battery, temperature or acoustic quality.

The original0.2 run49384814653 APK was separately downloaded only to verify
upgrade compatibility. Its valid v2/v3 signer is different from the accepted
0.5 signer. The new workflow pins the existing public development fingerprint
before export and after apksigner verification, refusing a missing/replaced key.
No production key was created. See ANDROID_UPGRADE_05.md; no physical backup,
restore or in-place update is claimed from certificate inspection.

## LR-002: implemented corrections and retained verification

| Reproduced defect | Durable change | Actual evidence |
| --- | --- | --- |
| A phone that was correct while idle left the hand during movement and pocketing. | Evaluate the handset and hand targets after the actual body heading, in the same physics pose; reach the accessible pocket before showing the phone; retain contact while lowering it. | Final moving maximum wrist error0.340mm; native held-pose21, Product45 and Hand24. The final actual skin proves five digit contacts0.3–2.9mm from the case with zero glass/case intrusions. Phone50 was retained before the final calibration; exact-source CI reruns it. |
| A stone sat on the back of an open hand. | A palm-up cupped grip uses the actual weighted-skin palm normal (+HandY), follows the evaluated hand, revalidates contact before attaching the same finite stone, and raycasts a real supporting surface on placement. | Actual skin palm dot world-up0.9978, physical throw12.17m/s and finite stone ownership. Retained Interaction25 precedes the final palm calibration and remains required in CI. |
| Stationary SUV and pickup slid down a modest cross-slope. | Tyres counter bounded contact forces at low speed, with contact-point velocity relative to the centre of mass and surface-dependent grip. No body freeze or velocity reset. | Dynamics36 covers18 parked variants and18 dynamics cases; actual-main parking9. Default parked drift fell from0.30257m to0.000089m over10 simulated seconds; real35-degree wet sliding and airborne gravity remain. |
| Jump had straight legs and an abrupt wing-like arm pose. | Physics-timed anticipation, takeoff, ascent, descent, impact and recovery; two-bone leg solve uses real joint lengths and a forward knee pole. | Native jump15, retained Movement23 and imported-character112; actual input/render5 with inspected standing and running sequences. Rise0.95076m and run travel4.6667m; landing emits one bounded event. |

Details: [phone and stones](HELD_POSES_LR002.md),
[vehicle parking](VEHICLE_PARKING_LR002.md).

The broader real-movie audit also reproduced a first-frame camera race that
exposed detached FP arms from a third-person camera. Initializing the camera's
actual SpringArm offset fixes that startup state. Native8 and actual Mobile9
passed; root inspected the first BEFORE/AFTER frames and ordinary FP view.
See [the cold-start correction](PLAYER_STARTUP_05.md). This is a concrete
product correction discovered by viewing the movie rather than a test-only fix.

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
The final held-object AFTER capture passes8 action/visibility checks across12
views; close inspection confirms palm support, contact around the phone case,
clear First Person/Phone Focus glass and synchronized pocketing. An early
inspection-camera timing artifact was preserved and corrected with the actual
C camera action. The final source receipt identifies the later ProductWorld
input-ownership fix, so the images establish the frozen hand implementation,
not an exact-final whole-source render. The new CI must render the combined
source. Skin lighting remains harsh in local OpenGL views.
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

## LR-004: implemented and locally played/rendered

A preserved actual Mobile movie exposed the unusable jump icon in deep water.
The controls now omit both jump and phone in the actual swimming state, reject
their keyboard shortcuts, and retire only their action owners. Movement/look
ownership survives water entry. Native controls26 and full-main swim/objects18
passed, including continuous physical return and a new touch launching exactly
one shore jump. The full movie now retains its previous24 checks and adds14
motion/HUD checks; the unchanged earlier focused12-check capture remains
explicitly pre-correction evidence. Final-source CI/render/Android acceptance
is still required. See GAMEPLAY_CAPTURE_05.md.

The original full-scene shore→wade→swim→turn→idle→shore sequence reproduced
upright deep-water motion with the head0.867m above the lake. The corrected
shared local-depth model uses a buoyancy spring, coherent inclined capsule and
skin, coordinated strokes, idle treading and an evaluated-head camera. It
retains genuine shallow wading and dry bridge support. The actual AFTER route
passes11 rendered checks/24 frames: moving head0.0945m above water, idle0.1861m,
continuous input-driven turn and return, and one entry/exit without flicker.

Fresh native35 covers physically collidable water at0m and80m; retained rural
water28 covers elevated creeks and dry/underwater bridges. NPC27 and actual
whole-main two-process ProductLAN61 verify the shared water pose and unchanged
snapshot authority. All original51 ProductLAN assertions remain. A separate
main-scene phone/stone gate verifies automatic pocketing, owned-object contact
and input-driven release. The gate also reproduced a genuine older input bug:
non-focus pocketing cleared every input owner and stopped a held walking input
at the water boundary. Only an actual focus-ownership change now clears owners;
ordinary draw/pocket preserves the joystick/keyboard direction. Focus entry and
exit still cancel stale input.

See [SWIMMING_LR004.md](SWIMMING_LR004.md) and
[NPC_SWIMMING_LR004.md](NPC_SWIMMING_LR004.md) for measurements and initial
failures. Local implementation and inspected swimming motion are accepted;
exact-source Android, final audiovisual evidence and physical-device behavior
are separate gates. No silent image sequence establishes sound quality.

## LR-005: broader perceptual quality audit remains active

The live inbox was freshly read and LR-005 separately acknowledged. The actual
native gameplay movie from accepted15aa5d2 was opened with the video review
tool; it reports a real41.2s audio track, but explicitly returned
"audio content omitted because you do not support audio input". Consequently
subjective listening and auditory acceptance remain pending in this environment.
Actual mixed audio, event/material/spatial checks, clip/mix analysis and precise
asset provenance remain useful technical checks but cannot establish pleasant
sound. No paid audio service is used.

A bounded coast material comparison passes18 actual Mobile checks with unchanged
geometry/draw/texture budgets. Actual mixer repairs pass9context and14phone
checks, retaining Phone50 and the6conversation checks/121clip decodes. They
fix Music bypass, shared-call lip energy, premature voice stealing and physical
wall attenuation. See [the complete audio boundary](AUDIO_QUALITY_LR005.md) and
[matched coast comparison](COAST_SURFACES_LR005.md). Mobile/Vulkan versus localGL skin exposure was inspected; a blind
global lighting darkening was rejected because actual Mobile skin exposure is
substantially different. Matched final performance still requires frozen source,
identical scene/settings and frame-time distributions, not fixed simulation
speed or a physical A35 claim.

## LR-006: implemented physical detours; final platform acceptance pending

The actual-main reproduction found that a blocked human discarded its route
after1.4s and could select swimming instead of reaching its original destination.
The shared human controller now preserves that goal while bounded local
body-motion queries find supported detours. A fully blocked passage produces
safe waiting and backoff, with renewed progress when it clears. Urgent needs,
weather and explicit conversation can still change the goal. Physical collisions
remain enabled; ordinary doors retain their normal opening behaviour.

The actual31-check gate covers the assembled main SUV, low movable barriers,
moving obstructions, blocked passages/removal, doorway access, several people,
terrain bounds and original-goal arrival. Retained crowd8, NPCswim27, village35,
rural41, beach16 and the unchanged two-cycle delivery14 passed. Local planning
has three active jobs and48 reserved physics queries per tick; the1.8ms time
budget is soft. A34.945ms shared-host outlier remains in the record, not an
Android timing guarantee. The real observer capture and final exact-source CI
are distinct gates; consult NPC_OBSTACLES_LR006.md for their source receipts,
initial rejected QA and remaining limits.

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
2. Run exact-source combined held-object/swimming/native/LAN/Android gates;
   preserve the earlier player/hand/foot/camera/ownership corrections.
3. Address concrete additional visual defects found by matched scene review.
4. Run the full new-source Actions pipeline and independently verify artifacts,
   logs, signatures, source identity, native Android input/media/two calls and
   gameplay audio/video. Publish the final exact commit and SHA256.
5. Compare the final software coast profile with the freshly recovered0.4
   sample under the same renderer/settings; make no A35 performance guarantee.
6. Re-read the live inbox immediately before final delivery. Keep unimplemented
   production art, natural voice, advanced traffic and hardware verification
   gaps explicit in the requirements ledger and final handoff.
