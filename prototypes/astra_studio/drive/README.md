## Native captures

Run from the repository root after building `out/Astra.glb`. These Linux scripts use Python 3, Godot, FFmpeg with libx264 and a display. Select the LR-127 reference binary with `GODOT=/absolute/path/to/Godot_v4.6.3-stable_linux.x86_64`. For software rendering without a desktop, prefix each command with `xvfb-run -a`.

```sh
prototypes/astra_studio/drive/record.sh
prototypes/astra_studio/drive/village.sh
```

- `out/drive.mp4` and `out/drive.csv` record the detached LR-127 Jolt test yard. The original controls receive E, W, A and Space. E uses the native clearance and virtual driver's seat checks. The door and camera path are scripted for the recording. There is no animated human in this test. The camera switches to the front left corner for hard braking.
- The script runs 660 ticks at 60 Hz twice. It compares the CSV byte for byte across the original scene and the same scene with the new visual. The capture checks all four wheel centers against the native hubs to within 0.5 mm. Positive travel means upward relative to the nominal hub position. After the first camera warm-up frame, video samples every fourth tick, so its 15 fps playback does not measure hardware performance.
- All 24 native bodies retain their original state and collision shapes. The filmed pass hides the original models and mounts the new Astra on the first body. No shifts or engine states are forced. During hard braking on this route the engine briefly stalls and then restarts in the yard simulation.
- `out/village.png` uses the existing Sarband settlement, terrain generator, surfaces and lighting texture in an isolated Godot scene. It stages an unoccupied Astra near the teahouse. Traffic and residents are omitted. Neither script starts the main game or touches its saves.

## Interactive test

Run `drive/play.sh` from the studio directory for the three Astra rows alone. Pass `--headless --fixed-fps 60` for a keyboard replay that switches the camera and lights, cycles the wet mode and front left door, then enters, accelerates, brakes and exits each car. This stages only temporary files. The studio viewer is also usable on its own with no yard, editor import or network.

## Entry clip

`python3 drive/actor.py` builds the licensed player model in `out/actor` from the same player and decoder as the project and the separately pinned male motion library. Run `godot --headless --path viewer --script "$PWD/drive/check_entry.gd"` to test the pelvis and head tracks across the full sequence before recording. Run `godot --path viewer --resolution 960x540 -- --entry` and then

```sh
ffmpeg -framerate 18 -i out/godot/entry/%04d.png -c:v libx264 -crf 17 -pix_fmt yuv420p -movflags +faststart out/entry.mp4
```
