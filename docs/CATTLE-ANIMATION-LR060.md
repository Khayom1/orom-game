# LR-060 | Cattle and calf visual animation adapter

This is original rig animation, based on the art-only draft #58 exact
`d27ed6fd2a3a04d0ec6a956fba1a23c071a12b6f`. The package leaves stable
mesh/rig geometry, Main, population and household runtime unchanged.

## Inputs and tested scope

`cattle_animation.gd` is a RefCounted visual adapter. Configure one per
configured cattle rig with an optional stable normalized phase seed,
then feed `advance(delta, posture, speed_mps, water_height_fraction)`:
`idle`, `walk`, `forage`, `drink`, and `rest`. Examples:

~~~gdscript
var movement_art = preload("res://game/fauna_art/cattle_animation.gd").new()
movement_art.configure(already_configured_cattle_rig, .37)
# Supply actual accepted movement speed when the future actor walks.
movement_art.advance(delta, &"walk", .77)
# Later, when the future actor has stopped at the trough:
movement_art.advance(delta, &"drink", 0., .36)
~~~

- The locomotion cycle is driven by passed speed and individual barrel
  length. Shorter calf stride, independent swing/stance proportions and
  restrained body/ear/tail differences are authored gait targets, not
  universal age measurements. Each hoof has its own phase: left rear,
  left fore, right rear, right fore. Hermite travel and squared swing lift
  meet adjoining stance segments with matched position and first slope.
- Four analytical sagittal chains articulate the actual joints and keep
  stance anchors close to the authored local plane. Nothing projects
  onto terrain, rotates the actor, casts a ray or modifies collision.
  The support mask identifies the published visual phase only. It is
  not a contact trigger or footstep/ground truth. Do not infer actual
  pasture/turn foot-plant accuracy from a flat rig fixture.
- Forage lowers the neck and articulates the lower jaw; the visual
  drink posture has a distinct reach and long trough hold, adjusted by
  a clamped height fraction. The muzzle hint is a point on the posed
  mesh, not a detection result or a guarantee of proximity to water.
  Forequarters fold ahead of the hindquarters in the sternal rest path;
  rising reverses that continuous authored progress.
- No process, animator node, timer or world probe is created. Continuous
  parameter updates are cheap; one published pose per caller sample,
  approximately at most 30 poses/second with regular sampling, no
  catch-up over 125 ms, no LOD-dependent reinitialization. The future
  actor decides whether to suspend and its animation LOD update budget.
  This adapter exclusively owns bone poses while configured; do not
  run a competing AnimationPlayer or modifier on the same joints.

## Evidence and provenance

