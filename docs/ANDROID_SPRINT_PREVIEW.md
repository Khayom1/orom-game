# Build a separate OROM Sprint Android preview

This recipe builds the ordinary district title screen with Solo and Friends, not an APK containing only an automated test. Its package is `com.orom.stillwaters.sprintpreview`; it does not replace the production game or the older Preview and does not migrate saves. Use this dedicated development signing identity for future updates to the same app; never publish its credentials.

## Isolated export

Prerequisites: Godot **4.6.3 stable** editor and official Android release template from the matching, checksum-verified upstream export templates; Android **build-tools 35.0.1**, platform-tools, configured Android SDK and Java; Blender, Node, FFmpeg, NumPy, SciPy and Pillow for the existing licensed asset pipeline. Fresh CI runners should use `tools/android_sdk.sh`, not depend on `sdkmanager` being on PATH.

From a clean checkout of the intended district branch, with `TOOLS` pointing to the Android build-tools directory, `GODOT` to the pinned editor, `TEMPLATE` to the pinned android_release.apk, and `OUT` to an absolute path outside the checkout:

```sh
python tools/fetch_character.py
python tools/generate_audio.py
python tools/prepare_orom_webrtc_native.py
python tools/refresh_district_export.py --check
mkdir -p "$OUT"
python tools/stage_district_preview.py "$OUT/project" --version-code 28
"$GODOT" --headless --path "$OUT/project" --editor --import
mkdir -p "$OUT/project/tools"
cp tools/configure_imports.py "$OUT/project/tools/"
python "$OUT/project/tools/configure_imports.py"
"$GODOT" --headless --path "$OUT/project" --editor --import
"$GODOT" --headless --path "$OUT/project" --export-release Android "$OUT/unsigned.apk"
python tools/fix_sprint_preview_manifest.py "$OUT/unsigned.apk" "$TEMPLATE" "$OUT/ready.apk" "$TOOLS/apksigner"
"$TOOLS/zipalign" -P 16 4 "$OUT/ready.apk" "$OUT/aligned.apk"
# apksigner obtains passwords interactively or via the private build environment.
"$TOOLS/apksigner" sign --ks "$SPRINT_PREVIEW_KEYSTORE" --v4-signing-enabled false --out "$OUT/OROM-Sprint.apk" "$OUT/aligned.apk"
"$TOOLS/zipalign" -c -P 16 4 "$OUT/OROM-Sprint.apk"
"$TOOLS/apksigner" verify --verbose --print-certs "$OUT/OROM-Sprint.apk"
python tools/check_apk.py "$OUT/OROM-Sprint.apk" --require-notices --require-district-fleet --source-commit "$(git rev-parse HEAD)"
"$TOOLS/aapt2" dump badging "$OUT/OROM-Sprint.apk"
"$TOOLS/aapt2" dump xmltree "$OUT/OROM-Sprint.apk" --file AndroidManifest.xml
```

Both providers must be private and distinct: FileProvider owns `.fileprovider`; InitializationProvider owns `.androidx-startup`. The stock 4.6.3 quick exporter emitted the first value for both, and omitted the themed icon referenced by its own resources table. The finalizer accepts only the known unsigned ZIP layout, Sprint identifier, exact official release template and matching icon resource IDs. It changes only that startup attribute if affected, and restores the single missing compiled drawable. It never operates on published or previously signed APKs.

## First build record (21 December 2026)

- Runtime source `a9d4b3b0cf8c07ebeca0791b7d8f5cb657030d5b`, tree `9c175f029b28662fd69cd56db667ccbb636d9455`; code 28, ARM64 only, Android minimum API 24 / target 36. Installed label: **OROM Sprint**.
- 613 explicit resources; no old APK assets used as build inputs. 3D actors regenerated from pinned inputs (15 animation clips for each main human), procedural water step rebuilt, and the version-pinned 1.2.2 native WebRTC bundle included.
- Unsigned export SHA-256 `c6e26cd44de08352758b5d0c0c499dc747769edc8faf8056e287fde501ea608d`. Fixed unsigned SHA-256 `c03454133b41fe15379919aa910506d8bd45d2a7d43acf8390a815f971fb83e1`; identical when the finalizer ran again from the same export.
- Signed APK SHA-256 `a51f44ef7ec54841187b068df35ba99aaa88d59da85cf833077818b8aacd9f0c`, 143,362,738 bytes. v2 + v3 verified. Public signing certificate SHA-256 `7cfbfeff06ecbc883cc113c2a421ce81cea74e7c28af7a4e1de9015e8a546798`.
- Actual signed APK: exactly INTERNET and RECORD_AUDIO; all three arm64 ELF libraries and ZIP pass 16 KiB alignment checks; 15 required notices, 174 valid imported texture headers. Of 1,447 original ZIP entries only AndroidManifest.xml changed; all 1,334 game asset entries stayed byte-identical. Final badging/resources diagnostics emitted no warnings.
- No physical Galaxy A35 was connected; packaging and desktop simulation do not prove Android install, Wi-Fi microphone, heat, battery or physical FPS. This is a development preview.
