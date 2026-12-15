# Water-to-eye weather scattering

## Scope and current status

This candidate starts at `20b78279246de268527fec28eaf77f97b619b640`.
Its only production change is the manual air term in
`shaders/water.gdshader`. The existing water geometry, wave and ripple motion,
bed texture, Fresnel/reflection, foam, shader uniforms, texture bindings and
95–205 m continuation are unchanged. The complete new caller SHA256 is
`b41544b21d79e32f93c811703aec39e213bfb0b3e1d0e8c913eea5ad80f150fd`.

The clear-weather successor has147 passing Python tests in its private
source-only review copy: all145 retained water/weather/Night/verification/raw
fixtures plus two added strict-guard/thin-weather regressions. The rural asset
manifest check passes18 files with the new water bytes/hash. No Godot process
ran for this successor. Parsing, actual calibration, the original131 scene
assertions, Night42/Deband58 and full-water ABBA remain required for its exact
published source. No physical-phone result is inferred from Python fixtures.

The preceding df5 verification run49619619927 actually ran the fc225292 water
caller. Exact source/raw/import preparation and native42/47 plus water optical69
passed. The full weather scene capture completed130/131 assertions and all10
pairs/14 calibration frames in204.632s, with no timeout/runtime error. The sole
failure was strict clear-water continuation parity: red151→150 at(134,476),
one channel of the1280×720 frame. The other four clear scene guards matched
byte-for-byte. Night and ABBA were skipped. The failed source is preserved in
Librarylibfile_42fbf2609ee48191a71a2118f227907f, ZIP SHA256
174953a9c5d9d735eee7ddeaef199a562575a219124c2defb6009d58447f3085.
No native assertion, raw reference, optical tolerance, image crop or original
bound was weakened to accommodate that failure.

The original weather source20b47/131 proof applies only to20b. The df5 images
show coherent adverse-weather surface/background scattering, but not overall
art acceptance: clear scenes retain a hard terrain/backdrop join and sparse
village detail. A separate original-PNG audit independently reproduced the
failure and verified all66 images, all582 source files and both optical
collections. A CPU arithmetic explanation does not prove GPU pixel parity;
this successor requires a fresh original native observation before acceptance.

## Actual cause and bounded change

The water material disables engine fog. Its old manual surface-to-eye term
mixed towards `lake_horizon()*0.79`, a blue clear-air colour, even under the
grey weather scattering used by terrain and the corrected distant sky.
The old coefficients also differed from the actual Atmosphere weather terms.
The source-confirmed mismatch remained visible as a blue water band in the
original shore-fog image after the distant-sky correction.

The new calculation preserves clear-air transmission
`Tclear=exp(-0.0018*d)` and its original horizon colour. It then applies
`Tweather=exp(-d*(0.071*mist+0.012*rain))` towards the already-linear
`weather_haze.rgb`. The weather layer is enabled only when
`weather_haze.a>0`; alpha is never inverted or multiplied into density.
Thus disabled fog returns to the retained clear-air path, and arbitrarily
small positive weather approaches clear continuously. The existing1200 m
background treatment and this surface-to-eye leg represent different
segments of the approximate light path.

This preserves an authored clear-air approximation and composes the added
weather layer. It is not a full multiple-scattering simulation. The clear
successor uses a draw-constant `mist == 0.0 && rain == 0.0` branch to retain the
original two clear statements and avoid executing a zero-opacity weather mix.
For nonzero mist/rain it computes the existing clear-air base and applies the
weather layer only when `weather_haze.a > 0.0`; disabled weather still returns
to clear even if mist/rain inputs are nonzero. Tiny positive weather is never
rounded to a clear threshold. The actual source paths contain one exponential
and mix for clear/disabled weather, and two for active weather. Three occur
syntactically because the original clear branch is mutually exclusive with
the two-layer branch. Driver execution and full-scene cost must be measured.
No new draw, texture, uniform, geometry or far-terrain/skirt change is added.

## Exact source compatibility

`normalize_authorized_water_air` permits only the old complete caller or
the pinned new complete caller. Reversing its single exact block must recover
every byte of the immutable c670 water source. A coefficient, enable threshold,
colour target, continuation, vertex change, extra expression, duplicate block
or even unrelated new comment is rejected until separately reviewed.

The existing night source guards use that normalization. Both actual Night
observers already construct their reference water shader from the same current
water caller; only the immutable night include is composed in memory. The
shared composition helper now accepts only the four exact known panorama/water
caller identities. Both sides therefore receive the identical surface-air
treatment. No raw reference file is rewritten, and the original42/58 Night
checks and thresholds remain unchanged.

