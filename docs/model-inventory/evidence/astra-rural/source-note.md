# Rural Opel Astra candidate · OROM detached review

**Build scope.** 2007 Opel Astra G Classic II five-door, left-hand drive. Same base as the already checked-in studio trim, never mislabelled as the 2003 Germany edition. Manufacturer references: [Opel history](https://www.media.stellantis.com/em-en/opel/press/25-years-ago-launch-of-the-opel-astra-g) and [GM Poland Classic II dimension sheet, p. 2](https://dixi-car.pl/doc/opel-astra-classic-dane.pdf#page=2). The original 4.110 m body length, 1.709 m width between body sides, 1.425 m height to roof, and 2.606 m wheelbase are source design targets, not the bounding box with folded surfaces, mirrors, dressed plates and antenna. Wheels here are plausible used 15-inch pressed steel fitment; no claim of a photographed vehicle or exact factory-option catalogue. Print uses a deliberately fictional zero number with TJ lettering.

**Design.** Real inset trapezoidal upper intake, restrained stamped wheel flares and optics, independently constructed open pressed-steel wheels with 4×100 hubs, neutral glazing and restrained low body paint/dust grading. Corrected per-material UV export for seven painted surfaces, both registration prints and the original cloth. Medium keeps actual animated pivots and two plate meshes; all very distant graphics are simplified, and the far GLB has opaque glazing and no small plate print. Existing cockpit, seat/hub/car transforms, Jolt, drivetrain, ownership and collision were not re-authored. Original local procedural assets only. The factory media are references, not game textures. No external mesh, photo rip or distribution-rights representation.

| Level | Original triangles | Candidate triangles | Original packed | Candidate packed |
|---|---:|---:|---:|---:|
| Near | 381,057 | 179,123 | 2,407,882 B | 1,824,624 B |
| Medium | 44,690 | 24,367 | 649,928 B | 365,278 B |
| Far | 11,321 | 6,375 | 265,650 B | 141,458 B |
| Total | | | 3,323,460 B | 2,331,360 B |

Zstandard packing tested via the unchanged shipped loader with matched bytes. GLBs total 5,377,044 B versus 11,995,756 B. This is file storage, **not** an Android thermal/FPS or installed size measurement. Near retains original 159 material surfaces (not a frame draw count), medium increases from 48 to 50 for two physical plates, far goes from eight to nine for its distinct steel wheel material. No claim of improved draw-call counts. Model displays only where the original distances would allow it (near limited to two instances inside 14 m).

**Evidence.** `verify/asset_audit.json` records actual exact Zstd/GLB sizes, geometry, kept matrices, hashes and all plate, enamel and cloth streams. All 20 near and 12 mid pivots preserved; max matrix delta at any ported pivot <0.00000004, exact 2.606 m center separation. Near Blender original swept sample test passed 242 door pairs and 44 parked-wheel/door pairs. Godot 4.6.3 rig, LOD and 24-template sharing tests passed in the isolated original viewer. Shipped synthetic native Jolt yard drove all three real Astra registry rows using actual keyboard brake/accelerate/enter/exit, with identical baseline 4.412, 4.425 and 4.296 m/s readings. Khronos validator reports no mesh errors; auto-generated tangent warnings are in the near validator JSON. Exact files `author/out`; camera equal paired Godot Mobile software captures `out/godot`, original `../base/out/godot`. The studio/yard are not OROM Main or physical Android. This bundle did not alter any tracked path or push any branch.

## Offline source

Edited Blender source `author/out/Astra.blend`, original edited generator modules in `author/`. Blender 4.3.2, Python with NumPy/Pillow, and Zstd. From `author/`:

```sh
python3 plate.py
blender -b -t 1 --factory-startup --python-exit-code 1 -P build.py
mv out/Astra.glb raw.glb
python3 repair_uv.py raw.glb uvfixed.glb
blender -b -t 1 --factory-startup --python-exit-code 1 -P mobile_near.py
blender -b -t 1 --factory-startup --python-exit-code 1 -P mobile_medium.py
blender -b -t 1 --factory-startup --python-exit-code 1 -P lod.py
python3 pack.py
blender -b -t 1 --factory-startup --python-exit-code 1 -P clearance.py
```

The frozen review candidate is identified by file SHA. Blender exporter hashes can vary with exporter versions or machine precision. Use the existing pack file and compare `verify/asset_audit.json` before review. Reference commit `a73eab52adfa288c9baa6e441c30b9523b817191`.
