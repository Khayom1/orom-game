# Astra G Classic II • 2007 • five-door

Private rebuild for `preview/orom-room-code-058` at `6fd992cc1b00370dc9d56fa109e91ef29099257b`. The active district uses [three identical gray rows](../../game/yozgand/district_fleet_roster.json) and one mesh bank. Its compressed near and far assets are the new LOD1 and LOD2. The other colours and the separate plates in the legacy driving yard are independent of the district registry.

[Editable master](source/Astra.blend) · [Studio](viewer/) · [Test strip](../../qa/astra_track.tscn) · [District drive checks](../../qa/astra_drive.gd) · [Three-peer seat check](../../qa/astra_peer.gd)

| Master | Driving LOD |
|---|---|
| ![](evidence/058/master-quarter.webp) | ![](evidence/058/lite-quarter.webp) |
| ![](evidence/058/master-driver.webp) | ![](evidence/058/lite-driver.webp) |

[Rear](evidence/058/master-tail.webp) · [Side](evidence/058/master-left.webp) · [Matte](evidence/058/matte-quarter.webp)

The [2007 PL data sheet, p. 3](https://dixi-car.pl/doc/opel-astra-classic-dane.pdf#page=3) gives 1.6 Twinport, 76 kW, 147 Nm, 5MT, 11.5 s to 100 km/h and 188 km/h. Z16XEP comes from the chassis and powertrain files. The [RO brochure, pp. 6, 8–9](https://autocatalogarchive.com/wp-content/uploads/2024/11/Opel-Astra-Classic-II-2007-RO.pdf#page=8) informed the dark 220 km/h cluster and the 195/60 R15 88H tyre selection. The OROM alloys and Enamel #747c7e remain. The studio plate reads OROM 001. The district has no individual plate field and its LODs retain blank plates.

The strip uses the district chassis. Run from the repository root with Godot 4.7.2. Tab selects a car, E toggles driver control while stationary, C switches view, W/S drives, A/D steers, Space brakes and R resets. The district test uses the actual actor, doors and HUD. The staged strip has no actor.

```sh
godot qa/astra_track.tscn
godot --headless --fixed-fps 60 qa/astra_track.tscn -- --bench
godot --headless --max-fps 60 --script qa/astra_drive.gd
```

On Linux, the 120 s strip run reached 187.90 km/h and took 12.33 s to reach 100. Existing physics were retained. The needle uses horizontal body speed × 3.6 and a 240° sweep ending at 220 km/h. The benchmark checks every running sample. The district test also exercises slip inputs, braking, zero at rest and LOD rebinding. Three local processes exercised seat exclusion over ENet and over a local WSS room with relay enabled. No public deployment, independent Internet path, physical Android results or verified visual percentage.

## Inspect and drive

Run commands from this directory. Opening `viewer/project.godot` in Godot 4.7.2 or running `godot --path viewer` uses the checked-in compressed assets directly. Drag to orbit, scroll to zoom, use the arrows to change views and P to change paint. Keys 1 through 6 animate the front left, front right, rear left and rear right doors, bonnet and hatch. H hides the control hint.

For the separate Linux driving yard, set `GODOT` to the path of the official 4.6.3 executable and run `drive/play.sh`. It stages LR-127 in a temporary project and selects the exact registry rows 001, 009 and 017 before spawning. Tab selects a parked car, E enters or leaves, W/S drives or reverses, A/D steers, Space brakes, C changes the camera, R toggles wet pavement and wipers, and L switches the emitting headlamp material. Use 1–6 while parked. This is virtual seat control. The skinned character is a separate Godot motion study.

## Archived renders from before the rebuild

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

## Rebuilt runtime storage

| Detail | Triangles | GLB bytes | Zstandard bytes |
|---|---:|---:|---:|
| Master | 501,439 | 13,078,900 | 3,652,445 |
| Driving | 88,108 | 3,157,276 | 1,101,051 |
| Distant | 14,498 | 760,944 | 341,682 |

All levels are shared. The near district LOD keeps the instrument geometry, steering and gear pivots, with 137 material slots. The distant model is for exterior use with opaque glass. Expect differences in reflected highlights, lens fluting, tyre detail, wheel trim, switchgear, and the manual HVAC controls. The two district packs are larger than before. Check memory, thermal behaviour and frame time on hardware.

## Rebuild and verify

```sh
blender -b --factory-startup --python-exit-code 1 -P build.py
blender -b --factory-startup --python-exit-code 1 -P clearance.py
blender -b --factory-startup --python-exit-code 1 -P lod.py
blender -b --factory-startup --python-exit-code 1 -P measure.py
python3 pack.py
godot --headless --path viewer -- --validate
godot --headless --path viewer -- --validate-lod
godot --headless --path viewer --script res://test_fleet.gd
drive/play.sh --headless --fixed-fps 60
```

To reproduce comparison renders, set STUDIO_HDR to Studio Small 08 1K and run `WIDTH=1152 SAMPLES=12 DENOISE=1 python review.py` with Blender's bpy 4.3.0 and OIDN support. This renders the reimported GLBs. For a deliberate mesh revision update the two source checksums in tools/materialize_district_fleet_art.py after inspecting the new files, run that tool and copy the editable master from out/ to source/.

Blender 4.3.2 writes editable and interchange files to `out/`. Add `-- preview` to the build with `STUDIO_HDR` set to a local HDR file for Cycles. To recover only the checked-in near mesh run `zstd -d viewer/models/Astra.glb.zst -o Astra.glb`. Packing uses the zstd CLI. The authoring scripts regenerate the model procedurally. GLB container hashes may change on a rebuild.

The exported door sweeps passed 242 front/rear pair checks and 44 static door/wheel checks in Blender. The clearance check samples discrete poses and excludes the fixed body and suspension travel. The 24-instance Godot test stresses one shared asset and checks paint isolation, resource sharing, LOD transitions and removal. The three-car keyboard test separately exercises virtual entry, motion, braking and exit for each trim instance. The native [capture runner](drive/README.md) compares the recorded telemetry fields for 660 ticks with and without the visual replacement.

Run `godot --path viewer -- --stills`, `--lod` or `--movie` with a graphical display. For the separate entry clip run `python3 drive/actor.py` with NumPy, Pillow and Node available, then `godot --path viewer --resolution 960x540 -- --entry`. Encode the numbered PNG files from `out/godot/entry` at 18 fps and `out/godot/frames` at 24 fps. For the village run the project asset preparation first to supply `assets/visual/lighting.hdr`.
