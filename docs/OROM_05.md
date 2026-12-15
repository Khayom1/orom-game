# OROM 0.5 — engineering record

The current workflow pins Godot **4.6.3 stable**, with GodotPhysics3D explicitly
retained. Earlier 4.5.1 observations below are historical checkpoints; they are
not relabelled as results from the upgraded engine. The exact current Actions
run, source identity and platform reports determine the delivery outcome.

## Recovery and provenance

The real remote baseline was `200f89d7a3a46e84c674d93ce3d2e8aedd45a401` on `feature/orom-sarband`, Draft PR2. Its `docs/OROM_04.md`, source, notices and workflow were read before implementation. An available older checkout supplied cached tooling only; the fetched 0.4 source and pinned asset pipeline remained authoritative. No inaccessible unsaved Codex work is claimed to have been recovered.

The first checkpoint `9422efc9c50b941eb7e9aedecfc2406431750038` restored feature-branch Android push builds, preserved all existing gates and introduced a cached development signing identity. Run `49456145605` actually executed assets/import/tests. It failed at the resident gate with timeout124: the test itself requires89.6 simulated seconds plus startup, exceeding its generic90-second runner budget. The resident allowance was raised to150seconds with every assertion intact. A local rerun passed all16 resident gates. This failure is not represented as a successful 0.4 APK build.

## Implemented 0.5 product changes

- Original detailed but stylized full-size SUV, physical raycast suspension, four seat/door interactions, hold-vs-tap ownership, hinged collision, hood/cargo, driver/passenger HUD, cabin/external cameras, headlights, wipers, engine/rolling/horn audio. It is an unbranded approximation, not an exact licensed Toyota Land Cruiser model.
- Physical blue handset with real texture-backed screen and input projection, phone camera mode, original multipage UI, real JPEG world camera and bounded silent AVI video, persistent gallery, live world map/weather, opt-in original music, contacts/chat/calls and local utility apps.
- ENet LAN session for up to4 peers: authoritative seats and driver commands, synchronized car/NPC/time/weather/doors, shared finite stones and birds, bounded state updates, local reconnect, direct messages and opt-in location sharing, call signaling and actual PCM relay/capture/playback implementation.
- Strict lower-left quarter dynamic joystick, multitouch ownership, deferred contextual press/release, cancellation handling and mode-aware controls. No HUD map, store or run button.
- Close-range foot IK, two-hand steering reach, phone wrist/arm alignment, simple procedural swimming and jump poses, audio-energy jaw motion, music opt-in and background speech pause.
- Original layered ridge atlas shared by sky and distant water reflection. It replaces photographic tree ghosts, without adding distant mesh draw calls. Day/weather integration remains shared.

## Local evidence at integration checkpoint

These are historical Godot4.5.1 results from the initial 0.5 integration checkpoints, not acceptance of a later APK or engine version:

| Test | Result / actual scope |
| --- | --- |
| Existing Python suite plus new asset/permission/provenance cases |65 pass locally at the Android phone-harness checkpoint; final CI is authoritative |
| Imported human runtime |112 checks; skin, rig, animation and real Godot APIs |
| Movement |23 checks from real viewport input through CharacterBody physics |
| Context controls |20 checks, including hold/release, cancellation, concurrent pedals/steering, phone focus and passenger restrictions |
| Integrated main scene |36 checks; phone/camera/menu transitions, physical driving/braking, safe exit, host seat ACK, pause/resume; clean engine log after wrist-basis normalization fix |
| Phone module |49 checks, including projected touchscreen app activation, actual file encode/reload/delete and native playback retirement |
| Phone rendered scene |Actual JPEG world capture, multi-frame AVI and gallery playback; screenshots visually reviewed and hand occlusion corrected in progress |
| Vehicle |41 real rigid physics/suspension/collision checks, plus5 native mixer capture checks |
| LAN service |49 unit checks and73 assertions across3 real ENet processes on protocol7; actual held driver input uses its own channel and the host records rejection of a forged passenger command. |
| Complete-world LAN |51 assertions across2 real main-scene processes, including physical driving, passenger exit, phone contacts, clock/weather and NPC state |
| Shared stones/birds |86 assertions across2 real main scenes; exclusive claims, actual animation contact, host gravity/water, replicated splash, bird flight, line-of-sight denial, invalid tokens and disconnect recovery |
| Resident props |18 assertions for actual held props, hand targeting, fishing-space retraction and culling |
| Actual handset grip |16 assertions using full player/resident skeletons at two headings; companion render inspected for the observed thumb-through-glass defect |
| Full scene smoke |Real input displacement, authored character, finite stone, ripple, NPC and birds pass |
| Sky/weather |8 actual rendered conditions inspected; new ridge artifacts corrected |
| Native gameplay movie |14 actual input/camera/media/vehicle/exit transitions;25.35seconds,507frames at20FPS encoding cadence, original engine mix retained |

