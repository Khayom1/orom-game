#!/usr/bin/env bash
# Rebuild review artifacts off-tree. No runtime copy or automatic promotion.
set -euo pipefail
repo="$(git rev-parse --show-toplevel)"
source_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
out="${1:?new output directory outside the checkout}"
site="${2:-hospital}"
case "$site" in hospital|reception) ;; *) exit 2;; esac
test ! -e "$out"
mkdir -p "$out"
out="$(realpath "$out")"
case "$out/" in "$repo/"*) rmdir "$out"; echo "Use an output directory outside the checkout." >&2; exit 1;; esac
cp -R "$source_dir/$site" "$source_dir/src" "$out/"
mkdir -p "$out"/{temp,trial,base/assets/"$site"}
export TMPDIR="$out/temp" OMP_NUM_THREADS=3 OPENBLAS_NUM_THREADS=1
git -C "$repo" show ae19676b9bfef86b95b32aecc2e36875f8c32191:assets/$site/${site}_far.glb > "$out/base/assets/$site/${site}_far.glb"
g++ -std=c++17 -O3 -fopenmp -o "$out/temp/illum" "$out/src/illum.cpp" -l:libembree4.so.4
"${BLENDER:-blender}" -b -t 3 --factory-startup --python-exit-code 1 -P "$out/$site/assemble.py" -- export
printf 'config_version=5\n' > "$out/trial/project.godot"
cp "$out/src/pack.gd" "$out/trial/"
"${GODOT:-godot}" --headless --path "$out/trial" --script res://pack.gd -- "$out" "$site"
