# Android startup recovery (0.5.1)

- Keep the existing Vulkan renderer, gameplay assets, collisions, lighting, and LAN protocol. Android starts on Balanced by default and caps 3D resolution to the chosen mobile profile. Android never allocates 4× MSAA for this full-screen district viewport, even on the High graphics preset.
- Keep the loading view responsive while reading the scene and constructing the district in steps. Do not draw the 3D world or expose gameplay controls before it is ready.
- Keep a local startup-stage marker until the world has run for at least 30 update frames and 3 seconds. If the prior start was interrupted, the next launch displays the stage and starts on the Light profile. The marker contains only a stage name and is not sent anywhere.
- The package ID and signing certificate match the previous test APK. Install the update over it rather than deleting app data. Use the same build on both players' devices for LAN testing.

Validation on Linux includes the actual title touchscreen paths for fresh host, solo, and repeated host, plus deterministic world parity with the archive path. Linux software Vulkan and headless tests cannot establish frame rate, temperature, or Android crash resolution on physical Mali hardware.
