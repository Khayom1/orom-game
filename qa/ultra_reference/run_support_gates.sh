#!/usr/bin/env bash
# One headless scene at a time; no screenshots, install, handset/FPS inference or network.
set -eu
if [ "$#" -ne 2 ];then echo 'usage: run_support_gates.sh PACK FRESH-OUTPUT' >&2;exit 2;fi
d=$(cd "$(dirname "$0")" && pwd);repo=${OROM_SOURCE:-$(cd "$d/../.." && pwd)};p=$(realpath "$1");out=$(realpath -m "$2")
if [ -e "$out" ] && [ -n "$(ls -A "$out")" ];then echo 'Fresh output directory required' >&2;exit 2;fi
mkdir -p "$out";sha256sum "$p" |cut -d' ' -f1 >"$out/pack.sha256"
for s in yozgand_shell_collision_hash panj_arrival_test yozgand_ultra_profile_test;do
 mkdir -p "$out/$s";LP_NUM_THREADS=2 XDG_DATA_HOME="$out/$s/data" XDG_CACHE_HOME="$out/cache" \
 taskset -c "${OROM_QA_CPUS:-0-1}" "${OROM_GODOT:-godot}" --headless --audio-driver Dummy --fixed-fps 60 --main-pack "$p" --script "$repo/qa/$s.gd" -- --android-safe-profile >"$out/$s/log" 2>&1
done
grep -F '36cc9e1bced8f068b4dce575d1ad145f83124a11843da571098a89f579c958db cells=127' "$out/yozgand_shell_collision_hash/log"
grep -E 'PANJ_TRANSFORMED_DESTINATION ([0-9]+)/\1 buildings=6' "$out/panj_arrival_test/log"
grep -E 'ULTRA_PROFILE ([0-9]+)/\1' "$out/yozgand_ultra_profile_test/log"
