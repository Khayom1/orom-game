# Weather-only fog continuity

## State of this checkpoint

This isolated candidate is based on exact c670d0ac1ce588bbc58f3b82781f8aa2d5dd8158.
Only game/atmosphere.gd and shaders/lake_sky.gdshaderinc change at runtime.
The frozen Night02 and cabin worktrees remain untouched.

The corrected coverage replay at source `9ffeb95602aae2f1c7955e7d3988921a103b992d`
completed 47 native and 131 actual Mobile checks with clean exits, unchanged
source/prepared inputs/engine, and all 34 original PNGs. Its outer verifier still
rejected the signed material IDs; that original failed receipt is preserved.
This checkpoint corrects only that integer-validation mistake and adds 13
adversarial cases. It does not run the engine again or replace the original
receipt. A separately identified supplemental verification may use those same
unchanged bytes after binding both the old native source and new verifier.

All 84 focused Python tests and eight exact-reference/scope guards pass. Python
image fixtures test the verifier, not renderer performance. The previous failed
attempts remain documented below. Artistic inspection, combined Night/fog
integration, Android and physical-device performance remain separate gates;
there is no A35 or final-package claim from this isolated candidate.

## Why the correction is needed

The original Terrain fog-village pair shows strongly fogged real hills against
a much clearer background mountain atlas. Both images have the issue; it is not
attributed to Terrain's new texture projection.

The recorded view uses hour 14.65, fog 0.37, rain 0, cloud 0.80104076596914,
FOV 65, far 850 m, eye (-250, Rural.height(-250,760)+1.62,760), and target
(-250,44,945). Environment density 0.02699 retains about 6.73% contrast at 100 m
and 0.0304% at 300 m in pinned Godot Mobile. The old shared shader retains
roughly 63–83% on those low background rays.

Original before PNG SHA-256:
8092f106aca8c702453a348801c4d6c3eae98f21e078f853e4a6c8e2d226da74.
Original after PNG SHA-256:
c34cc63d584493a73a5a033c98bce608a5f6f0d81092168ebcf7a1542fbe7a31.
Both files are preserved with the Terrain evidence, outside this source tree.

## Narrow change and optical limit

Atmosphere uses its existing mist*0.071 and rain*0.012 extinction coefficients.
It supplies the engine-linear fog color times energy and weather-only opacity
at an explicit **1,200 m effective optical path** to the two existing materials.
The shared include applies it at its existing final weather return.

Geometry density, exposure/light, the actual water shader, all star/dither
helpers and derivative-safe prepared reflection calls remain byte-identical.
Engine sky fog stays zero so the same weather is not applied twice. Clear
mist=rain=0 contributes exactly zero additional opacity. No visibility mask,
panorama removal, geometry fog reduction or new texture is introduced.

The atlas has angular coverage without surveyed depth. The 1,200 m value is an
explicit authored approximation beyond the tested 850 m view. Its existing
clear-air depth remains authored in its palette. This uniform exponential model
does not simulate a finite valley-fog ceiling with clear peaks above it.

No new product draw, geometry, light, viewport or update callback is added.
The CPU adds one exponential/color conversion and two uniform writes in the
existing call; the shader replaces its old smoothstep/mist blend with one mix.
That resource scope is **not** a measured speedup or zero driver cost.

The water-to-eye term still has its original color/coefficient and its 95–205 m
transition. Its actual near/blend/far pixels must be reviewed. A visible seam
rejects acceptance; coherence is not assumed from the shared helper alone.

## Exact source and prepared gates

Four original files are copied byte-for-byte in qa/fixtures/weather_fog_c670:
Atmosphere, shared include, panorama and water. source.json records their actual
c670 Git blobs and SHA-256 hashes. Only the include URI is redirected in shader
memory; an approximate previous lighting function is never reconstructed.

- qa/weather_fog_quality_test.gd compares the actual old/new Atmosphere state
  for day, dusk, night, fog and rain at both coast and village. Original geometry
  fog/light/exposure/material inputs, clear zero, monotonic weather, disabled fog
  and scene-child allocation are guarded. Marker: OROM_WEATHER_FOG_NATIVE_OK.
