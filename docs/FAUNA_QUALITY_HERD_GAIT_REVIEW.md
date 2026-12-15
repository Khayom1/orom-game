# FAUNA-05 gait grounding and settled-idle review

**Status: source review and bounded mathematical proposal; no implementation or new native acceptance.** This review reads the frozen runtime, existing observations and the actual mesh02 export contract. It does not change the 15-bone rig, the 64 authored bearing vertices, the two surfaces, a runtime pose, the physical capsule, any original gate or any acceptance threshold. No Godot, Blender, import, renderer, asset decoder or native test was run for it.

## Finding

The retained two-bone leg with a hoof rigidly weighted to its lower bone cannot generally satisfy both an arbitrary fixed sole position and a requested sole-plane orientation. A better knee pole can improve some poses; it cannot remove the geometric incompatibility in all poses. A feasible flat nominal rest configuration exists with the original bones and bearing points. That configuration does not establish flat contact throughout the existing walking stride or on four differing terrain planes.

The 55 mm visual lowering is **speed dependent**, not a permanent idle offset: `moving = clamp(speed / .65, 0, 1)` and the target is `-.055 * moving`. The retained `flat-arrived` observation already has only -0.001652 mm of lowering, yet sole-plane errors remain 7.681–10.973 degrees. Removing the walking offset on the premise that idle uses 55 mm would be an incorrect repair.

Settled-idle computational reuse is a separate, feasible optimization. It can preserve the existing evaluated pose while avoiding repeated IK, provided support remains actively checked and the eight cached leg poses survive `reset_bone_poses()`. It will not by itself make that pose bear weight more convincingly.

## Measured provenance and limits

The frozen source root read here is `/tmp/orom-fauna-recovery-40da3e340e53/orom-fauna`. The old full-main and profile observations below used the earlier `eed140…` goat. The actual mesh02 contract proves that the named rest/bind transforms, sole anchors and 64 bottom-ring vertices are unchanged in `d076d4…`; those particular geometric invariants therefore transfer. This is not a new mesh02 motion/render measurement.

| Input | SHA-256 |
| --- | --- |
| Frozen `game/fauna_quality_gait.gd` | `24b27b20d0794064aa832c47d69872add8be9fed762b07d52a91ba08e288c0c2` |
| Frozen `game/rural_goat.gd` | `875c9f1adce764b330532e4a72ab15b4315d6b8b8be387fe672b67b809931dc6` |
| Mesh02 `tools/build_rural_goat.py` | `a5ceea90004057bc550dc3c363ea4cdf22373cba87b8bb65a0672c5625ba0855` |
| Actual mesh02 `assets/rural_fauna/goat.glb` | `d076d4f2072a6c32d0f3935b93c7a3fac8bf697f3b2a88449026a433d5b03036` |
| `/home/agent/orom-fauna-03-evidence/contract-candidate02.json` | `b1ea6a58a5892844275f37f31649305fcfcdc2877f10d115b8e6c503a42d1153` |
| Frozen-root `build/fauna-quality-after-all-candidate05.json` | `12335066906782da0806afa7dadd35dd6dd67da71fbd3b4bf248410d9f693dfa` |
| Frozen-root `build/fauna-quality-profile-after-candidate03.json` | `480618455d7fbab6564a997cb290f0e77b951f60b256b2f9355d560b791fca69` |
| Recovery evidence `next-grounding-readonly/grounding_diagnostic.json` | `5bc0f255d7f74bdf4f7b60e8943ef618bd9788d974842c52a593400fbd656992` |

The source functions inspected are `setup`, `pose`, `_solve`, `_lowest`, `invalidate_contacts`, `foot_positions` and `diagnostics` in the gait, and `_process`, `animate`, `_turn` and `muzzle_position` in the goat. The actual export contract includes decoded global joint matrices and evaluated rest-bearing positions. The calculations below use the authored decimal dimensions; decoded float differences are below the displayed millimetre precision.

## What the existing observations establish

In full-main frame107 (`flat-18`, `pasture_01`), the left front/rear sole planes differ from their measured local support planes by 25.540/25.516 degrees. Their lowest bearing clearances are -1.176/-1.168 mm, while the opposite ends reach +60.641/+60.633 mm. Both highlighted moving feet have `runtime_stance=false`; this is edge proximity during motion, not proof of a fully planted idle sole.

