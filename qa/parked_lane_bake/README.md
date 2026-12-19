# Rebuild the two static Opel paint reflections

These are day-only **scene** captures, not photography of the real-world village.
In the stock 0.5.8 title select High and start Solo; the QA camera then captures
all six fixed directions per bay. It hides the moving fleet, local avatar, and
HUD before capture. The field of view is 90°, each side is square. Two baked
position samples from the build-26 district are (-133.1818, .7390, -12.1536)
and (-165.4995, .5295, -9.8392) in metres. The influence zones use the actual
authored bay centers, about 0.29 m from each sampled chassis origin.

With the verified 4.6.3 desktop engine and the Android-profile game closure:
1. Use a writable, empty profile (set XDG_DATA_HOME). Set OROM_REFLECT_OUT to
   an existing output directory. Launch the stock title with
   `--main-pack <pack> --script <absolute path to capture.gd> -- --android-safe-profile --bake`.
   Obtain 0-0.png through 1-5.png. The renderer used for the committed bake is OpenGL Compatibility.
2. `python3 pack_octahedra.py <output-directory> parking.png` (requires Pillow and NumPy).
3. With Godot, run `--headless --script <absolute path to save_texture.gd> -- <absolute path to parking.png> <absolute path to parking_radiance.res>`.
   No image baking, mipmap generation or probe cameras run during gameplay.
4. Run `qa/yozgand_parked_reflection.gd` from the actual game closure with
   `--android-safe-profile`, then again with `--low`. The stock title selects the tier.
   Run the capture script without `--bake` against before/after closures to compare the
   same four in-world views. Re-bake if the houses or tree line by these bays changes.