- [Tijssen et al., direct IMU gait study](https://pmc.ncbi.nlm.nih.gov/articles/PMC8294546/)
  documents different front/hind motion and bipedal/tripedal support in
  healthy dairy cows. [Instrumented cow and heifer treadmill study](https://pubmed.ncbi.nlm.nih.gov/25626619/)
  reports approximately 67%/64% adult front/hind duty factors. The rural
  pace range is framed by [Walker's instrumented commercial-farm study](https://pubmed.ncbi.nlm.nih.gov/19527912/).
- [Quantitative gait measurements in healthy calves](https://pubmed.ncbi.nlm.nih.gov/24168311/)
  observes substantial inter-calf variation in stance time and stride
  velocity. Our normalized calf values are design parameters, not
  cited biological means or Tajik husbandry standards.
- [Ungar and Nevo, direct jaw acoustics](https://pmc.ncbi.nlm.nih.gov/articles/PMC11860019/)
  distinguishes grazing and rumination jaw rhythms; no grazing intake or
  rumination rates are modeled. [Directly measured head-down grazing bites](https://pubmed.ncbi.nlm.nih.gov/19233793/)
  motivates distinct grazing neck/jaw behavior. [Drinking behavior and
  head/neck measurements, Queensland DAF](https://era.dpi.qld.gov.au/id/eprint/5926/)
  informs a distinct trough posture; no measured intake is implied.
- [Shepley et al., lying-down/rising video observations](https://pubmed.ncbi.nlm.nih.gov/31079904/)
  describes tucked posture variation in loose housing. The rest motion
  is game-authored and not a captured sequence or a welfare assessment.
  No third-party motion, illustration, textures or sound are included.
- Native bone poses use [Godot 4.6 Skeleton3D](https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html):
  the visual-only root height, neck translation and local joint rotations
  do not change the actor transform.

## Native fixture

Run the official Godot 4.6.3 pinned engine from a detached exact
private snapshot with an ignored build/ directory:

~~~sh
godot --headless --audio-driver Dummy --path "$PRIVATE_SNAPSHOT" \
  --script res://qa/cattle_animation_art_test.gd
~~~

Fixture reads the actual native Skeleton3D hoof/muzzle transforms at each
pose, samples phase wraps and transition time, compares independent near
and far variants, verifies finite angular/height limits, and writes
`build/cattle-animation.json`. Original exact run `26f751d65e3765bd3a166b793d29ab2f53375827`:
**101/105**, exit 1. Chestnut reached 58.7 mm above the authored floor
plane, below the fixture's reach buffer, and three adults' mouth
transitions jumped 100.6–109.6 mm between pose samples against a 96 mm
cap. All gait, stance, rest, cadence and LOD checks passed. The
correction derives the neck slide independently for each morph and
slows the visual posture transition; acceptance thresholds and source
fixture are unchanged. The matched corrected run is recorded below.

- Original log SHA-256: `0503000d37a3517e2486091abf3e58d6dbd63f5749a869bdf6bde8d7b03bdb6a`
- Original report SHA-256: `15e89accecf0d9c960006d502e1c2116b62b1774634b3323294a8cf113ff2485`

No Main, ordinary gameplay, pen/terrain contact, audible cues, GPU shots,
or Galaxy A35 performance are inferred from it.

## Matched corrected result

Exact tested head `84c99100d8d267f8e1f8ddbf311a264c61e0bf75`, clean detached snapshot verified against
811 committed blob IDs, official pinned Godot 4.6.3. **105/105**, exit 0,
no engine errors. The exact fixture blob
`eb43097788641248998d10c0a181fee28789e5a6` and the three art/rig blobs
were unchanged from the first run.

| Measure at .79 m/s or settled posture | Adults (4) | Calves (4) |
|---|---:|---:|
| Stride and cycle frequency | .911–1.041 m; .759–.867 Hz | .510–.646 m; 1.223–1.549 Hz |
| Four swing lifts | .075–.089 m | .076–.092 m |
| Local stance-anchor height error | under .001 m | under .001 m |
| Largest sample jump across a running wrap | .068–.079 m | .078–.080 m |
| Grazing muzzle height in this rig fixture | .201–.237 m | .209–.250 m |
| Max muzzle sample change through transitions | .043–.063 m | .040–.050 m |
| Lowered rest body root | .375–.443 m | .282–.338 m |
| Settled folded carpus/hock above authored plane | .048–.077 m | .035–.087 m |
| Pose publications in 5.4 s (120 Hz input) | 162 | 162 |

Each hoof landed in the expected four-beat ordering; all four tested
swing, support and cage limits held. Position, muzzle and local bone
motion agreed across near and far. Holding the same stride phase at a
cutover changed no resident pose. This test has neither a ground actor
nor rendering and does not establish world contact, a visual-quality
judgment, gameplay activation or handset performance.

- Corrected log SHA-256: `be809d608f58bb6f0e469ba4daa15f417fb27b72a9e07cbf8f20e11e9ceaa16b`
- Corrected report SHA-256: `667a861bcdd19d19b609cbee02de2e2320398b10d8a925fd69dc7e432a6229aa`
- Engine SHA-256: `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`
