#!/usr/bin/env bash
# Use the hosted SDK even when cmdline-tools isn't on PATH. Accept fresh SDKs too.
set -euo pipefail
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
: "${sdk:?Set ANDROID_HOME to an Android SDK directory}"
export ANDROID_HOME="$sdk" ANDROID_SDK_ROOT="$sdk"
manager=$(command -v sdkmanager || true)
for path in "$sdk"/cmdline-tools/{latest,*}/bin/sdkmanager "$sdk"/tools/bin/sdkmanager; do
  if [[ -x "$path" ]]; then manager="$path"; break; fi
done
required=(platform-tools/adb build-tools/35.0.1/{apksigner,aapt2,zipalign,d8} platforms/android-35/android.jar)
for file in "${required[@]}"; do
  if [[ ! -s "$sdk/$file" ]]; then
    if [[ ! -x "$manager" ]]; then
      tmp=$(mktemp -d)
      trap 'rm -rf "$tmp"' EXIT
      curl -fsSL --retry 3 -o "$tmp/tools.zip" https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
      echo "2d2d50857e4eb553af5a6dc3ad507a17adf43d115264b1afc116f95c92e5e258  $tmp/tools.zip" | sha256sum -c -
      unzip -q "$tmp/tools.zip" -d "$tmp"
      manager="$tmp/cmdline-tools/bin/sdkmanager"
    fi
    "$manager" --sdk_root="$sdk" --install 'platform-tools' 'build-tools;35.0.1' 'platforms;android-35'
    break
  fi
done
for file in "${required[@]}"; do
  [[ -s "$sdk/$file" ]] || { echo "Missing Android SDK component: $file" >&2; exit 1; }
done
"$sdk/build-tools/35.0.1/aapt2" version
"$sdk/build-tools/35.0.1/apksigner" version