- qa/weather_fog_quality_capture.gd uses the full real main scene. It finishes
  actual streaming/decor, then discloses frozen simulation, staged camera/time,
  hidden observer-player/HUD, and unchanged production world meshes. Ten pairs
  cover the recorded fog village plus turn, clear day/dusk/night, actual rain
  with zero mist, shore reflection and the actual water continuation.
- Each real photo requires at least 24 actual draws plus 12 identical-tail
  draws, retaining all hashes/intervals. Clear pairs must be pixel-identical.
  Draw/primitive/resource state is recorded; original full-resolution images
  and actual water rays remain required for independent visual acceptance.
- qa/weather_fog_quality_calibration.gd creates a separate synthetic 512×256
  own-world view with linear tonemapping/exposure1 and no sky radiance resource.
  Unshaded colors are rendered at true 25/100/300 m centre distances with and
  without Environment fog. Nine pixels retain their actual ray-to-plane
  distances, avoiding a false uniform-patch assumption on a perspective plane.
  Additional cards use the verbatim helper for clear reference/candidate/return,
  weak-to-dense mist and rain.
- tools/test_weather_fog_quality.py checks original PNG bytes against independent
  exponential/color arithmetic. It does not treat the application's weather_haze
  value as expected evidence. The predeclared precision allowance is one full
  Mobile scene-linear 10-bit storage quantum plus PNG half-bin rounding.
  Near-zero contrast is explicitly below the 8-bit observation floor.

Source, raw assets, imported resources and official binary are fingerprinted
before/after actual stages. Failed and interrupted attempts retain logs, partial
progress and original images. Artistic acceptance stays null until review.

## Commands and preparation

No engine may start before the lead grants an exclusive slot. The separately
validated cabin and Night observations do not grant this candidate a slot.

Static, no engine:

    python3 -m unittest tests.test_weather_fog_quality -v
    python3 tools/test_weather_fog_quality.py --stage static --attempt static-review

After a grant and verified read-only prepared-input links:

    VK_ICD_FILENAMES=/path/to/verified/lvp-private.json python3 tools/test_weather_fog_quality.py --stage all --attempt mobile01 --godot /path/to/official/Godot_v4.6.3-stable_linux.x86_64 --local-render

Official Linux member SHA-256:
f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3.

The controller records full argv, actual adapter, source/input/binary identity
and raw process logs. It uses no fixed-fps/MovieMaker mode. Native execution is
bounded to 60 s, actual render to 600 s, with a 540 s internal observation limit.
These are attempt bounds, not performance targets or hard per-frame promises.

Each attempt writes under build/weather-fog/<attempt>/ and refuses reuse.
Static/native/render stage markers are distinct. OROM_WEATHER_FOG_QUALITY_OK
requires the combined native/render/independent-PNG stage; even that does not
replace actual artistic/water-seam review or claim physical Galaxy A35 FPS.

Borrow only verified unchanged raw/imported inputs from the frozen c670 donor.
Keep shader cache and UID/editor metadata private; do not run an editor/importer
against borrowed links. No prepared cache is part of this source checkpoint.
There is no new external asset, license, API, permission, paid service or APK.

## Narrow composition with the existing night regressions

The original star and debanding guards retain their immutable source16 and97e6
fixtures, all helper comparisons, derivative-safe reflection checks and the one
legal panorama pixel-argument change. The weather follow-up is an explicit
exception with no general uniform/function bypass.

`normalize_authorized_weather` in tools/night_sky_quality_probe.py accepts the
exact authorized weather include SHA-256
50fea1d714e28db26fbfda02896e3aa24ad3e105a55fd49280bf1cdaafabd422.
It reverses exactly one zero-default uniform block and one final return line,
then requires the **entire** resulting include to match c670 SHA-256
28c6ce09eef6c934b888df9a6ad7e5668dcc112f295873d889e0b0960901055c.
The deband guard calls the same function. All raw reflection/derivative/caller
checks still inspect the actual shader. An unrelated byte, extra uniform,
partial patch, changed default, duplicate return or changed moon/cloud/star
helper fails; a future deliberate change needs a new explicitly reviewed hash.