In frame137 (`flat-arrived`), all four runtime stance flags are true and lowering is effectively zero. Sole-plane errors are 7.681, 10.973, 7.868 and 10.772 degrees; maximum bearing clearances are 21.266–29.389 mm. The scene's nominally flat route is actual Layout terrain, not a guaranteed single mathematical plane. These observations do not uniquely separate the contributions of local terrain curvature, model tilt, capsule/root height, knee-pole choice and the second clearance solve.

The source explains why the current acceptance can allow this appearance. `_solve` targets a sole-centre point without a sole-normal constraint. `_lowest` then checks a conservative rectangle, and a second solve raises the target if an edge is below the selected plane. Raising the centre does not flatten the hoof; it changes the lower-leg angle again. Touchdown admission constrains minimum corner clearance and XZ proximity, not sole-plane angle or supported area. These mechanisms are established in the source; renderer skin submission lag and shadow-only causation remain unproven.

## Exact feasibility of a flat sole

For a front leg, authored model-space rest coordinates in metres are:

| Point | X | Y | Z |
| --- | ---: | ---: | ---: |
| Hip `H` | -0.185 | 0.690 | -0.390 |
| Knee `K` | -0.185 | 0.320 | -0.355 |
| Sole centre `S` | -0.185 | 0.003 | -0.413 |

The other three legs have the same segment geometry after their X/Z offsets. The upper length is `A = hypot(.370, .035) = .371651719 m`. The knee-to-sole vector is `(0, -.317, -.058)`, length `.322262316 m`. Its component along the rest sole normal is `c = -.317 m`; its tangential length is `r = .058 m`. Its angle to the downward normal is 10.368455 degrees. These quantities are invariant under rigid lower-bone rotation.

Let `N` be a requested unit support normal, `q = S - H`, `h = length(q - N * dot(q,N))`, and `w = dot(q,N) - c`. If the sole must be flat, varying its yaw can only put the knee on a circle of radius `r` centred at `S - c*N`. A rotation-only upper bone reaches a sphere of radius `A` centred at `H`. The two can intersect only when:

```text
sqrt(w*w + (h-r)*(h-r)) <= A <= sqrt(w*w + (h+r)*(h+r))
```

For unrestricted three-dimensional bone rotations and unrestricted sole yaw, this is also the circle/sphere intersection condition. Realistic joint and hoof-yaw limits can only reduce that feasible set. If hoof heading is fixed as well as the normal, the knee is a single point `K = S - R_lower * v_rest`, and its distance from the hip must equal `A`; there is no free yaw to use.

### Nominal flat foot while changing only visual body height

This is a mathematical configuration, not a new native pose: fixed nominal sole XZ, a flat sole, no change to segment lengths, anchors or collision. At zero lowering the hip is 687 mm above the sole and horizontally 23 mm from it.

| Additional visual lowering | Possible hip-to-knee distance with flat sole and unlimited yaw | Flat sole plus the same centre feasible? |
| ---: | ---: | --- |
| 0 mm | 371.652–378.762 mm | Yes; authored rest is one solution |
| 1 mm | 370.656–377.786 mm | Yes, only with substantial hoof yaw at this exact XZ |
| 5 mm | 366.674–373.880 mm | Yes with unrestricted yaw; not a promise of an anatomical pose |
| 7 mm | 364.683–371.927 mm | Barely within the unrestricted set |
| 10 mm | 361.697–369.000 mm | No |
| 30 mm | 341.797–349.515 mm | No |
| 55 mm | 316.938–325.248 mm | No; the upper bone is still 371.652 mm long |

The unrestricted-yaw lowering limit at that exact nominal XZ is **7.282479 mm**. Limiting hoof yaw to plus/minus15 degrees reduces this idealized height allowance to **0.122872 mm**; a 30-degree limit gives **0.483348 mm**. The near-straight authored rest is close to a geometric boundary. These small numbers are not suggested runtime tolerances: they demonstrate why an arbitrary height adjustment cannot be hidden in axial twist.

