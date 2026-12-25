# Reprocessing the licensed source
The game uses the committed compressed ArrayMesh and mipmapped textures, not Blender or Python.
The exact inputs, CC0 terms, attribution and checksums are in `assets/flowering_shrub/source.json`.
This small flowering shrub is Rico Cilliers’ **Shrub 01** reauthored for the map.
No photographs of other species or generated imagery have been substituted.

## Reproduction
Use an empty scratch input directory S and output directory O, Python with NumPy/Pillow/SciPy,
a C compiler, Blender with NumPy and Godot 4.6.3. Fetch the publisher's metadata
(`metadata` in the JSON → S/files.json), and the four listed source files using their
exact local names. From this tool directory:
```sh
python prepare.py "$S" "$O"
cc -O2 -shared -fPIC portraits.c -o "$O/portraits.so" -lm
python portraits.py "$O"
python layers.py "$O"
blender -b -P simplify.py -- "$O"
```
Copy O/leaf.webp and O/views.webp to assets/flowering_shrub/. Import as VRAM compressed
high quality with mipmaps and 2K original diffuse/alpha resolution, then reimport by running
the editor headless with `--import`. Run `SHRUB_BAKE="$O" godot --headless --path <project> -s tools/flowering_shrub/bake.gd`.
Native QA: `-s qa/flowering_shrub_source.gd` (rendered), and
`--headless -s qa/yozgand_meadow_art_test.gd` (live streaming, utilities and ground support).
For matched real-scene stills, set SHRUB_PROOF to an existing output directory and run
`-s qa/flowering_shrub_capture.gd` with Compatibility and a display.

## Runtime budget
One shared, single-surface ArrayMesh replaces the existing bank slot (4). The existing
world stream, colours, transforms, draw batches, reach and contact behaviour are unchanged.
There is no shrub body, new CPU tick or additional per-instance node. A .96m radial
clearance was reserved by the original art; the scan is inside this envelope.
The near / medium native index sets reuse the root-connected stems and flower heads;
the far four triangles sample the artist geometry projected in two axes. Native
mesh LODs are renderer-selected; thresholds do not promise an exact distance on every device.
The two atlases (2048² and 512×768) have mipmaps and VRAM compression. The same-source
far portraits share the flower atlas; there is no per-frame capture or extra draw.
