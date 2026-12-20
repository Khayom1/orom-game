# Android release checks for the living district

The checks are local, optional and excluded from the shipping pack. They do not add a HUD, telemetry, network service or new permission.

## Reproduce the data/launch gate

1. Hydrate the **exact candidate** and produce an Android-preset PCK via the regular project build. Use Godot 4.6.3. Do not equate loose files with exported resources.
2. Run `tools/verify_district_pck.sh <godot> <exported.pck> <sha256>` from an empty project directory as documented in the helper. The expanded dependency probe actually decompresses and imports both LODs of each fleet family. Swapping the Corolla .orom bytes without its matching index now fails **even though scripts and the Kamol scene can load**. This accepts the pair of art files actually reviewed, rather than imposing the newest Corolla design.
3. On that same PCK run `qa/yozgand_district_fleet_test.gd` with `--headless --fixed-fps 60 -- --android-safe-profile` and a clean data directory. The scene must mount **two Opel + two Corolla**, not just valid donor art. Run `tools/check_apk.py --help` for the final APK's readable license notices, dynamic imports, ARM64 library and source-appropriate fleet check. For any added assets retain their applicable notices in the exported file itself.
4. Verify the *actual* candidate with SDK `apksigner verify --verbose --print-certs path/to/candidate.apk` first; require command success. Pass its complete unmodified stdout to `tools/check_development_signing.py --signature-report report.txt --report signer.json` for the pre-existing development identity. Neither probe accesses a private key. A different certificate, missing trusted signing channel or missing APK is a blocker; do not generate a new key or uninstall the old build to pass.

## Read-only physical presentation run

Use a previously authorized **local USB physical Samsung Galaxy A35 5G (SM-A356 family)**, the exact candidate and stock display settings. This collector does not install, sign, launch, unlock, drive, alter thermal policy or upload anything. Pick a known scene: daytime populated Ёзғанд street, busy Панҷ bazaar around a taxi run, or a connected multiplayer guest. Witness that the release is rendering the actual native viewport (2340×1080 landscape at 1.0 for this route), players/traffic/residents are present, normal HUD/gameplay is foreground and an operator follows the route. OS resolution *alone* does not prove native game rendering. Record render tier and brightness, ambient conditions, exact build, starting battery and thermal state. Start locally with stock user data, a writable new output location, and note USB charging.

```sh
python tools/android/a35_presentation.py --serial USB_DEVICE --apk-sha256 VERIFIED_HEX \
  --workload panj-market-traffic --out a35-market-run1.json
```

Repeat at least three times per matched stress route (default: five-minute warm-up + ten-minute continuous sample per run) and on both peers where required. If the compositor exposes several matching layers, supply the exact data-producing game SurfaceView listed by `adb -s USB_DEVICE shell dumpsys SurfaceFlinger --list` with `--layer`. If the manufacturer has disabled present fences, report unavailable; never substitute desktop FPS, a recorded video, refresh rate, Java UI frames, or Godot's callback FPS.

The collector reads the second column of the actual game buffer layer (see [AOSP FrameTracker](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/services/surfaceflinger/FrameTracker.cpp) and [frame-history layout](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/services/surfaceflinger/FrameTracker.h)). It excludes previous history, pending/invalid fences and duplicates; overlapping ring history is required. Missing surface data, changed foreground/process, substantial uncovered time or severe Android thermal state cannot yield a clean measurement. It checks an exact installed-APK hash, foreground and thermal state periodically; it does not continuously measure skin temperature or replace a crash/ANR/tombstone review. Its strictly reported 30-FPS floor requires every observed inter-presentation gap to be ≤33,333,334 ns, and reports average and tail times separately. The result is **never whole-game acceptance**.

## Workload / visual equivalence

`minimap_workload.gd` opens the real Solo title, moves into the loaded Panj market beside existing workers and a civilian taxi, verifies four playable vehicles and native viewport scaling, rotates a stationary avatar, then translates the avatar and checks ordered map geometry. It runs in the matching real renderer, with the ordinary game HUD. A local software renderer can validate chart redraws, input behavior and capture pixels; do **not** use fixed-FPS or virtual/software rendering to claim handset frame times.