At55 mm lowering, optimizing the knee swivel and lower-bone twist while retaining the same sole centre still leaves a theoretical minimum sole-normal error of approximately **13.763 degrees** in this idealized configuration. A pole-only change therefore cannot guarantee a flat result. For a flat sole to be reachable at that lowered height, its tangential distance from the hip must instead lie between **139.231 and255.231 mm**, before anatomical yaw limits are applied.

### Why removing walking lowering is not a general correction

The current ahead term is `.66 * .68 * .48 = .215424 m`. In a planar, future-aligned landing configuration this gives a sole Z offset of approximately `-.238424 m` relative to its hip, including the nominal -23 mm offset. With zero lowering and the existing1 mm reach margin, the maximum available horizontal reach at a687 mm vertical separation is only **90.337 mm**. That landing would require a hip-to-sole distance of **727.197 mm**, beyond the allowed **692.914 mm**.

In the same idealized landing, position-only reach requires at least **36.397 mm** of body lowering. A forward-facing flat sole at that leading location would require approximately **45.081 mm**. In contrast, the foot directly under the nominal hip needs the near-zero-height configuration. A single constant height cannot satisfy both throughout the stance cycle. Shortening a stride, changing landing timing or fitting body pitch/height must be evaluated as a coupled contact design; none follows from simply setting the current lowering target to zero.

## Bounded contact options for later implementation

### 1. Fit an actual flat idle stance where it is feasible

Keep the real capsule, position, yaw, durable rows and world anchors intact. For each desired sole orientation, compute the required knee point from the unchanged rigid lower segment. If `H0` is the hip before a candidate vertical visual trim and `K` that required knee, a hip-above-knee solution needs:

```text
horizontal_squared = (K.x-H0.x)^2 + (K.z-H0.z)^2
trim = K.y - H0.y + sqrt(A*A - horizontal_squared)
```

Reject a negative square-root argument. Four legs require compatible trims; four different terrain normals and heights generally do not admit one common exact trim. Existing pitch/roll can be considered in a bounded fit, but it introduces body and head motion and does not guarantee a solution. Do not move a planted world anchor to manufacture agreement.

On an ideal level plane, all four nominal legs agree. With the current target centre4 mm above the plane and the rest centre3 mm above the visual origin, the desired net visual origin is **1 mm above that plane**. Equivalently, the trim is `plane_y + .001 - body_y` when the initial model origin is zero. If a native root happened to be3 mm above the plane, the corresponding visual trim would be -2 mm. That root value is an example, not an asserted native measurement. This gives a concrete calibration to test without changing any bone, bearing point or physical collider.

A future implementation should disclose a small finite idle-trim limit, actual per-foot feasibility residuals, rejected fits and sole normals. It must retain the existing live-support checks and first finish normal stopping/settling. No proposed fit is accepted merely because its centre passes the old reach tolerance. If no common bounded fit exists, keep the result explicitly imperfect rather than force bone translation, stretch, sink the capsule or relabel it flat.

### 2. Treat walking orientation as a constrained problem

Where the circle/sphere condition admits a realistic solution, choose the solution closest to the previous planted heading and an anatomical knee pole, preserving rigid segment lengths. Where it does not, retain truthful rolling/edge contact or plan a genuinely reachable next step. Predicting reach and arbitrating corrective steps across feet can prevent unnecessary simultaneous lifts, but neither creates an absent ankle degree of freedom.

A new independent ankle joint would change the retained rig. Procedural per-hoof deformation could supply independent orientation without another bone, but it would add a new runtime geometry contract: the current lower-bone-only contour observers would no longer represent the final rendered hoof. It also needs an attached pastern transition, normals, per-animal isolation and actual corrected-vertex contact proof. That is not a small compatible substitute and is not proposed for silent inclusion in the current frozen mesh package.

### Body, head and water are separate constraints

The existing height adjustment moves `_model`, not `CharacterBody3D`; the physical capsule remains radius.23/height.92/centreY.47. A visual-only fit does not change collision or prove torso clearance. It moves the neck, head and muzzle with the model, so it can change real bank contact and grazing appearance. The drinking feedback acts through neck rotation using the evaluated muzzle, and must be observed again after any body fit. Keep the muzzle marker, water-contact criteria and all original tests unchanged. Do not assume the mathematical flat-idle solution covers slopes, grazing, drinking, turns, streaming re-entry or fleeing.

## Settled-idle work that can be reused independently