Files in `build/` are transient local evidence until packed by CI. Tests do not infer hardware performance from headless physics. The successful complete-world and shared-object ENet results are local Linux evidence. Final ARM64 archive checks and final emulator execution must be attached to the exact shipped source commit. [Validation scope and reproduction](VALIDATION_05.md) explain each boundary.

## Deliberate limitations and follow-up

- Physical Galaxy A35 installation, sustained30FPS, thermals, battery and two-device Wi-Fi/microphone acoustic quality remain unverified.
- Voice capture/transport is implemented but lacks professional acoustic echo cancellation and compressed Opus. Headless PCM-byte tests do not prove a real conversation sounds good.
- Vehicle art is visibly simplified; mirrors are reflective materials rather than live rear views. Entry/exit and hand poses need further close-up polish.
- Phone Portrait changes camera optics, not semantic portrait blur. Current video is bounded, silent MJPEG inside private app storage, not a hardware Android video recorder.
- Existing speech remains121 clips from one synthetic MMS voice under CC BY-NC4.0; it must be replaced before commercial distribution. No six natural human voices are claimed.
- A full explorable mountainous world, professionally authored swimming/boarding/sleep animation, NPC driving, rich natural voice diversity and host migration are not claimed complete. Shared finite stones now have tested host ownership/physics; loose-object prediction, persistent world saves and photo/video transfer are not implemented.
- No main merge or production signing key was performed. Draft PR remains the review surface.

## Reproduction and handoff

Use pinned Godot 4.6.3 and the checked-in workflow. Keep exact source/asset hashes. Do not weaken gate assertions to pass CI. The only old gate budget change is resident150seconds. Export ARM64 before the isolated x86_64 validation adjustment; keep its original frame-pacing settings. Validate `assets/build_info.json`, external `SOURCE_COMMIT`, APK SHA256, ELF ABI, apksigner and permission allowlist together. Revisit current PR/head before continuing, because later checkpoints supersede this file's initial local counts.

## Subsequent integration correction

Checkpoint ab4b889's Android run49457953753 failed at a real Vorbis shutdown resource error after49 phone assertions, before APK export. Three clean repetitions verified the subsequent playback-retirement fix. This failure is preserved, not relabeled successful.

The next checkpoint adds51 production-world LAN integration assertions and fixes remote-avatar collision impulses, grows vehicle checks to41, LAN unit49/three-process72, and adds18 resident prop checks. Full Android phone interaction/persistence is now a required platform step. A shared-objects module is being developed separately; only a later explicitly tested checkpoint may claim replicated stones/birds.


## Shared-object and visual refinement checkpoint

The two-scene shared-object gate now passes86 assertions (48host/38client) with
clean native exits. The same finite16stones exist on each peer; reservations are
exclusive and expire if the real animation contact never occurs. Only the host
integrates free-stone physics. Client throws are validated and capped; water
crossings, splashes, wet state and seven birds' decisions are replicated. A real
obstacle denies line-of-sight pickup, invalid tokens/IDs cannot steal or release
objects, and disconnect restores finite offline physics. See
[shared-object details](SHARED_OBJECTS_05.md).

The complete world now compresses from10,760bytes to2,409bytes in the observed
fixture, including the stones/birds. It correctly uses bounded reliable
fragmentation rather than claiming to fit a1,100-byte datagram. World dictionary
construction itself is limited to10Hz; it no longer builds all entity rows for
every physics tick. Protocol7 rejects older clients without object ownership.

Actual full-player rendering exposed a thumb crossing the handset glass that
wrist-only rig tests missed. The final grip faces inward, rests beside the case
and applies bounded thumb opposition behind the glass. A rendered image confirms
unobstructed UI; sixteen full-skeleton checks cover both headings and resident
use. This is still procedural animation and is not represented as professional
motion capture.

