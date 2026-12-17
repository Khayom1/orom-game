# Astra G Classic II • 2007 • five-door

**Visual review in progress.** This is one new model in three drivable colours. The main game and the LR-127 chassis, driveline, condition and collision code remain unchanged. The seven other models are behind the owner's first-model quality gate.

![Godot studio](evidence/angle.webp)

[Editable Blender file](source/Astra.blend) · [Godot studio](viewer/) · [Driving and suspension](evidence/drive.mp4) · [Doors, bonnet and hatch](evidence/panels.mp4) · [Driver entry](evidence/entry.mp4) · [Telemetry](evidence/drive.csv)

## Inspect and drive

Run commands from this directory. Opening `viewer/project.godot` in Godot 4.7.2 or running `godot --path viewer` uses the checked-in compressed assets directly. Drag to orbit, scroll to zoom, use the arrows to change views and P to change paint. Keys 1 through 6 animate the front left, front right, rear left and rear right doors, bonnet and hatch. H hides the control hint.

For the separate Linux driving yard, set `GODOT` to the path of the official 4.6.3 executable and run `drive/play.sh`. It stages LR-127 in a temporary project and selects the exact registry rows 001, 009 and 017 before spawning. Tab selects a parked car, E enters or leaves, W/S drives or reverses, A/D steers, Space brakes, C changes the camera, R toggles wet pavement and wipers, and L switches the emitting headlamp material. Use 1–6 while parked. This is virtual seat control. The skinned character is a separate Godot motion study.

## Renders

| [Front](evidence/front.webp) | [Rear](evidence/rear.webp) | [Side](evidence/side.webp) |
|---|---|---|
| ![](evidence/front.webp) | ![](evidence/rear.webp) | ![](evidence/side.webp) |
| [Dashboard](evidence/cabin.webp) | [Driver](evidence/driver.webp) | [Doors](evidence/doors.webp) |
| ![](evidence/cabin.webp) | ![](evidence/driver.webp) | ![](evidence/doors.webp) |
| [Night](evidence/night.webp) | [Rain](evidence/rain.webp) | [Sarband teahouse](evidence/village.webp) |
| ![](evidence/night.webp) | ![](evidence/rain.webp) | ![](evidence/village.webp) |

[Roof](evidence/top.webp) · [Rear quarter](evidence/rear_angle.webp) · [All panels](evidence/open.webp) · [Dark blue](evidence/dark_blue.webp) · [Muted green](evidence/muted_green.webp)

