#!/usr/bin/env bash
# Run the actual ARM-only APK through the Android system image's ARM translation.
# The guest never connects to the network during the cold start or walkthrough.
set -euo pipefail
apk=${1:?Usage: tools/emulator.sh path/to/arm64.apk}
sdk=${ANDROID_HOME:?Set ANDROID_HOME}
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
out="$PWD/build/guest"
mkdir -p "$out"
image='system-images;android-30;google_apis;x86_64'
sdkmanager --version
sdkmanager --install "emulator" "$image" 2>&1 | tr "\r" "\n" | tee "$out/install.log" | tail -30
echo no | avdmanager create avd --force --name oromtest --package "$image" --device pixel_4
emulator -avd oromtest -no-window -no-boot-anim -no-snapshot -no-audio -gpu swiftshader_indirect \
  -camera-back none -camera-front none -memory 4096 -cores 2 >"$out/boot.log" 2>&1 &
emu=$!
finish_emulator() {
  adb logcat -d >"$out/logcat.txt" || true
  tail -50 "$out/boot.log"
  adb emu kill || true
  wait "$emu" || true
}
trap finish_emulator EXIT
timeout 120 adb wait-for-device
timeout 240 bash -c 'until [[ "$(adb shell getprop sys.boot_completed | tr -d "\r")" == 1 ]]; do sleep 2; done'
adb shell input keyevent 82
adb shell wm size 540x1080
adb shell wm density 220
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
adb shell settings get global airplane_mode_on | grep -q 1
adb shell getprop ro.product.cpu.abilist | tee "$out/abi.txt" | grep arm64-v8a
adb install -r "$apk"
bash tools/android_playtest.sh "$out"
