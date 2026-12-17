#!/bin/sh
set -eu
studio=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
fleet="$studio/../jarvis3/j3-lr127-rural-fleet"
godot=${GODOT:-godot}
mkdir -p "$studio/out"
work=$(mktemp -d "$studio/out/interactive.XXXXXX")
trap 'rm -rf "$work"' EXIT
python3 -B -O "$fleet/integration_public/stage_public.py" --output "$work/yard"
cp "$studio/viewer/rig.gd" "$studio/viewer/fleet.gd" "$studio/drive/play.gd" "$work/yard/"
"$godot" --headless --editor --import --path "$work/yard"
"$godot" "$@" --audio-driver Dummy --path "$work/yard" --script res://play.gd -- "$studio/viewer/models"
