# OROM Panj preview · Unreal Engine 5.9

This is the separate Unreal Android evaluation project. The playable Godot Code33 stays on `main`. This scaffold has no Unreal level or playable APK yet.

## Use the exact source assets

From the repository root:

```bash
python3 unreal/stage_slice.py /tmp/orom-panj-unreal-assets
```

Open `OROMPanjPreview.uproject` in Unreal 5.9, create a level, import the near bazaar GLB with Interchange, and retain the far GLB as the LOD candidate. `panj_approach.json` contains the last 80 m of the existing route in centimeters, rebased to the end of the route. It is placement data, not a collision mesh. Keep the attribution manifest with the imported assets.

Start with Mobile Forward without desktop Lumen. Build the original road crossing, collisions, one drivable vehicle and pedestrian movement first. Per-engine systems still need to be implemented, not imported: traffic, taxis, residents, physics, touch HUD, saves, phone and multiplayer. No licenses are changed by this branch.

Run the same scene on the Galaxy A35 5G, at full native resolution, for at least 10 minutes. Compare image quality, stable frame time/FPS, heat and memory with Godot; the port is not a replacement until it passes. The staging script is checked independently; Unreal Editor import, Android build and device performance are not yet verified.
