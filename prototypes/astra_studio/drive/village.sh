#!/bin/sh
# Build a private Godot import cache and render the unmodified Sarband district.
set -eu
studio=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
root="$studio/../.."
godot=${GODOT:-godot}
test -s "$studio/out/Astra.glb"
work=$(mktemp -d "$studio/out/sarband.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R "$root/game" "$root/project.godot" "$root/assets" "$root/shaders" "$work/"
"$godot" --headless --editor --import --path "$work"
"$godot" --audio-driver Dummy --rendering-method gl_compatibility --path "$work" \
    --script "$studio/drive/village.gd" -- "$studio"
