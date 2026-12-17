#!/bin/sh
# Exit if the LR-127 native scene, virtual seat, controls or telemetry fail.
# Use GODOT to select the reference 4.6.3 binary and run under Xvfb if needed.
set -eu
studio=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
fleet="$studio/../jarvis3/j3-lr127-rural-fleet"
godot=${GODOT:-godot}
test -s "$studio/out/Astra.glb"
work=$(mktemp -d "$studio/out/drive.XXXXXX")
trap 'rm -rf "$work"' EXIT
python3 -B -O "$fleet/integration_public/stage_public.py" --output "$work/yard"
"$godot" --headless --editor --import --path "$work/yard"
"$godot" --fixed-fps 60 --audio-driver Dummy --path "$work/yard" \
    --script "$studio/drive/capture.gd" -- "$studio" "$work/control" --baseline
"$godot" --fixed-fps 60 --audio-driver Dummy --path "$work/yard" \
    --script "$studio/drive/capture.gd" -- "$studio" "$work/frames"
# Verify that adding the replacement visual preserved every sampled trace field.
cmp "$work/control/drive.csv" "$work/frames/drive.csv"
# Frame zero initializes the deferred Godot camera transform.
ffmpeg -v error -framerate 15 -start_number 1 -i "$work/frames/frame-%04d.png" \
    -c:v libx264 -crf 17 -pix_fmt yuv420p -movflags +faststart "$work/drive.mp4"
mv "$work/frames/drive.csv" "$work/drive.mp4" "$studio/out/"
