#!/usr/bin/env bash
# Android lifecycle/input validation on a native x86_64 guest. The distributable
# APK remains ARM64; emulator observations are never Galaxy A35 performance data.
set -euo pipefail

emulator_ready() {
  [[ -x "$sdk/emulator/emulator" ]] &&
    timeout 15 "$sdk/emulator/emulator" -version >"$out/emulator-version.txt" 2>&1
}

system_image_ready() {
  local directory="$sdk/${image//;/\/}"
  local component
  for component in package.xml system.img ramdisk.img; do
    [[ -s "$directory/$component" ]] || return 1
  done
  [[ -s "$directory/kernel-ranchu" || -s "$directory/kernel-ranchu-64" ]]
}

install_component() {
  local package=$1 verifier=$2 label=$3 attempt log
  for attempt in 1 2; do
    log="$out/install-$label-$attempt.log"
    echo "Installing missing Android component $package (attempt $attempt/2; 120 s limit)"
    if timeout 120 sdkmanager --install "$package" >"$log" 2>&1 && "$verifier"; then
      echo "Verified Android component: $package"
      return 0
    fi
    tr '\r' '\n' <"$log" | tail -15
    echo "Android component attempt $attempt failed installation or validation: $package" >&2
    if (( attempt < 2 )); then sleep 3; fi
  done
  return 1
}

prepare_sdk_components() {
  if emulator_ready; then
    echo 'Reusing verified preinstalled Android Emulator; no SDK emulator update requested'
  else
    install_component emulator emulator_ready emulator || return 1
  fi
  if system_image_ready; then
    echo "Reusing installed Android system image: $image"
  else
    install_component "$image" system_image_ready system-image || return 1
  fi
}

# Tests source only the component preparation functions with a disposable fake SDK.
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then return 0; fi

apk=${1:?Usage: tools/emulator.sh path/to/x86_64-validation.apk}
sdk=${ANDROID_HOME:?Set ANDROID_HOME}
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
out="$PWD/build/guest"
mkdir -p "$out"

# avdmanager and emulator otherwise disagree when the hosted runner sets an
# Android user home. Own both paths and verify discovery before waiting for adb.
work=$(mktemp -d "${RUNNER_TEMP:-/tmp}/orom-android.XXXXXX")
export ANDROID_USER_HOME="$work/user"
export ANDROID_AVD_HOME="$work/avd"
export ANDROID_SERIAL=emulator-5554
unset ANDROID_SDK_HOME
mkdir -p "$ANDROID_USER_HOME" "$ANDROID_AVD_HOME"
emu=""
adb_cmd() { timeout 20 adb -s "$ANDROID_SERIAL" "$@"; }
finish_emulator() {
  local result=$?
  trap - EXIT
  # Every cleanup operation is bounded, including the no-device failure path.
  timeout 8 adb -s "$ANDROID_SERIAL" logcat -d >"$out/logcat.txt" 2>&1 || true
  tail -70 "$out/boot.log" 2>/dev/null || true
  timeout 8 adb -s "$ANDROID_SERIAL" emu kill >/dev/null 2>&1 || true
  if [[ -n "$emu" ]] && kill -0 "$emu" 2>/dev/null; then
    kill "$emu" 2>/dev/null || true
    for _ in 1 2 3 4 5; do
      kill -0 "$emu" 2>/dev/null || break
      sleep 1
    done
    kill -KILL "$emu" 2>/dev/null || true
  fi
  rm -rf "$work"
  exit "$result"
}
trap finish_emulator EXIT

image='system-images;android-35;google_apis;x86_64'
sdkmanager --version
prepare_sdk_components 2>&1 | tee "$out/install.log"
printf 'no\n' | avdmanager create avd --force --name oromtest \
  --path "$ANDROID_AVD_HOME/oromtest.avd" --package "$image" --device pixel_4
test -s "$ANDROID_AVD_HOME/oromtest.ini"
emulator -list-avds | tee "$out/avds.txt" | grep -Fx oromtest
emulator -avd oromtest -port 5554 -no-window -no-boot-anim -no-snapshot -no-audio \
  -gpu swiftshader -accel on -camera-back none -camera-front none \
  -memory 3072 -cores 2 >"$out/boot.log" 2>&1 &
emu=$!

deadline=$((SECONDS + 180))
until [[ "$(timeout 5 adb -s "$ANDROID_SERIAL" get-state 2>/dev/null || true)" == device ]]; do
  kill -0 "$emu" 2>/dev/null || { echo 'Emulator exited before adb connected' >&2; exit 1; }
  (( SECONDS < deadline )) || { echo 'Timed out waiting for emulator transport' >&2; exit 1; }
  sleep 2
done
deadline=$((SECONDS + 180))
until [[ "$(adb_cmd shell getprop sys.boot_completed | tr -d '\r')" == 1 ]]; do
  kill -0 "$emu" 2>/dev/null || { echo 'Emulator exited during boot' >&2; exit 1; }
  (( SECONDS < deadline )) || { echo 'Timed out waiting for Android boot' >&2; exit 1; }
  sleep 2
done

adb_cmd shell input keyevent 82
adb_cmd shell wm size 720x1280
adb_cmd shell wm density 240
adb_cmd shell settings put system accelerometer_rotation 0
adb_cmd shell settings put system user_rotation 1
adb_cmd shell settings put global window_animation_scale 0
adb_cmd shell settings put global transition_animation_scale 0
adb_cmd shell settings put global animator_duration_scale 0
adb_cmd shell cmd connectivity airplane-mode enable
adb_cmd shell svc wifi disable
adb_cmd shell svc data disable
adb_cmd shell settings get global airplane_mode_on | grep -q 1
adb_cmd shell getprop ro.product.cpu.abilist | tee "$out/abi.txt" | grep -q x86_64
timeout 90 adb -s "$ANDROID_SERIAL" install -r "$apk"
python tools/check_apk.py "$apk" --abi x86_64 --require-android-test
bash tools/android_playtest.sh "$out"
