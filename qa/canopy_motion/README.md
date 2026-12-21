# Ёзғанд • moving crowns, fixed trunks

The existing near poplar, willow and fruit-tree meshes now bend in a local breeze. Only crowns flex; each authored trunk, contact capsule, planted transform, atlas, tree count and distant LOD remain in place. The new shader uses the existing vertex height and planted position, so rotated or separately scaled trees share weather without swaying in lockstep. No foliage skeletons, state packets, colliders, per-tree scripts, geometry, second draw pass or textures were added. There is GPU vertex work for near crowns; unchanged draw counts are not a handset frame-time measurement.

- High: smooth fade to static by 50 m; Ultra: 72 m. Sustained mobile pressure reduces reach to 34 m, then restores the original static leaf material if pressure persists. Recovery is reversible. No resolution change, mesh removal or setting is saved by this feature.
- Existing district weather adjusts wind direction/strength. In Friends it reads the existing local representation of the shared weather clock; no networking or player authority changes. This is not a new two-device test.
- The contact geometry tops for the three species are 3.232 / 2.176 / 1.440 m in authored mesh space. Max world-space tip limits 7.9 / 9.3 / 5.4 cm; normal dry air is weaker. Illustration of motion, not a botanical survey.

## Checks

The headless native fixture passed 218/218 checks. On GLES and Mobile Vulkan (both desktop llvmpipe), 294/294 checks passed on each with 12 matched pictures, 3 visible draws and 944 visible primitives each. Zero-wind stock/revised maximum pixel channel difference: 1/255 on both backends. At 98 m every wind phase matched its calm control; pressure restored the original frame exactly. The headless native fixture exercises real cell material selection, fixed contact transforms/geometry, tiers, existing atlas sharing, unchanged vertices and no new surface. A separate stock title → High → Solo probe on the 3ff Android-shaped game pack plus the patch exercises actual original world/region, rain and mobile guard transitions. Its 940 core and 667 mapped placements include shrubs and sedges; only the three woody species animate. The headless viewport is not visual evidence. Full-game numerical result: `evidence/stock-3ff.json`.

`native.gd` also renders an **isolated fixture of the game's actual three trees**, at 640×360 scale 1, for deterministic phase comparisons. It does not show a village gameplay view. The lower image region contains real trunk pixels, not merely empty sky. The proof clock is disabled in gameplay. `compare.py` tests static appearance, stable lower trunk region, near motion, distant freeze and exact original pressure fallback; numerical records are under `evidence/`. Input and output size are fixed, independent of elapsed test time.

From a locally imported project root:

```sh
godot --headless --path . --script qa/canopy_motion/native.gd
mkdir -p /tmp/orom-canopy-gles /tmp/orom-canopy-vulkan
OROM_CANOPY_OUT=/tmp/orom-canopy-gles godot --path . --rendering-method gl_compatibility --fixed-fps 60 --script qa/canopy_motion/native.gd
OROM_CANOPY_OUT=/tmp/orom-canopy-vulkan godot --path . --rendering-method mobile --fixed-fps 60 --script qa/canopy_motion/native.gd
python qa/canopy_motion/compare.py /tmp/orom-canopy-gles
python qa/canopy_motion/compare.py /tmp/orom-canopy-vulkan
# Fresh saves only:
XDG_DATA_HOME=/tmp/orom-canopy-fresh godot --headless --path . --script qa/canopy_motion/stock.gd -- --android-safe-profile
```

Do not use desktop software results as an Android device FPS, temperature or commercial-game parity claim.
