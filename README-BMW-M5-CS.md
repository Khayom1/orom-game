# BMW M5 CS driving slice, Unreal Engine 5.8 source
This is a lightweight runtime pawn and original controllable drivetrain for an OROM prototype, not BMW vehicle-control software or a real-vehicle simulator. It uses a fixed 120 Hz planar model with opposing drag/rolling forces, torque/RPM/8-ratio shifts, rear-biased estimated AWD, longitudinal load transfer, two-axle lateral grip and combined braking/turning, Ackermann wheel visual angles, slope and bank, steering and spin per wheel, a chase camera, an overlap-checked rotation and swept chassis translation. It is not full Chaos suspension or a replica of BMW's proprietary controller, and is not replicated multiplayer.

## Add to the Panj project
1. Copy the root `Plugins/OROMBmwDrive` directory and `Source` targets into the PanjIndependent Unreal 5.8 project. Append to the project descriptor (preserve the existing plugins): top-level `"Modules": [{"Name":"PanjIndependent","Type":"Runtime","LoadingPhase":"Default"}]` and plugins entry `{"Name":"OROMBmwDrive","Enabled":true}`.
2. Build the native editor target from a licensed installed Unreal 5.8 and valid C++ toolchain. On Linux, from the project root: `"$UE58/Engine/Build/BatchFiles/Linux/Build.sh" PanjIndependentEditor Linux Development -Project="$PWD/PanjIndependent.uproject" -WaitMutex`. On Windows, use `Engine\Build\BatchFiles\Build.bat PanjIndependentEditor Win64 Development -Project="C:\absolute\PanjIndependent.uproject"`. This repository's C++ Unreal adapter was not compiled in the current environment.
3. In the native editor, create a Blueprint child of `OROMBmwM5CSPawn` and set its mesh defaults. Place the pawn on the Panj road, center 74 cm above road at the real axle-group origin. Set `Auto Possess Player` to `Player 0` on this actor in this driving-preview map only. Or, if using a PlayerStart and not a placed pawn, set `Default Pawn Class` to your configured pawn Blueprint on a Blueprint child of `OROMBmwDriveGameMode`. Do not enable both routes (avoid duplicate spawned pawns). Unreal Python can use `unreal.load_class(None, "/Script/OROMBmwDrive.OROMBmwM5CSPawn")`, set `auto_possess_player` to `unreal.AutoReceiveInput.PLAYER0`, and call the reflected `configure_meshes` method on a placed instance.
4. Inputs: W/Up accelerate, S/Down brake, A/D or left/right arrows steer, R changes Drive/Reverse (does not select reverse at speed), Space parks; gamepad left stick/triggers and bottom/right face buttons correspond. Mobile control UI is not included. For a separate widget or BP input adapter, disable `Poll Keyboard And Gamepad` and feed `SetDriveInputs` / `SelectReverse`; brake or steer inputs are normalized.
5. Ensure the road surface blocks the pawn and the ground probe's `Visibility` trace channel. Simple drivable collision meshes are preferred when possible; default quad traces use complex collision to follow the imported roadway. Flat test-plane colliders are not a substitute for road validation. Test hills, curb boundaries, hits on roadside solid meshes, and preloaded street sections.

### Mesh/shell conventions
- +X forward, +Y right, +Z up, UE centimetres. Shell pivot at ground level below the tuned reference point (wheel positions in metres relative to body origin: front +1.40154, rear -1.58046, each side ±0.8125 / ±0.797 width). The pawn's collision box center sits 74 cm above the road and shell local position defaults to Z=-74 cm. BMW's measured reference underbody clearance is 119 mm; that is not the collision-box center.
- For rolling and steering, the shell must omit static baked wheel geometry. Supply front and rear wheel meshes node-centered at hub, axle axis +Y and default finished rim face towards +Y. Right rims keep that face, left rims rotate 180° and all four spin around the physical axle. The intentionally conservative collision shape is not a deformable body; note render details such as mirrors can project beyond it. If supplied a single fused exterior, leave wheel meshes empty rather than duplicating baked wheels; explain the visual limitation.
- Camera is a single active chase camera. Shell/wheel actors are content-independent; this plugin does not generate or license any exterior model.

## Source and estimates
[BMW PressClub January 2021 M5 CS specification and power graph, pages 1–3](https://www.press.bmwgroup.com/greece/article/attachment/T0324970EL/470779) gives: 4,395 cc; 467 kW (635 PS) at 6000 rpm; 750 Nm from 1800–5950 rpm; unladen mass 1825 kg DIN / 1900 kg EU by the respective standards (model uses EU); 2982 mm wheelbase; 1625/1594 mm tracks; 275/35ZR20 and 285/35ZR20; 5001×1903×1468 mm; 12.6 m turning circle; drag area 0.80 m²; forward ratios 5.000/3.200/2.143/1.720/1.313/1.000/0.823/0.640 and reverse 3.478, final drive 3.154. BMW gives 0–100 in 3.0 s, 0–200 in 10.4 s on this sheet and 10.3 s in [its launch article](https://www.press.bmwgroup.com/asia/article/detail/T0325152EN/the-new-bmw-m5-cs), and 305 km/h electronically limited. No official numbers are inferred from a game model.
Working tire radius, unloaded nominal radius calculation, torque outside the published plateau/peak anchors, shift cut and launch, AWD split, estimated grip, air density, braking bias/forces, roll/pitch, position of mass, drag losses and road grip factors are preview choices, not BMW measurements. Model does not simulate true tire carcass, ABS sensor cycling, brake heat, suspension travel or tire damage.

## Independent test (no Unreal required)
From the scratch source root (or adapt the test path if integrated elsewhere):

```sh
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic tests/drive_test.cpp \
  -IPlugins/OROMBmwDrive/Source/OROMBmwDrive/Public -o /tmp/orom-bmw-drive-test
/tmp/orom-bmw-drive-test
```

This verifies deterministic native model behavior only. The full throttle figures currently produced by the SI model on its ideal flat dry fixture were 3.13 s to 100 km/h, 9.93 s to 200 km/h, and 300.88 km/h at 60 seconds. These figures are not used as exact manufacturer performance, game FPS, Unreal in-editor results, Android results, or a guarantee on Panj's roads. Validate Unreal compilation and do a PIE drive, actual road collider sweep and hilly/mobile run before calling the build playable on hardware.

The art recipe `art/bmw/build_cabin_and_wheels.py` accepts a locally
authorized and sanitized OBJ plus output directory:
```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  --python art/bmw/build_cabin_and_wheels.py -- /local/approved/source.obj /local/staged-bmw
```
It preserves the green body and prepares a chassis without spinning parts and
four centered wheel visuals. Raw source meshes are not mirrored here.
The measured source hub positions are recorded in `art/bmw/BMW-Wheel-Axles.json`.
The measured source axle midpoint and preview model’s mass-reference pivot differ
by about 20 cm along the car; align shell to configured hub locations during UE
import instead of moving the physics pivots to hide misalignment.
The Android input path now maps the left virtual stick to steering and the
right stick vertically to accelerator/brake. This default touch interface and
the C++ Unreal adapter are not yet cooked or tested on Android.