The existing weather source guard recognizes only the same exact water delta.
Its compiler-derived material layout remains sky48→64 B and water192→224 B,
exactly+48 B relative to c670. The new surface term itself adds zero bytes.
Original47 native,131 render, five full-resolution clear-pixel comparisons,
ten scene pairs, physical water-ray coverage and14 calibration images remain
separate required regressions with their original thresholds.

## Additional optical witness

`qa/water_air_quality_calibration.gd` renders32 synthetic512×256 Mobile
observations. The two plates have known linear incident colours, a known
linear horizon and haze colour, and real25/95/150/205 m centre distances.
Each shader inserts the exact hash-checked production air block into a
disclosed unshaded, fog-disabled card. The synthetic cards isolate this
calculation; they are not substituted game screenshots.

At each distance the cases cover original clear, corrected clear, thin mist,
dense mist, rain, explicitly disabled weather, a small positive alpha with
unchanged density, and return to clear. Each case requires at least8 actual
draws and6 consecutive identical frames. The original PNG, draw hashes,
two3×3 pixel patches, real plate coordinates and per-pixel distances are saved.

Python independently reconstructs each ray distance from the known45° camera
projection and plane. It decodes the original PNG and predicts the linear
transmission/colour mixture. The existing Mobile storage quantum
`2/1023` and PNG half-bin are retained; no new tolerance is fitted to a run.
Clear/return/disabled images must be byte-identical to the original clear
case, and changing positive alpha alone must leave every pixel unchanged.

## Additional counter and timing witness

`qa/water_air_quality_profile.gd` inherits only the established scene-loading,
photo/readiness and camera utilities. It does not change or replace the
original weather observer. It loads the actual full main scene, waits for
real terrain/decor completion, then discloses frozen simulation and inspection
mode. The two original shore and along-lake cameras are reused at actual
hour14.65/fog0.37. Both variants share current sky, weather, geometry,
material identity, lighting, water clocks and all parameters.

The only switched source is the previous20b full water caller versus the
corrected caller. After warming both pipelines, each view records ABBA,
60 ordinary actual draw intervals per pass. Screenshots must satisfy the
original24-draw/12-identical-tail readiness rule. No image extraction occurs
during measured intervals. Raw monotonic microsecond intervals, draw indices
and per-frame draws/primitives/texture/buffer counters are retained.

Python requires the complete ordered480-frame record, exact interval sums,
distinct actual draws, unchanged signed material identity, identical optical
inputs and no resource-counter drift. Repeated same-variant screenshots must
be byte-identical. It computes actual per-pass values and ABBA ratios without
inventing a performance pass threshold. This is an isolated same-host shader
comparison, not active gameplay, battery, audio or Galaxy A35 performance.

## Reproduction after an explicit engine allocation

The source-only suite is safe without an engine:

```bash
python3 -m unittest tests.test_water_air_quality tests.test_weather_fog_quality tests.test_night_weather_compatibility tests.test_night_sky_quality_static tests.test_night_sky_quality_deband
python3 tools/test_water_air_quality.py --stage static --attempt source-check
```

Actual stages require the pinned official Godot4.6.3 executable and explicit
`VK_ICD_FILENAMES` for the selected Vulkan implementation. The controller hashes
the ICD manifest, its resolved implementation binary, engine, sources and
prepared inputs before/after. `--local-render` uses the existing hardened Xorg
wrapper; otherwise a provisioned display is required. No fixed-FPS or
MovieMaker argument is added. Every attempt must use a fresh name.

```bash
python3 tools/test_water_air_quality.py --stage calibration --attempt calibration01 --godot "$OROM_GODOT" --local-render
python3 tools/test_water_air_quality.py --stage profile --attempt profile01 --godot "$OROM_GODOT" --local-render
```

Calibration has110 s native observation,120 s wrapper and140 s child-process
bounds. Profile has300 s native observation,320 s wrapper and340 s
child-process bounds. These are separate gated launches; source approval
does not authorize an unallocated engine run. The optional `all` stage runs
them sequentially, with the same individual bounds.

Outputs are under `build/water-air/<attempt>/`: immutable raw logs, original
PNGs, `water-calibration.json` or `water-profile.json`, interrupted progress
records and final `proof.json`. Native markers are
`OROM_WATER_AIR_CALIBRATION_OK` and `OROM_WATER_AIR_PROFILE_OK`; the independent
controller marker is `OROM_WATER_AIR_PROOF_OK`.

The original weather controller still uses its60 s native and600 s render
process bounds,570 s render wrapper and540 s native observer. The existing
Night source/native/render commands and thresholds also remain required.
Neither a successful source checkpoint nor a synthetic optical witness
replaces the actual uncropped shore/continuation image review.