This normalization does not approve optics. The independent fog verifier also
requires the five known clear day/dusk/night/shore/water-continuation stages,
their actual zero fog/rain inputs, original full1280×720 PNG equality, and
identical original optical/camera settings. A native summary flag cannot rename
a changed clear frame into a weather case. Calibration and adverse-weather
views remain separately required.

Observed static validation after this composition: all56 focused Python tests
passed (retained12 star +9 deband +10 strict composition +25 fog evidence tests),
and the8 exact weather-source scope guards passed. One rejected unit-fixture
attempt is preserved: its proposed mutation used an obsolete color literal and
therefore changed no source; the fixture now alters the actual accepted star
tint. These are **static and synthetic rejection checks**, not native shader
compilation, actual clear-frame proof, device performance or accepted fog art.
The two production weather files and all immutable reference files remain
byte-identical to the c496 candidate during this compatibility follow-up.

Reproduce the static composition checks without an engine:

    python3 -m unittest tests.test_night_sky_quality_static tests.test_night_sky_quality_deband tests.test_night_weather_compatibility tests.test_weather_fog_quality -v

## Actual night-render comparison after weather integration

The two existing night observers also need the same optical treatment on both
sides of their comparison. Their accepted c670 `cloud-night` view at hour44.1
records geometry density0.00960948783904314, against clear0.0018. This is rain
about0.65079 with zero mist. The new1200m weather opacity is about0.999915,
while the old include's final mist mix has zero weight. Comparing those two
different weather paths would attribute the fog change to star/dither behavior.
The original parameter-copy lists also omitted the new weather uniform.

`qa/night_weather_composition.gd` now validates the complete raw reference and
current include hashes before preparing a shader. For the exact weather
candidate only, it inserts the exact authorized uniform block and final mix
into the immutable reference **in memory**, at the existing include site.
Reversing those two changes must reproduce every original byte. The completed
composed include must also match its independently predeclared full digest:

| Immutable reference | Raw SHA-256 | Composed SHA-256 |
|---|---|---|
| source16 | 1fa4396bbf7d20f185cdc663c5e8a7f09539c767d4abac2aadf3e39cff7c91c3 | 95b1ab7ec7b3fd1c045b7060bcf1d8f69fae30e0de6d16dbe5e7bf8ab68c07e5 |
| accepted97e6 stars | 1756a035b5ec122578e7ca1a5506cd6f3f2358252c90761f36ee3219ac138ddc | b1f79e5831a5b829f03283752764290bdb01aadde4bcae96631a80732019bf01 |

The raw files, their required original identities, both actual panorama callers
and every original image/resource assertion remain unchanged. The two observers
record the real common weather Vector4, restore it after every shader switch on
both sky and water, and assert the before/after values are identical. A missing,
nonfinite, differently typed, mismatched or changed common value fails. Clear
weather is not forced into the cloudy case, and no pixel tolerance is widened.
Their reports identify both raw and composed source hashes and explicitly scope
the comparison to night behavior under the same separately validated weather.

The standalone `qa/night_weather_composition_test.gd` is prepared for a bounded
native run. It tests both exact references, altered/missing/duplicate source
components, changed defaults, altered star code, double composition, missing
or duplicated include sites, post-validation mutations, real ShaderMaterial
switch/restoration, clear return and invalid optical inputs. Marker:
`OROM_NIGHT_WEATHER_COMPOSITION_OK`; report:
`build/night-weather-composition.json`. This gate is **not yet executed** at
this source checkpoint. Its future native result will not replace either night
render or the independent ten weather pairs/fourteen calibration images.

All59 static Python tests pass. The three added checks bind both exact composed
digests, retain every original night assertion verbatim, and bind both render
observers to the shared restore/parity contract. The actual native/image
comparison remains pending. Production weather code and the independent weather
capture/calibration/controller are unchanged by this QA composition follow-up.

