# Code33 paved road detail lane

Base: `f3bbb5aa4d268d22039e072ed7d2a973a8efb625` (main). Isolated source branch: `jarvis/panj-visual-roads-code33`.

Actual runtime changes are restricted to the existing mapped street, inter-town corridor, civic approach and tarmac shader/material bindings. The geometry generation paths and collision geometry are not edited. Asphalt repair boundaries, lane paint chips, mineral shoulder relief, calibrated 3 m photographic normal/roughness samples and world-space anisotropic filtering provide new close detail. Existing path/rain/retroreflection masks remain. No render-resolution change in this lane.

Sources: `assets/yozgand_real/materials/road_photo_sources.json` lists pinned CC0 2K maps. Both packed textures preserve 2048x2048 and lossless measured luminance/XY data; scalar gravel roughness quantization differs by at most 2/255. The resource-only Android export lists both packs and the shared shader include.

## Verified

Native Godot 4.8 stable (headless, actual `yozgand_real.tscn`, `qa/panj_pavement_photo_test.gd`):
```
PANJ_PAVEMENT_PHOTO 39/39 route_m=7198.46263289452 street_triangles=10333 texture_size=(2048.0, 2048.0) texture_formats=22/5
```
The existing `qa/panj_arrival_test.gd` also passed `PANJ_TRANSFORMED_DESTINATION 61/61 buildings=6`.

This checks actual texture bindings and sharing at mapped streets, corridor, Panj arrival, and civic tarmac; original one-surface road batch, route distance, fifteen native road-support rays and six civic landmarks. The environment lacks the unrelated Linux WebRTC extension, so multiplayer was not tested.

Asphalt BPTC and ASTC import completed successfully at full 2K with mip chains (each generated .ctex 5.4 MiB). The final gravel pack was loaded at full 2K for the exact headless test through the lossless import path, since a bounded high-quality ASTC import timed out while the CPU was occupied. Published import metadata requests full-resolution high-quality ASTC/BPTC for both maps; final gravel ASTC output, real rendering and frame time on Galaxy A35 remain unverified. Headless material and physics checks do not establish visual quality or FPS.
