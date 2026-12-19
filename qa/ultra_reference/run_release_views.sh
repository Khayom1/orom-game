#!/usr/bin/env bash
# Execute on a Linux host with Xorg dummy/llvmpipe; or use run instructions to
# invoke four_views.gd directly with a real device render display.
set -eu
if [ "$#" -ne 3 ]; then echo 'Usage: run_release_views.sh REPLAY.zip high|ultra FRESH_OUTPUT' >&2;exit 2;fi
tool=$(cd "$(dirname "$0")" && pwd)
repo=${OROM_SOURCE:-$(cd "$tool/../.." && pwd)}
pack=$(realpath "$1"); profile=$2; output=$(realpath -m "$3")
case "$profile" in high|ultra);;*)exit 2;;esac
if [ -e "$output" ] && [ -n "$(ls -A "$output")" ];then echo 'Fresh output directory required' >&2;exit 2;fi
mkdir -p "$output"
sha256sum "$pack" | cut -d' ' -f1 >"$output/pack.sha256"
LC_ALL=C LP_NUM_THREADS=${LP_NUM_THREADS:-2} XDG_DATA_HOME="$output/home" XDG_CACHE_HOME="$output/cache" OROM_CAPTURE_DIR="$output" OROM_COMPARE_PROFILE="$profile" OROM_RENDER_TIMEOUT=${OROM_RENDER_TIMEOUT:-600} OROM_RENDER_METHOD=${OROM_RENDER_METHOD:-gl_compatibility} \
  taskset -c "${OROM_QA_CPUS:-0-1}" python3 "$repo/tools/local_render.py" --fixed-fps 60 --main-pack "$pack" --script "$tool/four_views.gd" -- --android-safe-profile >"$output/run.log" 2>&1
[ "$(grep -c '^GAMEPLAY_CAPTURE ' "$output/run.log")" = 4 ]
