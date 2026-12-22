# Accepted water-air correction in the source17 integration candidate

This isolated integration starts at
`3e4bb53cf2a23beceea7b5f0f0bb834888ab9e9a`, tree
`a2f3778428282eef772c59b77d34f1d7bb4fa1fe`. It transfers the reviewed water
correction from product commit `f812ade55037ab8a8ceb66327cff3b39b5a0e374`,
tree `fcec99dc122ed9b472a4650f8257b90257ca7210`.

**The water candidate has actual native/render acceptance on its frozen source.
This assembled integration has source/Python verification only.** No combined
native, ARM64 export, Android installation or physical Galaxy A35 result is
claimed for the integration by this checkpoint.

## Product change and preserved integration

The only runtime file changed here is `shaders/water.gdshader`. It separates
surface-to-eye clear-air extinction from active weather extinction, using the
same weather haze as the sky. Zero mist and zero rain execute the original
two arithmetic statements verbatim. Thin active weather is not skipped by
an arbitrary threshold. The approved shader SHA-256 is
`b41544b21d79e32f93c811703aec39e213bfb0b3e1d0e8c913eea5ad80f150fd`.

The existing integrated `game/atmosphere.gd`, `shaders/lake_sky.gdshaderinc`
and `shaders/panorama.gdshader` already match the accepted product and remain
unchanged. Water geometry, wave displacement, the 95–205 m continuation,
texture accesses and resource layout remain outside the correction.

Fourteen paths are exact copies of the accepted product, with no adaptation:

- `shaders/water.gdshader`
- `qa/night_weather_composition.gd`
- `qa/weather_fog_quality_common.gd`
- `qa/water_air_quality_common.gd`
- `qa/water_air_quality_calibration.gd`
- `qa/water_air_quality_profile.gd`
- `tools/night_sky_quality_probe.py`
- `tools/night_sky_quality_deband_probe.py`
- `tools/test_weather_fog_quality.py`
- `tools/test_water_air_quality.py`
- `tests/test_night_sky_quality_deband.py`
- `tests/test_weather_fog_quality.py`
- `tests/test_water_air_quality.py`
- `docs/WATER_AIR_17.md`

Source guards permit only the exact accepted water block and reverse it to
the complete immutable original caller. They reject unrelated byte changes;
the original 47/131 weather and 42/58 Night native assertions are retained.
The native weather inventory now also pins the source-normalization helper.

The rural manifest changes only the water entry's size and SHA-256. All 19
other entries, ordering and metadata are preserved from the integration base,
including the newer terrain projection entries absent from the older water
branch. All 20 entries match current source bytes. The accepted Night result
history in `docs/NIGHT_SKY_QUALITY_DEBAND_16.md` is preserved. No vehicle,
phone, LAN, terrain-height, fauna, shared workflow, delivery assembler,
version-code or other manifest change is included in this scope.

## Actual frozen-source verification

