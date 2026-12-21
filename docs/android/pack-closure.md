# Android packaging: compare the final artifact with the tested game

The native app archive can be signed and still point at a missing Android launcher resource. A separately exported PCK can pass its own in-engine tests without proving that the same content shipped in the APK. Check both before distributing an APK.

Using Python 3.11+ and the Android SDK build tools, run from the matching source revision:

```sh
python3 tools/android/verify_pack_closure.py stock-android.pck candidate.apk \
  --pck-sha256 "$RECORDED_STOCK_EXPORT_DIGEST" --aapt2 "$ANDROID_BUILD_TOOLS/aapt2"
```

The offline gate compares **every** asset in the conventional, unencrypted Godot 4.6.3 Android-preset PCK against its exact APK member, then resolves file references in the actual Android resource table. It intentionally supports only that known export format. No private keys or mobile devices are needed. The check is one-way: platform packaging and native Android libraries are verified separately. Apply the existing signature, permission, content-provider, ARM64, license and four-car fleet gates as well. Never assume a private test-package ID is a safe update to a previous installation.

A stock source export lacked `res/mipmap-anydpi-v26/themed_icon.xml` although the table referenced it; this gate correctly rejected it. The corrected local preview compared all 1,234 gameplay entries, 106,563,805 uncompressed bytes, and 70 Android resource paths. These results cover *only* the tested frozen source revision `3ff069ae9e6492ab056063401476d35b9ffd1d53`. No device installation, sustained Galaxy A35 frame rate, thermal behavior or two-phone Internet session is implied.

### Native decoding before release

With an empty project/CWD and fresh profile, load the same exported PCK in Godot:

```sh
"$GODOT" --headless --path "$EMPTY" --main-pack "$PCK" \
  --script "$CHECKOUT/qa/android_sprint/typed_asset_closure.gd" -- "$CHECKOUT/export_presets.cfg"
```

Optional further arguments `res://path/to/changed.gd` require those specific scripts to load as instantiable classes without constructing them. The baseline decoded 383 typed selections with zero failures: 154 scenes (4,838 stored node declarations), 44 images, 55 audio streams, 28 JSON resources, 36 shaders, 6 shader includes, and 60 other native resources. Reading a shader is not compiling it on Mali; a positive scene state count is not proof of visual quality or campus layout. Keep the regular stock Solo/Friends runs and physical GPU measurements separate. A matching Linux WebRTC library may be placed under the otherwise empty QA project's `addons/webrtc_native/lib` for desktop replay; never supply loose gameplay assets there.

### Do hard source bindings resolve in the pack?

```sh
python3 tools/android/verify_script_preloads.py "$PCK" --source "$CHECKOUT" \
  --sha256 "$RECORDED_STOCK_EXPORT_DIGEST"
```

This refuses a mismatched source stamp, dirty/untracked authored scripts, missing compiled or imported targets and unresolved literal `preload("…")` / path-based `extends`. It does not infer dynamic strings or hardware performance. The old `42a0ce4` artifact had *all* its explicitly selected files and even printed a standalone dependency count of 190/190, but Godot also printed compile errors: both its road and minimap scripts referred to one omitted field-drain script. The strict published shell wrapper rejects those engine errors. This offline gate independently identified both conflicting locations. The corrected `8752bb6` pack resolves all 426 literal bindings across 195 authored GDScript files. Test newly composed checkout/pack pairs; an authored-source replay with arbitrary loose files is not the same environment.
