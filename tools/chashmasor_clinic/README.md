# Chashmasor clinic and public reception art build

The packed close/far scenes are the only hospital visual models in the game.
This folder contains source for the close model, the static illumination bake
and the Godot packer. It does not change collision, gameplay, routes, or the
portable binary scenes at build time.

From the repository root, run `bash tools/chashmasor_clinic/rebuild.sh /path/to/new-output-directory`.
Use Blender 4.3 with NumPy and Pillow in its Python runtime, DejaVu fonts,
C++17/OpenMP with Embree 4 headers/runtime, and Godot 4.6.3. `BLENDER` and
`GODOT` can name the corresponding binaries. The historical far GLB is pulled
from the exact retained Git parent (fetch it first if using a shallow clone).
Outputs and packaging diagnostics appear in `out/hospital` inside the chosen
output directory. Blender, Font, and Godot build differences can affect bytes;
the release evidence pins the exact packed SHA-256 values.

For the public reception use the same command with a second argument
`reception`; the packed results appear in `out/reception`.
