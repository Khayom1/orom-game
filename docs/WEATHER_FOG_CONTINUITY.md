# Weather-only fog continuity

## State of this checkpoint

This isolated candidate is based on exact c670d0ac1ce588bbc58f3b82781f8aa2d5dd8158.
Only game/atmosphere.gd and shaders/lake_sky.gdshaderinc change at runtime.
The frozen Night02 and cabin worktrees remain untouched.

Eight exact-reference/scope guards and59 focused Python composition/verifier tests pass.
**No native parser, shader compile, actual render, water-seam inspection,
performance comparison, Android build or device result has been obtained for
this candidate.** The Python tests use explicitly synthetic image fixtures to
test the verifier, not the game renderer. The separate c670 Night02 controller subsequently reported 58/58 native-render
checks and clean exit; that result does not validate this new weather candidate
or replace its own image review.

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
