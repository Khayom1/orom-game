# Verify OROM Panj on a physical Galaxy A35 5G

**Acceptance target, not a measured result:** one high-quality mobile profile at
2340×1080 landscape, no dynamic resolution, more than 30 FPS average and at least
30 FPS in each sampled five-second window. A 120 Hz panel is not a 120 FPS result.

| Drawn FPS | Time per frame |
|---:|---:|
| 30 | 33.33 ms |
| 45 | 22.22 ms |
| 60 | 16.67 ms |
| 120 | 8.33 ms |

2340×1080 = 2,527,200 pixels. At 30 FPS this means 75,816,000 pixel positions
per second **before** additional overdraw, shadow passes or postprocessing.
A single 32-bit target written once is about 0.303 GB/s of pixel data before
tiling/compression, depth, reads and other targets; it is not GPU bandwidth or
a prediction of frame rate. The engineering goal is about 28–30 ms at p95
with headroom for heat and streaming. Game, render and GPU work are pipelined;
use wall frame time to accept a result and measure the slow stage separately.

## Collect real data

1. Build a development APK with Unreal 5.9 and install it on the 8 GB
   Galaxy A35, physically disconnected from its charger during the test.
   Verify Android Vulkan Mobile Forward, with no forced fixed rate for this benchmark.
   Let shader/PSO warm-up settle. Check actual swapchain and the active game scene
   render extent using a GPU frame capture; confirm stable scale throughout the run.
   Do not substitute display mode, screenshot size, or editor preview.
2. Run the same continuous market → approach → market loop. Warm up for at
   least 3 minutes before recording, then collect 15 minutes of frame durations.
   Include a repeat pass after the device warms. Do not discard slow frames.
   Use the Unreal development console's CSV profiler (`csvprofile start` /
   `csvprofile stop`) and CPU/GPU stage evidence from Unreal Insights if supported.
   If CSV has no suitable wall-clock frame duration, collect Android frame
   presentation timing instead; provide one positive millisecond sample per frame.
   Do not substitute average FPS, draw count, editor timing, or GPU-only time.
3. Record Android framework thermal status (0–6) at least once a minute, using
   Android's thermal API or `adb shell dumpsys thermalservice`. Record any crash
   and the scenes visited. Inspect shader/streaming stalls and frame presentation
   separately with Android Perfetto if frame times or scheduling look uneven.
4. Fill a fresh evidence JSON manually from that run. The schema below is an
   **example only, not device telemetry**. Use `scene_min_px` and `scene_max_px`
   as the observed extrema of landscape scene resolution across the run.

```json
{
  "model": "SM-A356E",
  "source": "physical_device",
  "rhi": "Vulkan",
  "shading_path": "MobileForward",
  "mode": "single_high",
  "screen_percentage": 100,
  "dynamic_resolution": false,
  "surface_px": [2340, 1080],
  "scene_min_px": [2340, 1080],
  "scene_max_px": [2340, 1080],
  "warmup_seconds": 180,
  "android_thermal_status": [],
  "crashes": 0,
  "scenes": ["panj_market", "panj_approach", "return_to_market"]
}
```

```bash
python3 unreal/qa/a35_gate.py /path/to/run.csv /path/to/evidence.json
python3 -m unittest discover -s unreal/qa
```

Exit 0 = passed the collected-data gate, 1 = one or more acceptance checks
failed, 2 = unusable trace. Evidence needs human review. The script cannot
authenticate a device or assess realism. Only the tests of the checker ran
before the first Android build.

## Optimize without removing visible detail

First changes keep all authored meshes/materials and their native resolution:
road, flat civic ground and the decorative fascia do not cast shadows; they
still receive shadowing. Market awnings and buildings keep shadows. The light
probe doesn't recapture every frame. Compare each optimization at the same
camera, time and resolution. If CPU-bound, group repeated static materials
into tight spatial instance clusters and schedule streaming work; if GPU-bound,
reduce hidden pixel work and extra shadow passes. Stream ahead off-camera and
validate a fast turn for visible pop-in. Avoid a large all-world merged mesh,
an unproven scene-resolution change or a graphics downgrade to hide bad timing.

References: [Samsung Galaxy A35](https://www.samsung.com/in/smartphones/galaxy-a/galaxy-a35-5g-awesome-iceblue-128gb-sm-a356elbjins/),
[Samsung Exynos 1380](https://semiconductor.samsung.com/processor/mobile-processor/exynos-1380/),
[Epic mobile frame pacing](https://dev.epicgames.com/documentation/en-us/unreal-engine/frame-pacing-for-mobile-devices-in-unreal-engine),
[Epic platform-native profiling](https://dev.epicgames.com/documentation/unreal-engine/profile-android-projects-with-platformnative-tools).

## Hardware baseline and Delta Force reference

Samsung Galaxy A35 5G: Exynos 1380 (5 nm), 4× Cortex-A78 up to 2.4 GHz and 4×
Cortex-A55 up to 2.0 GHz, Arm Mali-G68 five cores up to 950 MHz, 8 GB system RAM
and 128 GB storage in the specified SKU. The 6.6-inch AMOLED has a 2340×1080
panel at up to 120 Hz; the battery is typically 5000 mAh with up to 25 W charging.
No dedicated VRAM capacity or sustained GPU clock is assumed. Measure thermal
performance, not nominal specifications or storage size.

The [Delta Force developer talk at GDC](https://www.gdcvault.com/play/1035606)
goes through terrain clipmaps/material layers and platform-specific optimization.
The associated [developer slides](https://media.gdcvault.com/gdc2025/Slides/Jiao_Hang_Delta%2BForce%2BPerformant.pdf#page=60)
identify Unreal 4.24; that does not make an engine downgrade a speed fix.
Installed size can include many locations, modes, and assets that aren't loaded
in one frame. The owner's 45/30 FPS observations are not engine profiler data
and do not establish Delta Force's internal resolution on this phone.
The exact runtime configuration and ratios are separate from the device specs.
