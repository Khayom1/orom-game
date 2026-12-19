#!/usr/bin/env bash
# Verify a trusted local Android export. No installation or network access.
set -euo pipefail
if [[ $# != 3 ]]; then
  printf 'Usage: %s <godot-executable> <android-preset.pck> <expected-sha256>\n' "$0" >&2
  exit 2
fi
engine=$(realpath -- "$(command -v -- "$1")")
pack=$(realpath -- "$2")
expected="${3,,}"
here=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
probe="$here/qa/yozgand_pck_dependency_check.gd"
if [[ ! -x "$engine" || ! -f "$pack" || ! -r "$pack" || ! -s "$pack" || "$pack" != *.pck || ! -r "$probe" ]]; then
  echo "PCK_VERIFY_FAIL expected executable Godot and a readable nonempty .pck" >&2
  exit 2
fi
if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
  echo "PCK_VERIFY_FAIL expected SHA-256 must be 64 hexadecimal characters" >&2
  exit 2
fi
# stdin form is independent of the pack's filename or whitespace around it.
read -r actual _ < <(sha256sum < "$pack")
if [[ "$actual" != "$expected" ]]; then
  echo "PCK_VERIFY_FAIL SHA-256 mismatch: $actual" >&2
  exit 1
fi
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/empty" "$work/data" "$work/config" "$work/cache"
cd "$work/empty"
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
# Preserve all console output, but distinguish compile/pack errors from optional
# Linux WebRTC warnings when opening Android resources for stock Solo.
if ! timeout 120 "$engine" --headless --path "$work/empty" --main-pack "$pack" --script "$probe" 2>&1 | tee "$work/dependencies.log"; then
  echo "PCK_VERIFY_FAIL dependency process did not succeed" >&2
  exit 1
fi
if grep -q 'SCRIPT ERROR:' "$work/dependencies.log" ||
    ! awk '/^PCK_DEPENDENCIES [1-9][0-9]*\/[1-9][0-9]*$/ {
      split($2, counts, "/"); if (counts[1] == counts[2]) complete++
    } END { exit complete != 1 }' "$work/dependencies.log"; then
  echo "PCK_VERIFY_FAIL dependency result was incomplete or errored" >&2
  exit 1
fi
timeout 240 bash "$here/tools/run_district_world_stress.sh" "$engine" "$pack"
echo "PCK_VERIFIED_SHA256 $actual"
