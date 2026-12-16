# LR-049 · Near-resident clothing and visual age adapter

Base `6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21` (isolated review).
Original OROM geometry. No copied clothing images or downloaded runtime assets.
This is a measured **visual slice**, not a completed 40-household population.

## Consumer boundary

1. Resolve real homes and safe activities outside this component. Pass the new
   member's immutable v1 `id`, integer `age_years`, `life_stage` and `day_role`
   in the existing district profile, **alongside** the existing fields needed
   by the resident factory. Do not pass a raw roster as a district profile.
2. `HouseholdAppearance.describe(member)` returns a suggested non-player
   `model`, visual height, head factor, style and palette. Use the suggested
   index when casting an unassigned profile. The actual resident's rig wins.
   No name, sex, ethnicity or family role determines attire.
3. The two-line `RuralResident._ready` hook dresses a resolved near actor after
   its character rig loads. There is no independent spawn, system clock,
   collision, save, placement, network, dialogue or inventory change. Only the
   v1 new-member suffixes `_n01` to `_n06` are eligible. Legacy profiles,
   malformed ages/stages, non-study minors and missing required rig data stay
   unchanged. Re-equipping the same actor does not add a second attachment.

**No new homes or people become active simply by installing this branch.**
The wardrobe intentionally never reads the registry itself; a later population
integration must opt in at the existing actor factory. Unload/recreate for a
different ID; do not mutate an attached resident's ID. No live wardrobe swaps.

## Clothing and adaptation

- School-age characters get an original padded bag with a pouch, piping and
  two fitted strap cuts. Field work has a drooping full brim; workshops and
  transport a curved peak. Everyday choices include a draped knit collar or
  knit crown. These are stylized personal items, not occupational uniforms or
  a claim that all Tajik residents wear particular clothing.
- Six colour pairings and inset trim. The same immutable geometry/material
  is shared by actors of the same cut and palette. Five styles with a second
  satchel fit yield 36 bounded mesh/colour combinations. No texture downloads,
  shadow pass for the added item, GDScript update callbacks or new animations.
  The attachment stops drawing at 35 m; the existing actor remains intact.
- The base is still the project's [MIT-licensed Rocketbox rigs](../../../assets/characters/README.md).
  The six pinned non-player meshes have different heights and, on most rigs,
  separate face and body inverse binds. Height calibration uses the posed
  meshes, not the nominal 1.74 m. Children and adolescents have head/face
  bind adjustments on private skins, not edits to shared models, clips or
  bone poses. These are **adaptations of adult character art**. Distinct
  child/elder face assets, smaller collision/seat alignment, wardrobe changes
  with activities, and final visual review are separate work.

## Reproduce

Use a disposable imported checkout with its pinned character assets and
isolated Godot user directory. For cross-PR coverage, copy the exact
[`roster.v1.json`](https://github.com/Khayom1/orom-game/blob/38ed79213529572cede8b255a297e1399112dfea/assets/population/roster.v1.json)
into ignored `build/roster.v1.json`; this does not add it to the game.
Fixture SHA-256: `b83465dfd0327248e01bb24220acce112fe0ed02b1c6f36ddfc160f5b5299643`.
With no fixture the script explicitly announces its standalone scope.

```sh
godot --headless --audio-driver Dummy --fixed-fps 60 --path . \
  --script res://qa/household_appearance_test.gd
```

## Observed results

Godot 4.6.3 stable, official Linux x86_64 headless,
`OROM_HOUSEHOLD_APPEARANCE {"checks":419,"failures":[],"pairs":12}`.
No script warnings or errors. Local stdout/stderr SHA-256:
`8727c10d455a83f45d303443b9feb6ea48f322b1e72c96c348c7b4de16d73a2f`.
The prior `python3 -B -m unittest discover -s tests -p 'test_character_assets.py' -v`
checks also passed 4/4, including license/source pins, hashes and geometry.

- Read-only #28 roster: 141 new records mapped; 18 original records left
  alone. All five categories reached. All 18 old actor IDs exercised the
  no-op path. Invalid ages, inconsistent stages, missing or unresolved
  skin data and duplicate equip were tested.
- 12 matched pairs of bare and dressed actors. All 80 local bone poses
  matched over 48 simulation samples per pair, including walk, run and
  sit transition. Sampled attachments followed the evaluated bone poses.
- The same age-seven profile measured **1.263–1.326 m** across six rigs
  before calibration, then **1.239–1.240 m** using the corrected adapter.
  The age-15 fixture measured 1.596 m. These are linear-blend-skinned
  body bounds, not the collision capsule or the added clothing.
- The one-size bag prototype left gaps. For the two fitted cuts, 12 stations
  per bag (both shoulder straps) were compared to the nearest posed triangle
  on each character at neutral stance. Maximum distances across the six
  age-seven samples, by model 1–6: 10.0, 6.6, 10.3, 9.0, 6.6 and **13.2 mm**;
  the adolescent sample measured 11.7 mm.
- Actual authored bodies: 7,064–8,732 triangles, 2–3 surfaces. Additional
  geometry: collar 280, crown 340, brim/visor 380, school bag 396 or 400
  triangles. Each adds one opaque mesh surface with one shared material.

This checks posed geometry on desktop Godot's headless build, not pixels,
GPU draw calls, framerate, networked residents, crowd streaming, a physical
Galaxy A35, or APK provenance. The bounds omit morph deltas; sampled nearest
distances are unsigned and do not rule out clipping in other poses.

## Reference boundaries

- [UNICEF Tajikistan, Varzob and Rudaki schools](https://www.unicef.org/tajikistan/stories/improving-school-environments)
  and [UNDP Tajikistan, working orchards](https://www.undp.org/tajikistan/stories/drip-irrigation-helps-farmers-tajikistan-grow-crops-adapt-climate-change) informed the
  school and daytime outdoor settings. No photos, individual likenesses or
  exact costumes were copied.
- [UNESCO, atlas and adras craftsmanship](https://ich.unesco.org/en/RL/traditional-knowledge-and-skills-of-production-of-the-atlas-and-adras-fabrics-01484?RL=01484) is cultural
  context for woven colour variation only. The trim is original geometry,
  not a reproduction of a heritage textile or a ceremonial motif.
- Godot 4.6: [Skin](https://docs.godotengine.org/en/4.6/classes/class_skin.html),
  [BoneAttachment3D](https://docs.godotengine.org/en/4.6/classes/class_boneattachment3d.html),
  [MeshInstance3D](https://docs.godotengine.org/en/4.6/classes/class_meshinstance3d.html),
  [SurfaceTool](https://docs.godotengine.org/en/4.6/tutorials/3d/procedural_geometry/surfacetool.html).
