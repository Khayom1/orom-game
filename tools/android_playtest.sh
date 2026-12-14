#!/usr/bin/env bash
set -euo pipefail
out=${1:-build/guest}
mkdir -p "$out"
pkg=com.orom.stillwaters
activity=$(adb shell cmd package resolve-activity --brief "$pkg" | tr -d '\r' | tail -1)
snapshot() {
  adb shell pidof "$pkg" >/dev/null
  adb exec-out screencap -p >"$out/$1.png"
  python tools/check_capture.py "$out/$1.png"
}
adb logcat -c
adb shell am force-stop "$pkg"
adb shell am start -W -n "$activity"
sleep 25
snapshot cold
adb shell input swipe 760 270 440 430 650
adb shell input tap 515 355
sleep 4
snapshot view
adb shell input keyevent KEYCODE_HOME
sleep 3
adb shell am start -W -n "$activity"
sleep 6
snapshot return
adb shell dumpsys meminfo "$pkg" | tee "$out/memory.txt"
adb logcat -d | grep -i -E 'godot|orom' | tail -60 || true
if adb logcat -d | grep -E 'FATAL EXCEPTION|Fatal signal|SCRIPT ERROR|Shader compilation failed|ANR in com.orom'; then exit 1; fi
echo OROM_ANDROID_OK