The staged gameplay capture script exercises real touch input, camera shutter,
gallery, map, door hold/tap, car driving/braking and exit. It records Godot's own
mixed audio. Its20FPS recording cadence is an output setting, never a phone FPS
claim. The encoded clip and actual platform results are delivered only after the
corresponding workflow succeeds; the current source document does not invent a
future run result or artifact hash.


## First complete Android 0.5 checkpoint

Commit `f47931fdfd0d3d0985610c389152b54395a0aa08` completed
[Actions49459030686](https://github.com/Khayom1/orom-game/actions/runs/49459030686)
with every required step successful. It produced a signed native ARM64 APK,
164655898bytes, SHA256
`418e28ff27e825f9df148d85b05015222ed0836f83464b1ac7d5f7eed6eca6bb`.
The APK has only INTERNET and RECORD_AUDIO permissions. Its development signing
certificate SHA256 is
`f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162`.
A downloaded copy independently passed the local ABI/source/license inspector.

The separately exported Androidx86_64 APK passed actual offline startup,
three-pointer movement/look/jump, lifecycle recovery, projected physical-phone
input, Maps/Camera/Gallery, capture of a new nonuniform JPEG, and retention of the
identical JPEG bytes after native app restart. These are real Android platform
results, not ARM64-device installation claims. This checkpoint predates the
subsequent shared-object/phone-grip/cabin refinements and must not be relabelled
as their final APK. The final delivery is regenerated from the next tested head.


## Final cabin contact correction

The actual moving view also exposed the authored chair animation's root offset:
its pelvis sat about0.50m behind the car cushion, leaving wrists about0.41m short
of the wheel. A vehicle-only visual transform now aligns the pelvis with the
actual seat; physical actor origins, collision, entry/exit and cabin-eye anchors
stay unchanged. The same visual correction and steering pose apply to remote
occupants. On-foot and ordinary lodging/rock sitting clear the visual offset.
The integrated scene passes36 checks, including actual full/first-person wrist
contacts, remote occupant contacts, pelvis/cushion alignment and exit reset.
The cabin's78-degree lens and slight downward neutral view expose the real
instruments while retaining the road. These are bounded procedural corrections,
not a professional authored boarding animation claim.

## Android voice-harness checkpoint on 595b5bd

[Run 49462373786](https://github.com/Khayom1/orom-game/actions/runs/49462373786)
on `595b5bd1b4a47b041f97834a509f7911b7174673` passed all native gameplay,
shared-object, import and Vulkan scene/weather gates. It exported a signed
ARM64 APK of 164676535 bytes, SHA256
`498504f2fb38315a6b64d29200082e89e337ffe934ce65144b3beb5ddbdd6973`, with the same
development certificate as f47931f. Independent archive inspection verified
the exact source identity, ARM64 ELF libraries and nine packaged license notices.

The separate Android x86_64 input/lifecycle test passed with three simultaneous
touch owners, physical movement and zero resumed-position drift. Its phone
test passed 19 checks, including a newly captured 360x640 JPEG and identical
saved bytes after native restart. The added voice helper then failed after
1.618 seconds on the assertion that the legacy global `mobile_data` setting
must equal `0`. The raw value was not saved, so it is not known whether that
setting was absent, stale or otherwise different. This happened before Join,
Call, microphone permission or native capture; none of those is a PASS for
this run. The subsequent movie/profile step was skipped. The whole run is
therefore failed despite its usable intermediate ARM64 artifact.

The follow-up must record actual Android network/radio evidence before asserting
cellular isolation, preserve the airplane/offline gates, then rerun the full
workflow. Do not relabel this checkpoint or its APK as the final successful run.

The follow-up harness now preserves the raw TelephonyRegistry and Connectivity
dumps, verifies positive radio power-off/inactive data and no current cellular
network agent, and treats legacy settings as diagnostics. Thirteen parser tests
reject active, missing and stale evidence. No Android setting is rewritten just
to satisfy a comparison. Actual platform execution of this correction remains
the responsibility of the subsequent run.

Inspection also caught a capture-order issue: the first Android Camera screenshot
showed a black preview even though the later saved photograph was real. A local
renderer probe reproduced the one-draw propagation delay through the world/UI
viewports. The Android harness now observes three actual rendered frames after
app opening and validates pixels inside the physical screen's preview before
pressing the shutter. The new validator rejects that observed black screenshot;
it does not infer preview success from the saved JPEG or assume a device FPS.

The native Home capture additionally exposed premature Phone Focus: the camera
could switch while the draw/hand blend was only 0.30–0.93, leaving the wrist
3–10 cm off the case and fingers crossing its glass. The gameplay controller
now waits for the actual evaluated grip and completed draw before changing to
the close camera. Pending requests cancel on pocketing, pause or context changes;
driver steering IK releases while the phone is in hand. An actual first-focus
render is clear, and 45 integrated checks now cover on-foot, driver, passenger,
cancellation and restored controls; the 16 existing hand checks still pass.
The rear lens can still include part of the physical holding forearm at its
lower edge. It is the full body, not an erroneous duplicate first-person skin.

## Slow-render Android Focus correction

Commit `6bfa0d3a07d6cd86536f30ea21c3994f6b5fb987`,
[Actions 49465445235](https://github.com/Khayom1/orom-game/actions/runs/49465445235),
passed 80 Python tests, all strict native gameplay/LAN/shared-object gates,
the Vulkan scene/weather renders and both signed exports. Its ARM64 archive
is 164680631 bytes, SHA256
`dbc5e7442e4b0e2065b78cd982db9b7f0b7156b42b6a13c10af1375bc2159f7f`.
Source/ABI/notices and the unchanged development certificate were independently
checked. The entire workflow nevertheless failed in the Android phone stage;
the call, final movie and final profiling steps were not reached.

The actual Android input/lifecycle checks passed, including three simultaneous
touch owners and zero resumed-position drift. The phone helper then injected
three camera taps with only one rendered-frame advance after each tap
(22, 23, 24, 25). At the observed roughly 1 FPS software-emulator rate, the
second tap requested Focus before the hand finished its draw, and the third
tap deliberately cancelled that pending request. New physics diagnostics alone
were insufficient evidence that the visible transition had settled.

A real native replay at 1 FPS reproduced the same sequence: phone hold weights
0.278, 0.595, 0.913, then 1.0. Waiting for the evaluated contact entered Focus
with a clear screen; immediately tapping again cancelled it. The follow-up
therefore adds read-only pending/contact/hold/pose diagnostics and makes the
native input helper wait for the requested state transition. It keeps the
gameplay contact gate and the player's ability to cancel a pending request.
Only a new complete Actions run may establish the corrected Android result.

Six asynchronous helper regression cases now cover pending transitions,
completed contact, missing diagnostics, incomplete grip and bounded failure.
The full Python suite passes 86 cases. The helper uses observed camera state
and actual rendered-frame progress; it never invokes gameplay methods or sends
another tap while Focus is pending.

The same follow-up fixes a separately reproduced call lifecycle defect:
permission-dialog pause previously erased the explicit call's microphone intent.
Native capture now requires prior consent, the same accepted call, a real grant,
and both resumed and focused application state. Backgrounding closes capture
immediately; mute, denial, hangup and disconnect revoke intent. Twenty-four
service-notification/callback checks pass with an explicitly declared input spy,
not a physical microphone. Five real AudioEffectCapture tests with a declared
synthetic oscillator also reproduce and fix whole-buffer starvation after a slow
frame: the service retains at most four queued packets instead of clearing every
sample. These two required CI gates do not substitute for native Android input
or two-device acoustic testing. See [LAN evidence](LAN_05.md) for their bounds.

## Raw Android log found a false unavailable classification

`ce1cf9a0026a5ab47f463db17927b1db1454659c` completed
[Actions 49467907708](https://github.com/Khayom1/orom-game/actions/runs/49467907708)
with a successful workflow conclusion. Native Android input/lifecycle and all
20 phone checks passed, including settled Focus, visible preview, a new
360x640 JPEG (30441 bytes), and byte-identical persistence after restart.
The actual system microphone permission was tapped and granted; a real LAN
callee accepted the outgoing call. The helper reported 16 checks passed but
classified native capture as unavailable, with zero transmitted PCM packets.

Independent inspection of the raw Android log rejected that classification.
Three `E godot` errors show that the resume/focus notification synchronously
called `add_child()` while the tree was traversing children, followed by
playback outside the tree and inactive playback access. The generic localized
"microphone did not start" text hid an application defect. This is not evidence
that the virtual driver lacks input, and the green workflow does not make this
checkpoint acceptable as the final product.

The follow-up defers the complete microphone create/play operation until a safe
frame and rechecks consent, foreground, call, permission and node lifetime there.
Actual propagated notifications reproduce the original failure; the expanded
lifecycle gate additionally checks intervening mute, denial, hangup, disconnect,
backgrounding and peer changes. The Android voice helper and final log gate now
reject runtime errors instead of reclassifying them as hardware unavailability.
The next complete workflow must establish the corrected native result.

## Android microphone restart and pinned engine upgrade

Tracing the native driver exposed a second, independent defect beneath the
notification issue. In Godot 4.5.1, the Android permission callback directly
starts OpenSL input, and stopping a microphone leaves recorder handles in place.
A subsequent stream start can return `ERR_ALREADY_IN_USE`. The maintained
4.6 branch destroys those handles on stop and exposes explicit input-device
ownership through AudioServer. The official Android microphone issue records
the same restart problem as fixed in 4.6:
[Godot issue 110337](https://github.com/godotengine/godot/issues/110337).

The workflow, templates and local evidence launcher therefore pin official
**4.6.3 stable**, with archive SHA-512 verification, Java 17 and Android
Build-Tools 35.0.1. GodotPhysics3D remains explicit instead of adopting a new
physics backend during an audio correction. A clean import of all source
assets succeeds; the old imported-resource cache is not reused as migration
proof. Current reproduction commands use 4.6.3; previous evidence keeps its
actual engine version.

Godot's JNI permission callback can still open input before the game receives
the grant signal, while AudioServer's ownership flag remains false. The game
immediately retires any old stream, adopts and closes that native input, then
defers its own guarded create/play operation. Only the same accepted call with
explicit consent, a real permission grant and resumed/focused state may reopen
capture. A late grant after hangup or disconnect is closed without forwarding
PCM. Failed starts also clear AudioServer ownership. This does not claim that
the upstream permission callback never briefly opens the native recorder.

The upgraded engine passes 39 lifecycle checks using real propagated tree
notifications and AudioStreamPlayer attachment, with a declared external-driver
spy for the JNI ownership edge cases. This is not a physical microphone test.
Android acceptance now records the complete raw runtime log, rejects every
Godot runtime error, requires actual captured frames plus new PCM received by
the real ENet callee, and repeats the call after hangup with permission retained.
Only an explicitly observed Dummy audio driver can be classified unavailable;
a real driver's failed start or empty capture is a failure. The final Android
outcome must come from the new exact-source workflow.

The clean-import native migration run completed all 23 required gate groups
with successful exits and clean logs. It preserved the existing movement,
climate, cabin, resident and voice gates, and passed Product45, Phone49, Hand16,
Vehicle41, lifecycle39, capture5, LAN unit49, three-process LAN73, complete-world
LAN51 and SharedObjects86. The Python suite passes102 cases. The observed Linux
executable is `4.6.3.stable.official.7d41c59c4`, SHA256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`,
unchanged before and after the complete native batch. These are migration gates,
not a claim that the next Android export or physical microphone has passed.

## Continuous selfie grip correction

Inspection of the upgraded engine's actual phone render found an older visible
defect after changing to the front lens. The handset itself moved 12 cm forward,
requesting 0.563 m of reach from a roughly 0.557 m arm. The entry-only Focus gate
had already passed, so the palm could cross the glass later. This conditional
also exists in ce1cf9a; it is not attributed to the engine upgrade.

The physical handset now stays in the same reachable pose for both lenses.
Only the front camera's aim and field of view change for a real selfie. No body
is hidden and no prepared portrait substitutes for capture. The actual wrist
error falls from 16 mm to about 0.12 mm, with all evaluated fingers behind the
glass. A new full-scene render gate checks continuous contact through camera
aiming, video capture and rear-to-front switching; the observed handset drift
is 0.985 mm of normal bob, not the old 12 cm jump. Ten rendered phone checks,
Phone49, Hand16 and Product45 pass with clean native logs. The workflow now runs
this actual phone/skin capture in its Vulkan stage and preserves the real JPEGs
and short in-phone AVI separately from the later mixed-audio gameplay MP4.