The local prepared view was linked only after checking every file against the
completed c670 native-render receipt:1,218 raw/imported/metadata entries,
368,281,771 logical bytes. Only23,271 bytes of UID/class metadata were privately
copied. No editor/importer was launched and no donor file was written. The
external preparation receipt is not part of the source artifact; every actual
weather attempt independently fingerprints its resolved inputs again.

## Primary sources

- https://docs.godotengine.org/en/4.6/classes/class_environment.html
- https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/shaders/forward_mobile/scene_forward_mobile.glsl
- https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/shaders/environment/sky.glsl
- https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/environment/sky.cpp

A blanket fog_sky_affect=1 is deliberately not used: it would also obscure clear
sky and would miss the manually rendered water reflection.

## First actual native and Mobile attempts — rejected coverage retained

The exact in-memory night composition completed 42 native checks on official
Godot 4.6.3, exit 0 with unchanged source and inputs. The first weather attempt
then failed before rendering because one QA local inferred its type through a
Variant. An explicit `int` annotation was the sole correction; that failed log
and source were retained. The corrected weather native gate passed 47 checks.

The complete second Mobile attempt ran from 17:00:56.958438 to
17:03:59.670130 UTC on 15 December 2026, producing all 20 original scene PNGs
and all 14 calibration PNGs. It completed 119 of 131 native checks, then exited
1. Ten failures were the old assumption that adding a material uniform could
not change total buffer allocation; two were real deficiencies of the staged
water coverage camera. Source, prepared inputs, engine and renderer identity
remained unchanged. There were no Godot script/runtime errors or leaked
resources. **This attempt remains rejected.** No saved result has been changed
to a pass.

A separate audit using the original, unchanged verifier against those original
PNG bytes passed all 15 independent calibration assertions and all five clear
full-resolution parity assertions. This is supplemental optical evidence, not
replacement of the rejected native result or artistic acceptance. The observed
village fog no longer leaves crisp distant mountains behind opaque near hills.
The shore reflection changes consistently with that background. The existing
water-to-eye `lake_horizon() * 0.79` tint still differs from the dense-fog target;
the corrected observer must expose the real distance transition before a final
water-seam judgment. No water shader or geometry is changed by this follow-up.

### Exact uniform allocation, not a tolerance

Godot 4.6.3's shader compiler aligns a `vec4` at 16 bytes and rounds each material
UBO to 16 bytes. Samplers are separate bindings. The original sky declarations
occupy 44 bytes rounded to 48; the weather `vec4` begins at offset 48, ending at
64. Water's original `rain` scalar used offset 44, followed by eight `vec4`
impulses at offset 48. After the new weather vector, `rain` begins at 64 and
those impulses at 80. Its two final scalar clocks then round to 224 bytes.

| Material | Reference UBO | Candidate UBO | Exact increase |
|---|---:|---:|---:|
| Panorama | 48 B | 64 B | 16 B |
| Water | 192 B | 224 B | 32 B |
| Both existing materials | 240 B | 288 B | 48 B |

Every one of the ten actual pairs measured exactly that 48-byte increase, with
unchanged texture bytes, draw calls and primitive counts. The revised QA binds
the complete old/current shader hashes, declaration order and every reconstructed
uniform offset to the official compiler rules. It requires exactly 48 bytes,
the same two distinct material objects, and unchanged textures/draws/primitives.
There is no allocation allowance for unrelated changes. New negative fixtures
reject 47 and 49 bytes, extra/reordered uniforms, unsupported layouts, changed
material identity, altered claimed budget, and texture/draw/primitive drift.

Primary implementation sources:

- https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/shader_compiler.cpp
- https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/shader_language.cpp
- https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/storage_rd/material_storage.cpp

### Legal along-lake coverage camera

The rejected continuation view looked south from z=-15 through the production
world wall at z=-24. The unchanged physics witness correctly rejected rays
crossing that wall, leaving no samples in the required 95–205 m transition.
The replacement stages the observer at `(-112, 4.5, -16)`, looking at
`(110, 0, -16)` along the lake. It retains the 65-degree FOV, original pixel
grid, more-than-100 sample requirement, both transition intervals, far samples,
and the same mask-1 collision raycast. The original shore camera remains intact.