The existing profile's `near-idle` sample contains60 observed render intervals over5.086561 wall seconds. All four bodies remain at exactly the same recorded positions in state`rest`, with lowering0. Their cumulative counter differences are:

| Counter | Four-goat increment |
| --- | ---: |
| `pose_calls` | 240 |
| `solves` | 1,920 |
| Support `rays` | 560 |
| `touchdowns` / `contact_resets` | 0 / 0 |
| Inclusive `solve_total_usec` timer | 46,496 microseconds |

That is eight solves per goat per observed interval, while pitch changes only about1–1.5 microradians across the sample. The timer includes gait/support work and scheduling; it is not isolated CPU time or a forecast of device FPS. The sample proves redundant settled work, not the amount of future end-to-end speedup.

A conservative fast path can retain four upper/lower local pose rotations and the evaluated model transform after a fully settled pose. Since `animate()` currently calls `reset_bone_poses()` first, a cache hit must either restore those eight local rotations or be paired with a reviewed selective reset of non-leg bones. Simply returning early would restore straight rest legs while reporting old planted feet. Continue neck/head/gaze/tail/ear animation independently.

Use the fast path only when all four contacts are ready, supported and settled; no foot has a swing or pending correction; speed is below the existing idle boundary; travelled distance and actual body/rig/parent transforms are unchanged; and model pitch, roll, lowering and anchor settling have converged to a deliberately bounded tolerance. Preserve existing diagnostic meanings and count cache uses separately from actual solves.

Support validation must retain the existing pose-triggered timer thresholds: .10 seconds near, .28 seconds mid-distance and .50 seconds farther away. These are not guaranteed maximum wall-time gaps: a delayed pose also delays its query. Cache a support collider identity/weak reference and the relevant transform/shape identity when a real query succeeds. Reuse is invalid on missing/replaced/disabled support, changed support point/normal or collider transform, a due query that fails, body motion or yaw, floor loss, changed parent/model transform, a new swing/correction, explicit contact invalidation, visibility return, streaming/body recreation or authority/replica transition. A terrain shape can change while its node survives; collider identity alone is insufficient, so timed physical queries remain necessary.

Do not skip physical movement, manager needs, hazard decisions or authoritative contact polling. Keep the manager's observer union; a distant host camera must not suppress a near remote observer's contact work. Hidden-body behavior must retain its existing no-query rule and visible re-entry must reacquire measured support. A resumed movement must use the actual distance accumulator, not consume hidden travel as a synthetic touchdown.

## Existing acceptance required before a product change

Preserve all ten original controller gates, their bounds and their QA sources. Contact-sensitive checks are particularly relevant:

| Existing gate | Constraint a new fit/cache must preserve |
| --- | --- |
| `motion` | Native flat/slope idle and walking; supported soles; planted XZ error below25 mm; stopped low-contact motion below3 mm; no suspended stopped hoof |
| `flee` | Actual fixed24 simulation at24–36 m observer range; continuous2.2 m/s behavior; no contact resets; real touchdowns; reach below140 mm, stance XZ below55 mm and penetration above-18 mm |
| `turn` | Actual fixed15 heading change; same15 bones/64 bearings; at least one genuinely bearing foot; reach/stance/penetration bounds; every emitted callback matches a supported evaluated sole |
| `lifecycle` | Remove hoof support while a centre pad keeps the capsule supported; invalidate old locks; rebuild the opposite slope; hidden travel/re-entry; reject a removed planned landing and later resume genuine hooks |
| `fauna`, `world`, `recovery`, `behavior`, `audio`, `session-save` | Existing identity, schema, physics, navigation, need/arrival, sound and persistence contracts |

The unchanged actual-main capture must retain real flat/slope motion, grazing, bank drinking, refuge with its original80-frame gate, night/rest, far/near continuity and original audio retirement/source checks. The new herd/vehicle gates remain additional checks, not replacements.

The old minimum-edge/centre criteria do not prove a flat planted sole. A future change needs additional actual16-bearing-vertex normal/clearance evidence on level idle and controlled slopes, truthful per-foot fit/correction diagnostics, and a paired settled-idle work observation. Preserve original thresholds. This review supplies equations and candidate boundaries; it supplies no new native PASS, rendered art approval, all-pose clearance, handset FPS or perceptual weight claim.
