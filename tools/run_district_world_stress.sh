#!/usr/bin/env bash
# Use the Android preset's PCK and a stock matching desktop Godot build.
# Input pack must be outside the checkout or may be passed via an absolute path.
set -euo pipefail
if [[ $# != 2 ]]; then
  printf 'Usage: %s <godot-executable> <android-preset.pck>\n' "$0" >&2
  exit 2
fi
engine=$(realpath -- "$(command -v -- "$1")")
pack=$(realpath -- "$2")
script=$(realpath -- "$(dirname "$0")/../qa/yozgand_world_physics_stress.gd")
[[ -x "$engine" && -r "$pack" && -r "$script" ]]
case "$pack" in *.pck) ;; *) echo "Pass an exported .pck file." >&2; exit 2;; esac
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/empty" "$work/data" "$work/config" "$work/cache"
# Both cwd and --path must be clean; running from the checkout can silently
# let a loose shader or GDScript satisfy a dependency missing from the PCK.
cd "$work/empty"
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
"$engine" --headless --fixed-fps 60 --path "$work/empty" --main-pack "$pack" --script "$script" -- --android-safe-profile 2>&1 | tee "$work/log"
# An optional sub-system can throw without preventing the title from opening;
# a passing numerical total alone must not turn a script error into a pass.
if grep -q 'SCRIPT ERROR:' "$work/log" || ! grep -Eq '^WORLD_STRESS [1-9][0-9]*/[1-9][0-9]*$' "$work/log"; then
  echo "World stress gate failed or did not finish." >&2
  exit 1
fi
