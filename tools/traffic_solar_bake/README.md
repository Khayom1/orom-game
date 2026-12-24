# Bake the traffic silhouettes (desktop only)
Optional; the compressed, shared MeshLibrary already ships under assets/traffic_fleet.
These shadows use the actual imported traffic models instead of reproducing every
material in the sun shadow passes. Rendered car bodies and collision are unchanged.
The extraction preserves the original axle positions, wheels and body transforms.
Fit uses 16 cross-sections from actual triangle/plane intersections, a gently inset
convex radial outline at each section, and four 10-sided wheels. No runtime scripts
rebuild these meshes. The contact patch still handles the lowest wheels.

From the project root with imports available (Godot 4, Python 3 with SciPy/NumPy):
```sh
export OROM_BAKE_DIR="$(mktemp -d)"
godot --headless --path . --script res://tools/traffic_solar_bake/extract.gd
python3 tools/traffic_solar_bake/fit.py
godot --headless --path . --script res://tools/traffic_solar_bake/pack.gd
godot --headless --path . --script res://qa/traffic_solar_hulls.gd
```
