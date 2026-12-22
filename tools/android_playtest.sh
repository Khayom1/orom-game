#!/usr/bin/env bash
set -euo pipefail
out=${1:-build/guest}
mkdir -p "$out"
pkg=com.orom.stillwaters
adb_cmd() { timeout 25 adb "$@"; }
activity=$(adb_cmd shell cmd package resolve-activity --brief "$pkg" | tr -d '\r' | tail -1)
[[ "$activity" == */* ]] || { echo 'No launch activity' >&2; exit 1; }
recording=""
finish_recording() {
  if [[ -n "$recording" ]]; then
    timeout 5 adb shell pkill -INT screenrecord >/dev/null 2>&1 || true
    wait "$recording" 2>/dev/null || true
    timeout 10 adb pull /sdcard/orom-gameplay.mp4 "$out/gameplay.mp4" >/dev/null 2>&1 || true
    recording=""
  fi
}
trap finish_recording EXIT
snapshot() {
  adb_cmd shell pidof "$pkg" >/dev/null
  adb_cmd exec-out screencap -p >"$out/$1.png"
  python tools/check_capture.py "$out/$1.png"
}
telemetry() {
  # Debug-only, local application data; never includes an account or device ID.
  local args=("$out/$1.json" --wait-sample --timeout 15 --package "$pkg")
  [[ -z "${2:-}" ]] || args+=(--after "$out/$2.json")
  # A fast diagnostic cadence must not acknowledge before real movement occurs.
  [[ "$1" != multitouch ]] || args+=(--two-pointers --min-horizontal-progress 0.50)
  [[ "$1" != pre-home ]] || args+=(--grounded-released)
  python tools/check_android_metrics.py "${args[@]}"
}
replay() {
  adb_cmd shell CLASSPATH=/data/local/tmp/orom-input.jar app_process /system/bin com.orom.qa.TouchReplay "$1" "$width" "$height"
}
adb_cmd push build/orom-input.jar /data/local/tmp/orom-input.jar
adb_cmd logcat -c
adb_cmd shell am force-stop "$pkg"
# The disposable test guest must not intercept touches with Android's first-run
# "Viewing full screen" dialog. Android CTS uses the same secure setting.
adb_cmd shell settings put secure immersive_mode_confirmations confirmed
adb_cmd shell settings get secure immersive_mode_confirmations | tr -d '\r' | grep -Fx confirmed
adb_cmd shell run-as "$pkg" rm -f files/diagnostics.json
# Godot 4.6.3 strips intent command-line extras for exported launcher aliases.
# Only the disposable x86_64 QA APK embeds '-- --android-test' in trusted _cl_.
# check_apk.py verifies that payload before installation; ARM64 forbids it.
adb_cmd shell am start -W -n "$activity"
# Vulkan/SwiftShader can compile its first shaders slowly. Require two valid
# advancing physics samples within a hard deadline, not adb's exit status.
python tools/check_android_metrics.py "$out" --wait-startup --timeout 180 --package "$pkg"
# A live game can keep rendering behind a failed Pixel Launcher modal. Preserve
# that independent guest failure, recover only its exact package once, and
# require the actual OROM window/activity before any gameplay touch is injected.
python tools/android_foreground.py "$out/foreground-cold" --package "$pkg"
snapshot cold
read -r width height < <(python -c 'from PIL import Image; import sys; print(*Image.open(sys.argv[1]).size)' "$out/cold.png")
if (( width < height )); then echo 'Game did not enter landscape' >&2; exit 1; fi
# Video is supplementary evidence; all input/position checks remain mandatory.
timeout 50 adb shell screenrecord --size 1280x720 --bit-rate 4000000 --time-limit 40 /sdcard/orom-gameplay.mp4 >"$out/screenrecord.log" 2>&1 &
recording=$!
adb_cmd shell rm -f /data/local/tmp/orom-touch-observed
replay move-look >"$out/touch-replay.log" 2>&1 &
touch_process=$!
telemetry multitouch before
adb_cmd shell touch /data/local/tmp/orom-touch-observed
wait "$touch_process"
sleep 2
snapshot moved
telemetry moved multitouch
replay camera
sleep 2
snapshot first-person
replay camera
sleep 2
snapshot third-person
# Preserve moved.json as input/jump evidence. Lifecycle starts only after a fresh
# landed sample; slow software rendering can leave that earlier sample midair.
telemetry pre-home moved
adb_cmd shell input keyevent KEYCODE_HOME
sleep 2
adb_cmd shell am start -W -n "$activity"
sleep 3
python tools/android_foreground.py "$out/foreground-return" --package "$pkg"
snapshot return
telemetry return pre-home
python tools/check_android_metrics.py "$out"
finish_recording
# New product paths are driven by native MotionEvents, using only read-only
# projection diagnostics from the real handset. App-private JPEG bytes and a
# genuine force-stop/cold restart establish persistence, not file presence alone.
python tools/android_phone_test.py "$out" --package "$pkg" --activity "$activity" --width "$width" --height "$height"
# Exercise the actual optional FPS UI and requested120cap on this disposable
# guest before any LAN permission/call phase. Actual observed FPS is distinct
# from that cap; Android test mode does not claim config/benchmark persistence.
timeout 230 python tools/android_performance_test.py "$out/android-performance" --package "$pkg" --activity "$activity" --width "$width" --height "$height" 2>&1 | tee "$out/android-performance.log"
grep -F OROM_ANDROID_PERFORMANCE_OK "$out/android-performance.log"
# Only after offline cold-start, lifecycle and phone persistence have passed,
# exercise the explicit LAN call / Android permission path against a local peer.
# This helper enables Wi-Fi for that phase and restores the offline state. A
# concrete unavailable virtual microphone is recorded separately from PCM proof.
timeout 230 python tools/test_android_voice.py "$out/android-voice" --package "$pkg" --activity "$activity" --width "$width" --height "$height" --godot godot
adb_cmd shell dumpsys meminfo "$pkg" >"$out/memory.txt"
adb_cmd logcat -d >"$out/logcat.txt"
if grep -E 'FATAL EXCEPTION|Fatal signal|SCRIPT ERROR|[[:space:]][EF][[:space:]]godot[[:space:]]*:|Shader compilation failed|QueuePresentKHR failed|Couldn.t present to Vulkan queue|ANR in com.orom' "$out/logcat.txt"; then exit 1; fi
echo OROM_ANDROID_OK
