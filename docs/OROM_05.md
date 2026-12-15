# OROM 0.5 — engineering record

## Recovery and provenance

The real remote baseline was `200f89d7a3a46e84c674d93ce3d2e8aedd45a401` on `feature/orom-sarband`, Draft PR2. Its `docs/OROM_04.md`, source, notices and workflow were read before implementation. An available older checkout supplied cached tooling only; the fetched 0.4 source and pinned asset pipeline remained authoritative. No inaccessible unsaved Codex work is claimed to have been recovered.

The first checkpoint `9422efc9c50b941eb7e9aedecfc2406431750038` restored feature-branch Android push builds, preserved all existing gates and introduced a cached development signing identity. Run `49456145605` actually executed assets/import/tests. It failed at the resident gate with timeout124: the test itself requires89.6 simulated seconds plus startup, exceeding its generic90-second runner budget. The resident allowance was raised to150seconds with every assertion intact. A local rerun passed all16 resident gates. This failure is not represented as a successful 0.4 APK build.

## Implemented 0.5 product changes

- Original detailed but stylized full-size SUV, physical raycast suspension, four seat/door interactions, hold-vs-tap ownership, hinged collision, hood/cargo, driver/passenger HUD, cabin/external cameras, headlights, wipers, engine/rolling/horn audio. It is an unbranded approximation, not an exact licensed Toyota Land Cruiser model.
- Physical blue handset with real texture-backed screen and input projection, phone camera mode, original multipage UI, real JPEG world camera and bounded silent AVI video, persistent gallery, live world map/weather, opt-in original music, contacts/chat/calls and local utility apps.
- ENet LAN session for up to4 peers: authoritative seats and driver commands, synchronized car/NPC/time/weather/doors, bounded state updates, local reconnect, direct messages and opt-in location sharing, call signaling and actual PCM relay/capture/playback implementation.
- Strict lower-left quarter dynamic joystick, multitouch ownership, deferred contextual press/release, cancellation handling and mode-aware controls. No HUD map, store or run button.
- Close-range foot IK, two-hand steering reach, phone wrist/arm alignment, simple procedural swimming and jump poses, audio-energy jaw motion, music opt-in and background speech pause.
- Original layered ridge atlas shared by sky and distant water reflection. It replaces photographic tree ghosts, without adding distant mesh draw calls. Day/weather integration remains shared.

## Local evidence at integration checkpoint

These are direct Godot4.5.1 results from the current source before the next GitHub build, not an APK acceptance claim:

| Test | Result / actual scope |
| --- | --- |
| Existing Python suite plus new asset/permission/provenance cases |61 pass at this checkpoint; final CI is authoritative for later additions |
| Imported human runtime |112 checks; skin, rig, animation and real Godot APIs |
| Movement |23 checks from real viewport input through CharacterBody physics |
| Context controls |20 checks, including hold/release, cancellation, concurrent pedals/steering, phone focus and passenger restrictions |
| Integrated main scene |27 checks; phone/camera/menu transitions, physical driving/braking, safe exit, host seat ACK, pause/resume; clean engine log after wrist-basis normalization fix |
| Phone module |48 checks, including projected touchscreen app activation and actual file encode/reload/delete |
| Phone rendered scene |Actual JPEG world capture, multi-frame AVI and gallery playback; screenshots visually reviewed and hand occlusion corrected in progress |
| Vehicle |Independent rigid physics/suspension/collision tests; final count and values in vehicle report |
| LAN service |43 unit checks and66 assertions across3 real ENet processes at the initial transport checkpoint |
| Full scene smoke |Real input displacement, authored character, finite stone, ripple, NPC and birds pass |
| Sky/weather |8 actual rendered conditions inspected; new ridge artifacts corrected |

Files in `build/` are transient local evidence until packed by CI. Tests do not infer hardware performance from headless physics. Full-world LAN integration, final ARM64 archive checks and final emulator execution must be attached to the exact shipped source commit.

## Deliberate limitations and follow-up

- Physical Galaxy A35 installation, sustained30FPS, thermals, battery and two-device Wi-Fi/microphone acoustic quality remain unverified.
- Voice capture/transport is implemented but lacks professional acoustic echo cancellation and compressed Opus. Headless PCM-byte tests do not prove a real conversation sounds good.
- Vehicle art is visibly simplified; mirrors are reflective materials rather than live rear views. Entry/exit and hand poses need further close-up polish.
- Phone Portrait changes camera optics, not semantic portrait blur. Current video is bounded, silent MJPEG inside private app storage, not a hardware Android video recorder.
- Existing speech remains121 clips from one synthetic MMS voice under CC BY-NC4.0; it must be replaced before commercial distribution. No six natural human voices are claimed.
- A full explorable mountainous world, professionally authored swimming/boarding/sleep animation, NPC driving, rich natural voice diversity and fully networked loose-object simulation are not claimed complete at this checkpoint.
- No main merge or production signing key was performed. Draft PR remains the review surface.

## Reproduction and handoff

Use Godot4.5.1 and the checked-in workflow. Keep exact source/asset hashes. Do not weaken gate assertions to pass CI. The only old gate budget change is resident150seconds. Export ARM64 before the isolated x86_64 validation adjustment; keep its original frame-pacing settings. Validate `assets/build_info.json`, external `SOURCE_COMMIT`, APK SHA256, ELF ABI, apksigner and permission allowlist together. Revisit current PR/head before continuing, because later checkpoints supersede this file's initial local counts.

## Subsequent integration correction

Checkpoint ab4b889's Android run49457953753 failed at a real Vorbis shutdown resource error after49 phone assertions, before APK export. Three clean repetitions verified the subsequent playback-retirement fix. This failure is preserved, not relabeled successful.

The next checkpoint adds51 production-world LAN integration assertions and fixes remote-avatar collision impulses, grows vehicle checks to41, LAN unit49/three-process72, and adds18 resident prop checks. Full Android phone interaction/persistence is now a required platform step. A shared-objects module is being developed separately; only a later explicitly tested checkpoint may claim replicated stones/birds.