A source-only projection calculation, using the engine's perspective equations
and exact legacy shore formula, predicts 2,171 conservatively retained rays:
2,159 near, 7 at 95–150 m, 3 at 150–205 m, and 2 beyond 205 m. The two far rays
reach 222.1346 m at x=110, z=-22.2871 and z=-9.71295, inside the physical world
boundary. The disclosed 4.5 m observer height lets the unchanged four-pixel row
grid resolve both narrow angular distance bands. This analytical check cannot
replace a real collision query, actual rendered pixels or wave-depth inspection.
The full original 131-check, ten-pair, fourteen-calibration replay is still
required and has not yet been run for this correction.

All 71 focused Python tests now pass, including rejection of extra sampler
uniforms outside the UBO. Neither production weather file, either
actual shader caller, nor any immutable reference changed during this QA repair.

## Completed coverage replay and signed material identity correction

The frozen corrected replay began at 17:33:57.458746 UTC and ended at
17:36:57.546468 UTC on 15 December 2026. Native execution completed 47/47 checks
in 0.417 seconds; actual X11 Mobile/Vulkan rendering completed 131/131 checks
in 177.124 seconds, within the unchanged 60/600-second controller bounds.
Both processes exited zero without script/runtime/resource-leak errors. All
20 scene PNGs and 14 calibration PNGs were saved. The along-lake witness now
observes 2,180 unoccluded physical water rays in each of its clear/fog views:
2,167 below 95 m, seven at 95–150 m, three at 150–205 m and three at or beyond
205 m. No collision mask, interval or minimum-count guard was relaxed.

The outer controller nevertheless exited 1 because its Python-only identity
check required every material ID to be positive. All ten pairs actually contain
the exact same two distinct JSON integers, before and after:

```text
-9223371965283170773
-9223371964779854295
```

Official Godot 4.6.3 `ObjectID` stores the RefCounted flag in bit 63 and explicitly
converts its unsigned representation to Variant's signed 64-bit integer.
`JSON::_stringify` writes an INT using the integer formatter, independently of
its FLOAT branch. These recorded IDs therefore have the expected sign and full
integer precision. The original positive-only condition was wrong. Treating
the IDs as floats would introduce a different precision/equality bug.

The corrected contract checks **both** recorded arrays: exactly two distinct,
nonzero Python `int` values in `[-2^63, 2^63-1]`, with the original ordered pair
exactly equal before and after. Booleans, all floating-point representations,
fractional/nonfinite/rounded values, strings, missing/extra fields, duplicates,
out-of-range values and changed/reordered identities fail. Exact 48-byte UBO
accounting and all texture/draw/primitive guards remain unchanged.

The primary-source record in `qa/fixtures/weather_fog_object_identity.json`
binds the following actual official Git blobs and file bytes. Both blob hashes
were independently recomputed from the retrieved bytes and matched the
provider's `4.6.3-stable` directory metadata:

| Source | Git blob SHA-1 | SHA-256 |
|---|---|---|
| `core/object/object_id.h` | `97d75d8aeebff2b3306483419ac2f8913c581fcc` | `ef39c28e4f36d3f9f0362e7751eb1a34321f52946eb3faf8290dd16c426a6167` |
| `core/io/json.cpp` | `857695e2b95441bf2196e38a40629aeaad554cce` | `f289c8f930db2a7f5cbde413a151497ba4540b0d6214bc91ff42873066e08b36` |

- https://github.com/godotengine/godot/blob/4.6.3-stable/core/object/object_id.h
- https://github.com/godotengine/godot/blob/4.6.3-stable/core/io/json.cpp

The immutable original outer receipt has SHA-256
`3d39f02b101fa966521440db21fe07dba04de615462992210a547070eef6eff8`
and still says `passed:false`. The native render report has SHA-256
`85e2ada9dbda9d5d359df703fcdde75c5242d80bbecbb712c1297ac39d207232`
and records all 131 native checks as passed. A supplemental verifier result must
state its own source/hash, bind those original bytes, and preserve this
distinction. No runtime, shader, camera, native observer, threshold, material,
image or original receipt changes in this correction.
