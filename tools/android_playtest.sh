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
  # Retry a read crossing a diagnostic write, without accepting a stale sample.
  for _ in 1 2 3 4; do
    if adb_cmd exec-out run-as "$pkg" cat files/diagnostics.json >"$out/$1.json" &&
      python -c 'import json,sys; d=json.load(open(sys.argv[1])); assert len(d["position"])==3' "$out/$1.json"; then
      return 0
    fi
    sleep 0.2
  done
  echo "Could not read complete diagnostic: $1" >&2
  return 1
}
replay() {
  adb_cmd shell CLASSPATH=/data/local/tmp/orom-input.jar app_process /system/bin com.orom.qa.TouchReplay "$1" "$width" "$height"
}
adb_cmd push build/orom-input.jar /data/local/tmp/orom-input.jar
adb_cmd logcat -c
adb_cmd shell am force-stop "$pkg"
# Godot 4.5.1 GodotActivity.EXTRA_COMMAND_LINE_PARAMS; not the older command_line key.
adb_cmd shell am start -W -n "$activity" --esa command_line_params '--,--android-test'
deadline=$((SECONDS + 90))
until adb_cmd exec-out run-as "$pkg" cat files/diagnostics.json >"$out/before.json" 2>/dev/null; do
  (( SECONDS < deadline )) || { echo 'No gameplay diagnostic after Android cold start' >&2; exit 1; }
  sleep 2
done
sleep 2
snapshot cold
telemetry before
read -r width height < <(python -c 'from PIL import Image; import sys; print(*Image.open(sys.argv[1]).size)' "$out/cold.png")
if (( width < height )); then echo 'Game did not enter landscape' >&2; exit 1; fi
# Video is supplementary evidence; all input/position checks remain mandatory.
timeout 50 adb shell screenrecord --size 1280x720 --bit-rate 4000000 --time-limit 40 /sdcard/orom-gameplay.mp4 >"$out/screenrecord.log" 2>&1 &
recording=$!
replay move-look >"$out/touch-replay.log" 2>&1 &
touch_process=$!
sleep 1.7
telemetry multitouch
wait "$touch_process"
sleep 2
snapshot moved
telemetry moved
replay camera
sleep 2
snapshot first-person
replay camera
sleep 2
snapshot third-person
adb_cmd shell input keyevent KEYCODE_HOME
sleep 2
adb_cmd shell am start -W -n "$activity"
sleep 3
snapshot return
telemetry return
adb_cmd shell dumpsys meminfo "$pkg" >"$out/memory.txt"
adb_cmd logcat -d >"$out/logcat.txt"
if grep -E 'FATAL EXCEPTION|Fatal signal|SCRIPT ERROR|Shader compilation failed|ANR in com.orom' "$out/logcat.txt"; then exit 1; fi
python tools/check_android_metrics.py "$out"
finish_recording
echo OROM_ANDROID_OK