The single authorized run was
[49625285403](https://github.com/Khayom1/orom-game/actions/runs/49625285403),
attempt 1, job `152831260805`, completed successfully at
2026-12-15 19:27:43 UTC. Its exact verification commit was
`c9f64f229917d04eb492de1acb6b4c83efe54ed8`, tree
`704a7a675802b7b212d4806d53057139ac1625d9`, with product f812 as first parent
and the earlier df5 verification support as second parent. That verification
merge is not merged into this product integration.

| Original gate | Actual result on c9f |
| --- | --- |
| Night/weather composition | 42/42 |
| Weather native | 47/47 |
| Full weather render | 131/131 |
| Original independent weather optics | 14 observations; 15 assertions including helper parity |
| Water optical calibration | 69/69 native assertions; 32 independent cases |
| Retained Night stars | 49/49, including original 42 plus 7 composition checks |
| Retained Night deband | 65/65, including original 58 plus 7 composition checks |
| Uncapped water ABBA | 54/54; 480 actual frame intervals |

All five original clear pairs are now byte/pixel-identical: village day,
dusk and night, shore day and water continuation. The failed predecessor
run `49619619927` remains recorded as 130/131, with Night/ABBA skipped.
Its one-channel 151-to-150 continuation change was not excused or hidden by
a tolerance. Floating operation contraction/reordering was a possible cause,
not a proven compiler diagnosis.

The original successful artifact `16921506844` is 94,429,382 bytes, SHA-256
`64799d44e30e7efea14797d59cd27fa9f8bca932d87e5cc501ba156e6566afd3`.
All 837 member CRCs/identities, 120 PNG decodes and 582 tracked source blobs
and modes were audited. The complete original 243,996-byte decoded job log
has SHA-256
`abc0f187ca899f57f34664a17f1c97ed86ac2ff48e7d3bd38ef59c43e87403b4`.

Full durable evidence is `OROM-water-c9f-success-evidence.zip`, 94,562,252
bytes, SHA-256
`fbceaec3f42995782199a082f344bc5c5c48a042454a3948d3dc0b954a246bfe`,
saved file `libfile_329032e093dc8191bac97740a8e81388` version 0. It includes
the intact provider archive, full log, metadata, independent audit, separate
direct visual review and raw-cost summary. The failed df5 evidence remains
separately saved as `libfile_42fbf2609ee48191a71a2118f227907f` version 0;
its bundle hash is
`174953a9c5d9d735eee7ddeaef199a562575a219124c2defb6009d58447f3085`.

## Measured cost and visual limits

The actual ABBA used the same loaded main scene, fixed cameras, current sky
and weather on both sides, with simulation frozen after loading. A is the
original water shader, B the corrected shader. Each block contains 60 real
intervals and every observed cap is zero. Repeated A/A and B/B images match;
material identity and resource counters are unchanged within each view.

| Software-renderer view | A mean interval | B mean interval | B/A wall ratio |
| --- | ---: | ---: | ---: |
| Shore fog | 155.188375 ms | 130.177550 ms | 0.8388357053 |
| Continuation fog | 172.189675 ms | 119.757600 ms | 0.6954981476 |

These are Godot 4.6.3 Mobile Vulkan/X11 measurements at 1280 × 720 output on
`llvmpipe (LLVM 22.1.2, 256 bits)`. They are not physical A35 FPS, active
walking/driving performance, total process RAM, battery or thermal evidence.
The observed lower cost is a single matched comparison; no timing threshold
or cross-device speedup guarantee was invented.

Direct inspection of original water fog pairs shows a more coherent fade
between water, shore, sky and far landscape. The unchanged clear view still
has a hard distant land edge. Near sand remains coarse/stony and the foam
ribbon broad. The retained moon comparison removes broad gradient/halo bands
while retaining moon, clouds and stars with visible fine grain. Whole-world
art, gameplay and auditory acceptance remain open.

## This integration's actual source verification and next gates

The six existing Python suites passed **117/117** in 8.591 seconds:
water-air, weather-fog, Night stars, Night deband, Night/weather compatibility
and Night delivery. No tests were removed, relaxed or newly invented for
this transplant. The existing water-air and weather-fog `--stage static`
controllers both passed with `engine_launched: false`, their complete source
inventories stable. The rural manifest's 20 source entries match exact bytes.

No engine, import, render or replay was launched during the integration.
The full allowed-path diff and all unchanged Git blobs are handed to the
lead before publication or further assembly. The lead then owns integration
of the separately reviewed LAN/phone candidates and the final combined
native/render/Android gates. Frozen c9f evidence cannot substitute for those
combined-source checks.

The separate physical-water/terrain caller analysis remains a distinct
integration task coordinated with the Terrain helper. Its 0.491 m maximum
analytic/native difference lies outside finite water authority and is not
an automatic water bug. The two finite shallow bank sensitivity samples
require real production actor verification after the terrain proposal is
reviewed; this shader transfer does not change terrain, immersion or stone
collision logic.

The owner inbox was re-fetched at the evidence checkpoint, branch
`live-requests`, path `LIVE_REQUESTS.md`, unchanged blob
`927041ed070b1f0076b25ac9eaf17a165b9e87ee` through LR-028. It was not merged
or modified. This is an ongoing engineering checkpoint, not total OROM,
AAA-quality, commercial or physical-device acceptance.
