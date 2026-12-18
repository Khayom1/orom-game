# OROM private visit performance QA

This is a separate launch scene, not a setting or service in the game. The release APK remains unchanged and its stock `qa/*` export exclusion is retained. No network telemetry, game save edits, screenshots/readback, cloud service or new HUD controls. Use a local developer copy with OROM's assets already hydrated.

The three fixed scenarios load the **actual** game via Settings → Ёзғанд: native west spawn, authored stock camera placed on mapped RБ08 at s=2596 m, and the stock visitor near the Panj arrival plaza after the six civic gates finish loading. Later positions use intentional QA placement and grounded ray checks, not a driving or streaming stress test. The ordinary private HUD, quality settings, FPS cap, camera and lighting stay in effect. Do not touch controls, background or rotate the app during collection. The old main scene is hidden/paused while sampling; return and unchanged inspection save count are asserted.

## Fast numeric preflight

Copy only this folder to `qa/yozgand_perf` in a local source snapshot. Keep separate user data to avoid reading the ordinary game's preferences.

```sh
XDG_DATA_HOME="$PWD/.qa-private-data" godot --headless --path "$PWD" res://qa/yozgand_perf/visit_perf.tscn
find .qa-private-data -name orom-private-visit-perf.json
python3 qa/yozgand_perf/verify_receipt.py /path/from/previous/command.json
```

Headless outputs source and manifest SHA-256s, actual stock camera transform/frustum/ground state, private viewport sizes, resident node counts, staged gate counts, and engine-reported debug static allocation bytes when available. It submits **no timings or renderer counters for the sampled views**. Check-in and staged build wall intervals are diagnostic only, not render timings; headless node counts include resident dormant/LOD nodes and are not visible draws. The headless window dimensions are virtual.

For optional local rendered smoke, use the same scene command without `--headless` and keep renderer, resolution, quality, VSync and FPS cap constant between runs. Supply no `--fixed-fps`. Software-rendered results are labeled software and cannot stand in for a phone.

## Optional physical Android QA build (not a release)

Use Android SDK tools, a locally configured Godot 4.6.3 Android debug template and JDK per [Godot Android export setup](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_android.html). This staging command copies only game resources into a new temporary project, preserves the existing export exclude filter and includes the dedicated QA scene under a new temporary prefix. Normal Android package and configs are never written; the temporary package is `com.orom.privatevisit.qa` and its Internet/audio-record permissions are disabled. No signing key, plugins or services are added.

```sh
SRC=/path/to/hydrated-orom
QA=/path/to/new-qa-only-project
OUT=/path/for/local/orom-private-visit-qa.apk
python3 "$SRC/qa/yozgand_perf/stage_android_qa.py" "$SRC" "$QA"
godot --headless --path "$QA" --editor --import
godot --headless --path "$QA" --export-debug "Android Private Visit QA" "$OUT"
adb install -r "$OUT"
```

Launch **OROM Private Visit QA** on a locally connected test device. It opens the three scenes and exits after writing a private local JSON report. For a single authorized USB device, retrieve it with the Android debug bridge ([ADB official docs](https://developer.android.com/tools/adb)):

```sh
adb exec-out run-as com.orom.privatevisit.qa cat files/orom-private-visit-perf.json > private-visit-phone.json
python3 "$SRC/qa/yozgand_perf/verify_receipt.py" private-visit-phone.json
```

With multiple devices, explicitly select the intended ADB target. Run three times per configuration, keep thermal/power state, device model, engine, renderer, resolution, cap and HUD comparable, and independently confirm this is a physical handset. Do not put device IDs in the receipt. If the local debug file lands elsewhere, the runner prints the path at exit; inspect only the QA package's app-private directory. For an abandoned run, use the OS back/close operation. Uninstall the QA package when finished if desired; do not uninstall the normal OROM package.

## Interpretation

Each rendered checkpoint warms 45 frames, then samples 120 monotonic intervals between `RenderingServer.frame_post_draw` signals and the **private SubViewport** visible draw calls, objects and primitives. The report gives min, nearest-rank p50/p95 and max; after warm-up, no capture, serialization or scene census occurs inside the timed batch. These intervals include app cadence, caps and CPU/GPU interaction; they are not GPU timing, actual display-present deadlines, full-game heavy play or Android acceptance. The Godot [viewport render counters](https://docs.godotengine.org/en/4.6/classes/class_viewport.html#class-viewport-method-get-render-info) are distinct from the process-global static debug [memory monitor](https://docs.godotengine.org/en/4.6/classes/class_performance.html). Native APKs can remap script files, so the Android receipt identifies the stamped source inputs of the isolated stage, not the binary APK build hash. Android mode never self-certifies a physical device.

Repository verification was native headless on exact relevant source fingerprints. This environment did not have a physical Android handset, SDK/ADB, or a verified Android export. No renderer slot was used for this pass.
