# Third-party notices and art provenance

OROM prepares these assets on the build machine and packages the processed files for offline use. Runtime gameplay does not contact the providers. Original and processed-file checksums are recorded in the manifests listed below. A failed source or checksum is an error; it does not silently become a different licensed asset.

## Poly Haven environment assets — CC0

| Asset | Use in OROM | Source |
| --- | --- | --- |
| Lakeside Dawn | Environment lighting source; retained photographic inputs for historical asset provenance | [Poly Haven: Lakeside Dawn](https://polyhaven.com/a/lakeside_dawn) |
| Forest Ground 01 (`forrest_ground_01`) | Soil albedo, normal and roughness; the soil texture also contributes to original tree bark material | [Poly Haven: Forest Ground 01](https://polyhaven.com/a/forrest_ground_01) |
| Rock 07 | Scanned mesh and material for shore rocks, resting rocks and finite carried pebbles | [Poly Haven: Rock 07](https://polyhaven.com/a/rock_07) |
| Beach, track and river bed | Sand, coarse grains, submerged sediment and rounded stones | [Sand 01](https://polyhaven.com/a/sand_01), [Coast Sand 02](https://polyhaven.com/a/coast_sand_02), [Dry River Pebbles](https://polyhaven.com/a/dry_river_pebbles) |
| Lakeside architecture | Deck, cedar and roof surfaces | [Wood Floor Deck](https://polyhaven.com/a/wood_floor_deck), [Japanese Cedar Planks](https://polyhaven.com/a/japanese_cedar_planks), [Roof Slates 02](https://polyhaven.com/a/roof_slates_02) |

The 1K maps in `assets/surfaces` are unmodified Poly Haven downloads. Their authors, exact URLs and SHA-256 values are in `assets/surfaces/sources.json`. OROM generates the separate periodic noise field for clouds and waves with `tools/cloud_field.py`.

These assets are provided under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). The asset manifest `assets/visual/asset_manifest.json` records source URLs, provider MD5 values, SHA-256 values, sizes and processed-file hashes. `tools/fetch_assets.py`, `tools/tonemap.py` and `tools/optimize_rock.py` prepare the files. Changes include tone mapping/resizing, format conversion, texture preparation and mesh optimization.

Version0.5 uses an original layered ridge atlas for the visible distant mountains and shared water-horizon reflection. The photographic panorama remains an asset input and illumination reference. Neither the atlas nor an8K source image implies explorable distant terrain or8K runtime rendering.

## Microsoft Rocketbox humans, motion and sparrow — MIT

[Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox) is used at source revision `0943055db6ec570bcef9f2c8b41c9e5467c808f9`, under its [MIT license](https://github.com/microsoft/Microsoft-Rocketbox/blob/0943055db6ec570bcef9f2c8b41c9e5467c808f9/LICENSE.md), copyright © 2020 Microsoft.

| Original asset | Role in OROM |
| --- | --- |
| `Male_Adult_09` | Main player, black T-shirt and jeans |
| `Female_Adult_01` | Фарзона / Farzona, pink top and jeans |
| `Male_Adult_05` | Далер / Daler, walking vest |
| `Female_Adult_17`, `Male_Adult_01`, `Female_Adult_08`, `Male_Adult_16` | Манижа, Камол, Нилуфар, Фирӯз |
| Original Rocketbox human animation clips | Idle, breathing, looking around, walking, strolling, seated transitions, seated rest, talking, listening, waving, phone talking and typing, and neutral running |
| `Bird_Sparrow_01` and `sparrow_color.tga` | All seven independently simulated sparrows |

Human glTF models and motion libraries are sourced through [bassem chagra's `rocketbox-threejs`](https://github.com/ch-bas/rocketbox-threejs), revision `2ab4d4908ca0ec177dc9ff1c1b867de57c997c6f`, release `v0.1.3`. Its conversion code is MIT licensed, copyright © 2026 bassem chagra. The original Microsoft assets retain their Microsoft notice. The neutral run is additionally converted from the pinned Microsoft FBX source and retargeted onto each selected rig.

The build uses the [meshoptimizer decoder](https://github.com/zeux/meshoptimizer/tree/v0.24), version `v0.24`, MIT licensed, copyright © 2016–2025 Arseny Kapoulkine, to expand compressed input before Godot import. The decoder is a build-time dependency, with its exact source hash recorded in `assets/characters/sources.json`.

Complete notices are preserved in:

- `assets/characters/LICENSE-MICROSOFT.md`
- `assets/characters/LICENSE-CONVERSION.md`
- `assets/characters/LICENSE-MESHOPTIMIZER.md`
- `assets/wildlife/LICENSE-Microsoft-Rocketbox.txt`

Input URLs, pinned source revisions and hashes are in `assets/characters/sources.json` and `assets/wildlife/source_manifest.json`; generated character output information is in `assets/characters/manifest.json`. Build scripts are `tools/fetch_character.py`, `tools/decode_character.mjs`, `tools/convert_character_run.py`, `tools/fetch_wildlife.py` and `tools/convert_wildlife.py`.

OROM's modifications include decoding quantized attributes, retaining selected expressions and motion clips, normalizing scale/facing, eliminating locomotion root motion from the physical controller, extracting first-person arms from the same skin, preparing textures and converting the sparrow FBX to glTF. Runtime arm/leg IK, interaction poses, gaze, blinking and animation blending are OROM code layered on the licensed rigs. The sparrow source has a 41-bone skin but no authored motion clips: its wing, neck, head, tail and leg motion in OROM is procedural, not a claim of captured bird animation.

## Natural field recordings

The following real recordings are processed by `tools/fetch_nature_audio.py`. `assets/audio/sources.json` records exact source SHA-256 hashes, output hashes, clip durations and transformations. The complete recording credit is also packaged as `assets/audio/NATURE-RECORDING-LICENSES.txt`.

### Water: “Waves” — Dsw4, public domain

“Waves,” by **Dsw4**, recorded on Lake Ontario at Webster, New York, in autumn 2008. The copyright holder dedicated this recording to the public domain worldwide and granted unconditional use where such dedication is not legally recognized. The [source page and author's license declaration](https://commons.wikimedia.org/w/index.php?title=File:Waves.ogg&oldid=722681120) identify the recording and terms.

Source media: [Waves.ogg](https://upload.wikimedia.org/wikipedia/commons/1/1f/Waves.ogg). OROM output: `assets/audio/water_recorded.ogg`, a 64-second stereo loop. Changes: excerpt from 18–88 seconds, gentle high/low-pass filtering, six-second wrap crossfade, gain adjustment and Vorbis encoding.

### Sparrow: “House Sparrow” — Gypsypkd, public domain

“House Sparrow,” by **Gypsypkd**, recorded in India on 5 September 2010. The copyright holder dedicated this recording to the public domain worldwide and granted unconditional use where such dedication is not legally recognized. See the [source page and author's license declaration](https://commons.wikimedia.org/w/index.php?title=File:House_Sparrow.ogg&oldid=1255378894).

Source media: [House Sparrow.ogg](https://upload.wikimedia.org/wikipedia/commons/0/01/House_Sparrow.ogg). OROM outputs: `bird_recorded.ogg`, `bird_recorded_1.ogg` and `bird_recorded_2.ogg` in `assets/audio/`. Changes: three 2.35-second excerpts, mono conversion for positional playback, filtering, short edge fades, gain adjustment and Vorbis encoding.

### Wind: “Wind in sparren in het Vijlenerbos” — luc de bruijn, CC BY 3.0

“Wind in sparren in het Vijlenerbos,” by **luc de bruijn** (2012), provided through **Geluid van Nederland / Netherlands Institute for Sound and Vision**. Licensed under [Creative Commons Attribution 3.0 Unported](https://creativecommons.org/licenses/by/3.0/). The [archived source and licensing page](https://commons.wikimedia.org/w/index.php?title=File:Wind_in_sparren_in_het_Vijlenerbos_-_SoundCloud_-_luc_de_bruijn.ogg&oldid=456085200) preserves the attribution and license metadata.

Source media: [Wind recording.ogg](https://upload.wikimedia.org/wikipedia/commons/9/9c/Wind_in_sparren_in_het_Vijlenerbos_-_SoundCloud_-_luc_de_bruijn.ogg). OROM output: `assets/audio/wind_recorded.ogg`, a 54-second stereo loop. **Changes were made:** excerpt from 20–80 seconds, high/low-pass filtering, six-second wrap crossfade, gain adjustment and Vorbis encoding. This credit does not imply endorsement of OROM by the recordist, project or institution.

These recordings are not represented as recordings made in Tajikistan.

## Tajik speech · non-commercial edition

Meta AI, Massively Multilingual Speech, [MMS-TTS-TGK](https://huggingface.co/facebook/mms-tts-tgk/tree/df7cb4bd7ab732587045120cb502d5bda8d8c68c), licensed under [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/). See the model card and Pratap et al., [Scaling Speech Technology to 1,000+ Languages](https://arxiv.org/abs/2305.13516), 2023.

OROM uses its own Tajik writing and offline VITS synthesis. The clips in `assets/audio/voices/tg/` are synthetic speech in two registers from one base voice. Edits include phrase spacing, filtering, gain, pitch and tempo, and Vorbis encoding. These clips are supplied for **non-commercial use under CC BY-NC 4.0**. Replace them or obtain appropriate rights before any commercial distribution. This notice covers the speech only. Neither the model weights nor training material ship with the game. No endorsement is implied. `assets/audio/speech.json` records the model revision, hashes, credit and license. Normal builds do not contact any speech service.

## Original OROM additions

`game/nature.gd` generates original organic tree branches, leaves, grass blades and reeds. `shaders/foliage.gdshader` provides wind and recovering player-contact deformation. This vegetation geometry is original procedural work; it is not a downloaded photogrammetry pack. Where the licensed Poly Haven soil texture is reused, the source above continues to apply.

Tajik dialogue text, offline decision/perception logic, interaction code and procedural character additions are authored for OROM. `tools/generate_audio.py` produces original deterministic synthetic fallback ambience, footsteps, stone/water effects and quiet procedural music. Those generated sounds are distinguished from the field recordings above; they are not described as recordings of real nature or human performances.

## Engine and build tools

The shipped game uses [Godot Engine under its MIT license](https://godotengine.org/license/); Godot's own third-party notices continue to apply to the official Android export template. Blender, Python, FFmpeg, NumPy, SciPy, Pillow, Node, Java and the Android SDK are build-time tools. Their use does not change the licensing of the input assets listed here. Preserve the relevant notices when redistributing the prepared assets or APK.


## OROM 0.5 original vehicle, handset, horizon and music — CC0

The inland settlement adds original procedural houses, furnishings, teahouse,
gardens, patterns and household paint variants. This visual geometry is also
CC0-1.0 to the extent copyright applies; generator code retains the repository
code license. `assets/settlement/manifest.json` records SHA-256 for the exact
generators and reused PBR/vehicle files. It introduces no downloaded building
pack. The existing Poly Haven and original Sarband vehicle notices continue to
apply. Village people reuse licensed Rocketbox models/animations; their few
reused Tajik clips retain the same non-commercial MMS notice above. New household
and lending dialogue without recorded speech is shown as authored text only.

The unbranded Sarband4x4 geometry, blue handset geometry, app icons, wallpaper, layered distant ridges, synthesized vehicle effects and three instrumental tracks were authored for OROM. No manufacturer logos, proprietary vehicle meshes, Samsung screenshots, third-party app icons or sampled commercial music are included. Original visual/audio assets are dedicated under CC0-1.0 to the extent copyright applies. Code remains under the repository code license.

- `assets/vehicles/manifest.json` records the GLB SHA256, dimensions, moving assemblies and explicit approximation status; `assets/vehicles/audio/manifest.json` records original sound hashes. Reproduction: `tools/build_vehicle.py` and `tools/vehicle_audio.py`.
- `assets/vehicles/instruments/LICENSE.txt` and `manifest.json` record the original CC0-1.0 dial atlas. Its numeral and unit outlines are authored vector paths, with no downloaded image, font or manufacturer design. `tools/cabin_quality_assets.py` reproduces the artwork; `model_patch.json` preserves the original and patched vehicle geometry hashes. The instruments display actual simulation speed/RPM; mirrors remain decorative materials.
- `assets/phone/LICENSE.txt`, `assets/phone/manifest.json` and `assets/phone/music/manifest.json` record phone UI and music attribution/hashes. Reproduction: `game/phone_model.gd` and `tools/phone_music.py`. The music is synthetic original composition, not a recorded Tajik performer.
- `assets/surfaces/distant_ridges.json` records the original horizon atlas hash and generator `tools/build_distant_ridges.py`. The ridge atlas is a background, not terrain geometry or a photograph of a claimed location.

Toyota, Samsung, One UI, Google Maps and Google Play names describe user references only. This game does not represent an official licensed model, actual operating system, external mapping service, VPN service, app installation service or endorsement.


## Original rural district and pickup extension

`assets/rural/LICENSE.txt` dedicates the original district art to CC0 1.0.
`assets/rural/manifest.json` hashes the terrain, streaming, bridge, buildings
and water generators; `assets/rural/baked/manifest.json` is produced during
build by Godot4.6.3 and records all48 baked settlement meshes. Existing PBR
textures retain their previously documented Poly Haven CC0 provenance.
The fictional district is not a survey or photogrammetry recreation of a real
Tajik village. Original code retains the repository code license.

The distinct original Dehqon crew-cab pickup, its cargo meshes and five
synthesized offline sounds are covered by `assets/rural_vehicle/LICENSE.txt`,
`assets/rural_vehicle/manifest.json` and its audio manifest. It is not an
exact or licensed Toyota model and does not reuse manufacturer geometry.
The earlier Sarband4×4 remains a separate original LC200-inspired vehicle.

No new natural human voice recording is claimed. The existing121 synthetic
Tajik speech clips remain derived from Meta MMS-TTS-TGK under CC BY-NC4.0;
new household facts without a matching licensed clip use honest subtitles.


## Original OROM pasture goat — CC0-1.0

`assets/rural_fauna/goat.glb` is original procedural anatomical art authored for
OROM with Blender, not a downloaded third-party model. The coat markings,
15-bone skeleton, horns, ears, eyes, beard and split hooves are original. The
asset is dedicated under CC0 1.0 Universal; its complete notice is packaged as
`assets/rural_fauna/LICENSE.txt`. See the generator, manifest and source hashes
in `tools/build_rural_goat.py` and `assets/rural_fauna/provenance.json`.
The separate timber refuge reuses existing cedar/slate materials under their
previously recorded licenses. No animal recording or captured animation is
included or represented as authentic animal performance.

## Original pasture audio

The nine finite bleat-like and hoof cues in `assets/audio/fauna/` are original
deterministic synthesis dedicated to CC0 1.0 Universal. The generator, raw
signal, PCM and WAV hashes are recorded in that directory’s manifest; the full
notice is `assets/audio/fauna/LICENSE.txt`. They are not field recordings,
natural Tajik breed recordings or cloned performances. Playback is offline,
with four pooled voices, finite audible ranges and bounded obstruction queries.
Numerical mixer tests do not establish subjective naturalness or pleasantness.
Generator/runtime code retains the repository code terms.

## OROM district Ёзғанд → Панҷ

- Road/field mapping and public points: © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0. The map-derived parts of route, village street and corridor context data remain under ODbL 1.0.
- Building shapes derived from [Microsoft Global ML Building Footprints](https://github.com/microsoft/GlobalMLBuildingFootprints): CDLA Permissive 2.0; the full text is packaged in [CDLA-Permissive-2.0.txt](game/yozgand/CDLA-Permissive-2.0.txt).
- Historical Copernicus GLO-30 terrain: produced using Copernicus WorldDEM-30 © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018 provided under COPERNICUS by the European Union and ESA; all rights reserved.
- Terrain color includes modified Copernicus Sentinel data (2026). Some authored tree placement follows historical ESA WorldCover tree-cover classes (CC BY 4.0), not a survey of existing individual trees.

Detailed sources, dates, modifications and limits: [village](game/yozgand/SOURCES.md), [route](game/yozgand/ROUTE-SOURCES.md), [corridor surroundings](game/yozgand/BACKDROP-SOURCES.md), [drainage](game/yozgand/DRAINAGE-SOURCES.md), and [native terrain](assets/panj_yozgand_real/terrain/SOURCES.md).

### Ёзғанд–Панҷ district audio

The district includes CC0 footsteps and a shortened CC BY 3.0 inland wind
loop. See [district recording credits](assets/yozgand_sound/CREDITS.txt) and
[recording sources and edit provenance](assets/yozgand_sound/sources.json).
The recordings are not presented as location recordings from Tajikistan.

### Opel Astra vehicle recordings

This district uses the CC BY 4.0 Opel Astra door and engine recordings
and the CC0/CC BY vehicle effects identified in the
[Astra recording credits](assets/yozgand_astra_audio/CREDITS.txt) and
[source/edit manifest](assets/yozgand_astra_audio/sources.json). The
recorded Opel Astra 1.6 16V is not asserted to be the exact trim/year.

Panj quarter: [road/building dataset licenses, extent, attribution and game-only road adapters](game/yozgand/PANJ-QUARTER.md).

[Settlement shade and land cover](game/yozgand/SETTLEMENT-LANDSCAPE.md): derived ESA WorldCover 2021 v200 classes, CC BY 4.0; source, attribution and modifications in the linked file.

### Panj Solo BMW M5 CS

The original BMW M5 CS (F90) vehicle mesh by **fvrenbld**, supplied as an
archive by the project owner, is attributed to the author under CC BY 4.0:
https://sketchfab.com/3d-models/bmw-m5-cs-f90-8f74fb3420e24213aaeea33dc99450a3.
License: https://creativecommons.org/licenses/by/4.0/. The project adapts
paint, materials, cabin texture finish, optics, wheel registration and plates.
BMW roundel reference: https://commons.wikimedia.org/wiki/File:BMW.svg. BMW
marks identify the depicted product; no manufacturer endorsement is implied.
Exact export attribution and integrity hashes are in assets/panj_bmw/BMW-M5-CS.manifest.json.

## Regional daylight vapor study

The cloud forms in `game/yozgand/clear_sky_optics.png` are derived from
[Kloppenheim 06 (Pure Sky), Poly Haven](https://polyhaven.com/a/kloppenheim_06_puresky)
under [CC0](https://polyhaven.com/license). The 8192×4096 tonemapped JPEG
(MD5 `958a8792cecb20d602dab110ebc23e06`) is the input to
`tools/build_orom_cloud_optics.py`. Only upper-sky extinction, local relief
and thin veil are retained. The source horizon, solar disk and sunset color
are discarded; the Tajik landscape, directional light and clouds' in-game
colors still belong to OROM. This is not a photograph taken in Panj.

### Orchard and shrub photograph-derived foliage
- [Tree Small 02](https://polyhaven.com/a/tree_small_02), Rico Cilliers, [CC0](https://polyhaven.com/license). Branch-spray mesh and leaf diffuse/alpha used to bake transparent photo foliage cards; trunk diffuse crop used for a seam-safe bark strip. Illustrative broadleaf reference, not botanical census. Native low-cost geometry and photo atlas build documented in `tools/foliage_photo/README.md`.

## Clinic transport art (CC BY 4.0)

diSSSlocated, [XYZ_HW_Destruction]UAZ-452-new
([artist's work](https://sketchfab.com/3d-models/xyz-hw-destructionuaz-452-new-4cbad782fab942b2938d23a063cee4fb)),
[Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/).
OROM fits the original model to its service envelope, adapts finishes and
seating, and creates game-ready distance levels. Licensed source checksum and
reproduction: `tools/transport/clinic_art/README.md`.

## Market delivery van (CC BY 4.0)

Logotyp, [ИЖ-2715 (IZH-2715)](https://sketchfab.com/3d-models/2715-izh-2715-8ab0b960823a4b9bbeff0ddf143458f8),
[Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/).
OROM adapts the independently authored vehicle and its painted PBR atlas to
the Panj market service chassis, two geometric LODs and fictional signage.
Original author and vehicle manufacturer do not sponsor OROM. See
`tools/transport/market_art/README.md` for provenance and reproduction.

- Corolla S near-seat woven insert: [Fabric 012 by ambientCG](https://ambientcg.com/view?id=Fabric012), [CC0](https://docs.ambientcg.com/license/); neutral charcoal albedo adaptation. See [source and evidence](docs/COROLLA_MODEL_HANDOFF.md).

### Porsche 911 GT3 RS mobile derivative (Code38 source lane)
- WillItBlender, [Porsche 911 GT3 RS 992.1](https://willitblender.dev/assets/c73a3662-1acb-4fbb-81e8-8ca647920917), CC0 1.0. Exact approved Carrera white/carbon source used; mobile decimation, PBR material compatibility, source-measured moving pivots and actual separate LODs added. The original cinematic Blender scene and actor models are not in the game asset pack.
- Poly Haven CC0 [Leather White](https://polyhaven.com/a/leather_white) (Rob Tuytel) and [Velour Velvet](https://polyhaven.com/a/velour_velvet) (colormass / Rico Cilliers). Source scan patterns converted to bounded 1024px normal/color maps. Synthetic source-consistent carbon twill tile is newly authored, not a copied third-party brand image. Porsche marks belong to their respective owners; unofficial asset is not manufacturer CAD or endorsement.
