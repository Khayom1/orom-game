# Code33 + BMW: native Mobile rendering improvements

Base `c065507318f226c7d6c14c6df5fcda8fe3c067e3`. This lane does not
switch Android to Forward+, use a lower resolution, delete world content,
replace the BMW or alter its physics, traffic, saves or network authority.
The existing explicit Ultra quality flag owns the improved runtime setup.

## Visible fidelity

- Ultra alone gets a native 4096-pixel directional shadow atlas with
  32-bit shadow depth, medium soft filtering and blended four cascade
  boundaries. The authored split distances and 80 m range are unchanged.
  Increasing the atlas improves texel coverage; blending reduces visible
  cascade seams. Allocation is a deliberate quality choice, not an FPS
  guarantee; normal global project settings are restored at retirement.
- The 2340×1080 target retains exactly 2340×1080 rendering, 4× MSAA,
  existing 16× anisotropic filtering and mesh LOD choices. The existing
  large-window hardware allocation guard is preserved; when its sample
  ceiling is zero this lane adds native-pixel SMAA rather than reducing
  image size. No new quality degradation based on frame time. Native
  debanding in Ultra helps subtle sky/body gradients, with no resolution
  change. Engine roughness limiting remains explicitly enabled.
- The actual authored sky now supplies a 256×256 Ultra radiance cubemap
  instead of 128×128, with 32 GGX importance samples on Mobile instead of
  the default 16. Slowly animated sky uses Godot's incremental mode,
  retaining the quality algorithm but distributing its seven roughness
  layers across frames. Saturated landscape-mask calculations in the
  cubemap skip a texture lookup only where the old result was exactly
  constant.
- Actual native one-shot local ReflectionProbes capture nearby scenery,
  sunlight and authored fixture lights in the Yozgand population hub and
  the marked Panj parking/public realm. Captures are box-projected;
  shadows are enabled. Moving vehicles, humanoids, the player, phone,
  particles and skinned meshes are excluded from the capture mask; they
  can still receive reflections through their ordinary visible layer.
  One probe is resident at any time. A bounded static-geometry traversal
  starts before close approach; a four-slot 256px atlas is sufficient.
  No every-frame capture; live sky covers clock interpolation and open
  country. Refresh only on a new stable light period or stabilized wet
  and dry weather (hysteresis). Leaving the area retires only the
  reflection cache; the original scene/physics and visibility layers
  remain. These are local environment reflections; they do not implement
  live SSR of traffic, mirrors, or RT global illumination.

## Exact CPU work reduction

Per-frame native frustum construction is shared between district fleet,
civic near-detail envelopes and regional/local traffic. Each snapshot
uses a camera instance ID, effective camera transform and projection;
both render/physics frame numbers invalidate it. Main and independent
phone lenses remain separate. No admission, LOD envelope, simulation,
object or geometry was removed. Native test: 1440 direct-style query calls
used 25 distinct native builds and 1415 exact reuses in one controlled
frame. This is a call-count test, not a whole-game timing benchmark.

## Renderer and verification

Official Godot 4.6 documentation:
- https://docs.godotengine.org/en/4.6/tutorials/rendering/renderers.html
- https://docs.godotengine.org/en/4.6/classes/class_sky.html
- https://docs.godotengine.org/en/4.6/classes/class_reflectionprobe.html
- https://docs.godotengine.org/en/4.6/classes/class_projectsettings.html
- https://docs.godotengine.org/en/4.6/classes/class_directionallight3d.html

Mobile supports the chosen features; Forward+ SSR/TAA/SSIL/SDFGI are not
enabled because those cannot be assumed to work on the target renderer.
The user requires native pixels; no temporal upscale or screen-scale
adjustment is used.

Reproduce with a fresh user profile:
```
godot --headless --path . --script res://qa/panj_ultra_mobile_render_policy.gd
godot --headless --fixed-fps 60 --path . --script res://qa/panj_ultra_render_stock.gd -- --android-safe-profile
```
The bounded policy fixture passes 22/22 on the exact pinned official Godot
4.6.3 runtime; actual stock world mount and return-to-title test (9/9, including probe retirement and global quality release) uses prepared
4.8 import resources including the Code33 BMW. On the current checkout
the original generated human/audio assets and native WebRTC extension
are still missing, and the full scene emitted an ObjectDB-at-exit warning. The isolated bank and policy explicitly passed their disposal checks; this is not a leak-free full-game assertion. No visual image comparison, real GPU shadow/probe
capture validation, Android APK/battery/thermal/FPS or whole-world
graphical rating is claimed. Rendering costs of increased shadow/radiance
quality must be verified on the actual Galaxy A35 before publishing a
30+ FPS claim.
