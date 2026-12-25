# Scanned dry quartz shoulder scatter
Use the four referenced texture/geometry entries plus glTF from asset source.json.
Save the API's metadata as files.json; save the 1K glTF as rocks.gltf and all included
files under their original basenames. Source files are checked against the upstream
MD5s before processing; SHA256 is included separately for the acquired inputs.
With an empty output directory and Blender 4.3.2 or newer:
```sh
blender -b -P tools/shoulder_stones/prepare.py -- /path/to/inputs /path/to/work
SHRUB_ROCK_BAKE=/path/to/work godot --headless --path . -s tools/shoulder_stones/bake.gd
```
Import the three 1K photographic JPGs (diff, nor_gl, arm) using their committed settings
before the mesh bake. No GLTF, script, canvas or camera is processed during play.

The exact glTF has five physically scanned dry quartz stones. The bake re-centres them,
then reuses them across the original nine internal pebble centres/radii. All existing
149 world scatters, streaming cells, tinting, cutoff, collision and road coordinates
are unchanged. One opaque native instanced draw, original photographic albedo,
tangent-space GL normals and packed AO/roughness/metal. All three detail levels have
actual closed stone geometry, not sprites. No shadow or collision was added to
tiny scattered stones. These are source-derived illustrative scatter, not a claim to
geological survey of any site in Tajikistan.
