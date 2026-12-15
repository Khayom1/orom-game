# OROM 0.5 — validation boundaries and reproduction

The delivered APK, captures and reports must identify the same Git commit. A local
test result is useful engineering evidence, but does not make a later Android
export pass. The authoritative platform result is the Actions run for that exact
source. See `OROM_05.md` for checkpoint outcomes and remaining product limitations.

## What each environment proves

| Environment | Evidence it can provide | What it cannot establish |
| --- | --- | --- |
| Godot 4.5.1 headless, real main scenes | Actual character/rigid-body physics, input dispatch, contact events, animation state, files, ENet messages and ownership | Visual quality, GPU speed, a physical microphone or Android lifecycle |
| Linux Mesa render | Real rendered world, 3D phone input, live camera frames, screenshot inspection, native mixed audio captured by MovieMaker | Galaxy A35 FPS, heat, battery, display pacing or loudspeaker quality |
| Android x86_64 emulator | Android install, offline startup, native MotionEvents, simultaneous fingers, pause/resume, phone camera/gallery persistence | Execution of ARM64 instructions or performance on the A35 |
| Signed ARM64 APK inspection | Signature validity, ARM64 ELF contents, manifest permissions, embedded source hash and bundled licenses | Successful installation or sustained play on hardware by itself |
| Physical Galaxy A35 and a second phone | Required next acceptance environment for actual ARM64 play, prolonged performance, touch ergonomics, hotspot and acoustic calls | Not available in this engineering environment |

The emulator export alone disables Android Swappy to avoid the documented
gfxstream queue mismatch. The delivered ARM64 export is made first, with the
original production frame-pacing settings. The workflow restores temporary
settings afterwards. The emulator adjustment is never described as an A35 fix.

## Regression suites

`.github/workflows/android.yml` is the executable list of required gates. The
existing movement, interaction, wildlife, imported-character, frame-time,
climate, lodging, resident and voice assertions remain required. New native
suites cover the physical car, contextual input, actual main-scene integration,
phone/media storage, resident props and LAN. Log gates reject runtime/script
errors even when the last test assertion passed.

Useful focused commands from the prepared repository root:

```sh
godot --version
python3 -m unittest discover -s tests -v
python3 tools/phone_assets.py --check
godot --headless --path . --script res://qa/vehicle_test.gd
godot --headless --path . --script res://qa/vehicle_audio_test.gd
godot --headless --path . --script res://qa/phone_test.gd
godot --headless --path . --script res://qa/resident_activity_test.gd
godot --headless --path . --script res://qa/control_context_test.gd
godot --headless --path . --script res://qa/product_test.gd
godot --headless --path . --script res://qa/lan_unit_test.gd
python3 tools/test_lan.py --godot godot
python3 tools/test_product_lan.py --godot godot
python3 tools/test_shared_objects.py --godot godot
```

Use the pinned **4.5.1** executable, not an unrelated system Godot. Import once
before testing; do not run concurrent editor imports into the same `.godot`
directory. Multi-process LAN tests use independently named private QA data and
actual loopback ENet sockets, not mocked RPC calls. Their captured reports state
that no physical Android Wi-Fi pair was tested.

## Video and audio evidence

`qa/product_capture.gd` stages a repeatable actual-world sequence. Location setup
cuts are labelled; interactions then run through gameplay controls. Godot
MovieMaker writes the real rendered frames and the real engine audio mix.
`tools/encode_product_video.py` transcodes those streams to MP4 without replacing
the soundtrack or generating frames. Its report checks audio presence, decoded
RMS, clipping count, resolution, duration and hashes.

The movie's **20 FPS is its encoding cadence**. MovieMaker may take several real
minutes to produce a short sequence; the movie is not a real-time performance
benchmark. A muted screenshot renderer is not an audio listening test. Dedicated
vehicle mixer captures independently verify engine/rolling/horn/mute/distance
behaviour. None of these replaces a real phone speaker/microphone test.

The phone Camera app is a separate feature: it writes new in-world JPEGs and
short **silent MJPEG AVI** clips. The delivery MP4 with engine sound does not imply
that the in-game handset records sound or native H.264.

## Short render profiling protocol

`qa/profile_route.gd` samples 60 real presented-to-the-renderer frame intervals
after 18 warm-up frames, at 1280 × 720, Balanced, render scale 0.85, adaptive
resolution disabled and the 30 FPS cap selected. It records monotonic wall-time
intervals, median draw calls/primitives and Godot's memory counters. The coast
view is reproduced in a separate checkout at the exact 0.4 baseline
`200f89d7a3a46e84c674d93ce3d2e8aedd45a401`. The untracked profiling harness does not
alter that baseline's game logic or assets. New phone views are measured only
in 0.5 because that feature does not exist in 0.4.

```sh
OROM_GODOT=/absolute/path/to/godot-4.5.1 \
  python3 tools/local_render.py --script res://qa/profile_route.gd -- source-label
```

The local adapter is Mesa **llvmpipe**. Results are short sequential samples on a
shared CPU, not controlled benchmark trials. Static engine memory is not Android
process PSS; reported render memory is not a measured physical phone allocation;
frame intervals are not GPU execution times or display presentation times.
Report the sample values and their scope without translating them into A35 FPS.

## APK provenance and install acceptance

The ARM64 artifact contains `SOURCE_COMMIT`, `SHA256SUMS`, `signature.txt`,
`badging.txt`, `permissions.txt`, `permission-check.json`, `apk.json` and asset
manifests. The same commit/version is embedded in `assets/build_info.json` inside
the APK. `tools/check_apk.py` checks it alongside the required license files and
ELF architecture. Only INTERNET for LAN and RECORD_AUDIO for explicit calls are
allowed by the permission gate; the in-game camera does not need Android CAMERA.

Package: `com.orom.stillwaters`; version: `0.5.0`, version code `5`. Signing is
development only. A cached development key supports subsequent builds while that
cache survives; it does not establish compatibility with 0.2's discarded key.
Do not uninstall an existing copy without understanding that Android may delete
its app-private photos, messages and settings. No release signing key is created
or published by this workflow.

Physical acceptance still needs a clean A35 cold start, update compatibility,
at least a sustained shore/car/phone session, multi-touch at phone scale, gallery
storage pressure, Wi-Fi disconnect/reconnect, and a bidirectional real-microphone
call between two devices. Retain honest failures and measurements for those tasks.