Blender Cycles from the exported mesh, with the 1K CC0 [Studio Small 08](https://polyhaven.com/a/studio_small_08) environment for lighting only. [Front](evidence/cycles_front.webp) · [Rear](evidence/cycles_rear.webp) · [Side](evidence/cycles_side.webp). The WebP files are direct encodings of the render outputs. The village image is an isolated instance of the existing Sarband scene, terrain and teahouse. See [project asset notices](../../THIRD_PARTY_NOTICES.md).

## Geometry and provenance

The [GM Poland Classic II sheet, p. 2](https://dixi-car.pl/doc/opel-astra-classic-dane.pdf#page=2) specifies 4,110 × 1,709 × 1,425 mm, wheelbase 2,606 mm and front/rear tracks 1,484/1,460 mm. The LR-127/129 selection is Z16XEP 1.6 petrol with the five-speed manual. Axle centers are at −1.266 and +1.340 m relative to the bumper midpoint. The exported envelope includes the number plates, mirrors and antenna. The vehicle faces Godot −Z with the driver on the left.

The [front photograph](https://commons.wikimedia.org/wiki/File:Opel_Astra_G_front_20081128.jpg), [rear](https://commons.wikimedia.org/wiki/File:Opel_Astra_G_rear_20081128.jpg), [second rear view](https://commons.wikimedia.org/wiki/File:Opel_Astra_G_rear_20101017.jpg) and [Classic](https://commons.wikimedia.org/wiki/File:Opel_Astra_G_Classic.jpg) informed the tapered glasshouse, flared arches, rising side moulding and stacked lamps. The reference has softer transitions at the nose and C pillars, a more recessed grille and more intricate reflector optics. These differences, panel and seat fit, mirror reflections, interior texture detail and hand contact remain visible review items. The 15-inch alloy, rear trim and luggage compartment are estimates. No approval of trim accuracy, AAA fidelity, trademark use or distribution rights is implied.

Body, wheel, seating, instrument and texture geometry are original to this study. The module headers cite additional photographic and technical references. No external car meshes, game rips or photo textures were imported. Driver entry uses the project's [Microsoft Rocketbox model and licensed conversion](../../assets/characters/README.md), including the [Microsoft](../../assets/characters/LICENSE-MICROSOFT.md), [conversion](../../assets/characters/LICENSE-CONVERSION.md) and [decoder](../../assets/characters/LICENSE-MESHOPTIMIZER.md) notices. The male chair clip at the [upstream page](https://ch-bas.github.io/rocketbox-threejs/animations/index.json) changed size. The isolated actor builder pins the updated SHA-256 without altering the main game's input manifest. The driver starts beside the open door. The clip uses authored seat motion and procedural limb targets. It does not certify continuous hand, roof or sill clearance.

## Runtime storage

| Detail | Triangles | GLB bytes | Zstandard bytes |
|---|---:|---:|---:|
| [Near](evidence/lod0.webp) | 381,057 | 9,651,856 | 2,407,882 |
| [Medium](evidence/lod1.webp) | 44,690 | 1,744,484 | 649,928 |
| [Far](evidence/lod2.webp) | 11,321 | 599,416 | 265,650 |
| Total | | 11,995,756 | 3,323,460 |

Each level is packed once across all paints. Zstandard is lossless relative to the individual GLBs. LOD1/2 deliberately reduce geometry and remove the lacquer maps and number lettering. LOD2 has opaque glazing and is intended for closed parked cars. The loader verifies size and SHA-256, loads each template on first use, shares meshes and caps LOD0 at two within 14 m. LOD1 extends to 38 m. All three templates remain cached once used. Source files, the gallery and test harness are outside the runtime model budget. Disk bytes do not measure decoded memory or frame time. The near mesh still has 159 material slots. No physical Galaxy A35, Android thermal run or FPS claim.

## Rebuild and verify

```sh
blender -b --factory-startup --python-exit-code 1 -P build.py
blender -b --factory-startup --python-exit-code 1 -P clearance.py
blender -b --factory-startup --python-exit-code 1 -P lod.py
python3 pack.py
godot --headless --path viewer -- --validate
godot --headless --path viewer -- --validate-lod
godot --headless --path viewer --script res://test_fleet.gd
drive/play.sh --headless --fixed-fps 60
```

Blender 4.3.2 writes editable and interchange files to `out/`. Add `-- preview` to the build with `STUDIO_HDR` set to a local HDR file for Cycles. To recover only the checked-in near mesh run `zstd -d viewer/models/Astra.glb.zst -o Astra.glb`. Packing uses the zstd CLI. The authoring scripts regenerate the model procedurally. GLB container hashes may change on a rebuild.

The exported door sweeps passed 242 front/rear pair checks and 44 static door/wheel checks in Blender. The clearance check samples discrete poses and excludes the fixed body and suspension travel. The 24-instance Godot test stresses one shared asset and checks paint isolation, resource sharing, LOD transitions and removal. The three-car keyboard test separately exercises virtual entry, motion, braking and exit for each trim instance. The native [capture runner](drive/README.md) compares the recorded telemetry fields for 660 ticks with and without the visual replacement.

Run `godot --path viewer -- --stills`, `--lod` or `--movie` with a graphical display. For the separate entry clip run `python3 drive/actor.py` with NumPy, Pillow and Node available, then `godot --path viewer --resolution 960x540 -- --entry`. Encode the numbered PNG files from `out/godot/entry` at 18 fps and `out/godot/frames` at 24 fps. For the village run the project asset preparation first to supply `assets/visual/lighting.hdr`.
