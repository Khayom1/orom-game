# Actual water locomotion — LR-004

The former main-scene shoreline reproduction entered a swim flag but kept the
body upright, with the evaluated head0.867m above the lake. That observation is
retained in `build/swim-before-render.json` and its24 live scene frames. It was
not accepted as credible swimming merely because the mode and lateral motion
worked.

## Integrated physical and animated behavior

`SwimMotion` samples the local water surface, true water bed and supported feet.
Entry requires at least1.24m local depth and0.94m immersion; exit has separate
1.03m/0.66m thresholds to avoid mode flicker. A real dry supporting deck or rock
does not become swimming just because the terrain underneath contains water.
Shallow channels remain supported wading. The main scene supplies true bed
height separately from bridge-aware walking height.

A bounded damped buoyancy spring changes velocity through CharacterBody's
collision solver. Its small target-rate feedforward prevents the face dipping
below the surface when an idle swimmer begins a stroke. No locomotion position
teleport, invisible support plane or deep-water floor walking is introduced.
The actual capsule and imported skin share the same hip pivot, evaluated body
heading and smooth inclination. The camera follows the evaluated head.

`SwimPose` coordinates a breaststroke-like reach/sweep/recovery with an original
procedural leg kick; idle water uses upright sculling and a small leg motion.
Two-bone solves preserve the imported limb lengths. These are authored
procedural motions, not newly acquired motion capture. Actual measured palm
orientation is shared with the corrected held-object system.

The phone pockets through its existing reversible gesture on deep-water entry.
A held finite stone is retained; the free arm continues its stroke, and a throw
still requires explicit input. Nearby ripples and water audio events originate
at evaluated hand contacts on the local surface instead of underwater feet.
The gesture and event integration preserves pause/input/ownership contracts.

NPCs and remote guests use the same physical/presentation model. Replicas do not
integrate their own buoyancy or move authoritative positions. Actual two-process
transport and the local elevated-water fixtures are detailed in
[NPC_SWIMMING_LR004.md](NPC_SWIMMING_LR004.md).

## Concrete verification

| Gate | Observed result |
| --- | --- |
| Native shoreline physics and imported skin |35 checks; two collidable basins at water0m and80m, actual forward/right-mouse turning/release/return input |
| Head clearance | Moving0.093–0.096m; idle0.186m; idle-to-stroke minimum0.1016m |
| Camera and continuity | Idle eye0.251m above water; maximum physics step0.03917m; one entry and one exit per route |
| Capsule and limbs | Actual90-degree turn keeps skin/capsule axis dot above0.999; limb-length discrepancy under2mm; deep water has no floor contact |
| Surface events |76 evaluated contacts at the actual0m/80m planes; no deep-water ground steps |
| Retained rural water |28 checks including0.42m shallow stream, raised dry decks, water under bridges, real hand reach, obstruction and water removal |
| Full assembled-scene AFTER render |11 route/view/pose checks,24 PNGs covering shore, wading, entry, moving stroke, turn, idle tread, return and dry land |
| Final skin pose in rendered scene | Moving pitch1.16rad and head0.0945m above water; idle pitch0 and head0.1861m; all inspection lenses pass physical visibility checks |
| Actual full-main phone/stone integration |14 checks; a held Android-style joystick survives automatic pocketing, focus still clears stale input, finite stone contact error0mm, free arm span0.574m and explicit launch12.169m/s |
| NPC / actual LAN |27 local NPC checks and61 real ENet checks across two complete main scenes; all original51 networking checks retained |

The main-scene image sequence starts with one disclosed shoreline placement;
all subsequent travel and turning use normal input. Traversal is simulated
without drawing between the named live rendered segments. The fixed60Hz
simulation and silent PNGs are not performance or auditory acceptance.

Initial failed tests and captures are preserved. A keyboard-look fixture first
omitted the actual right mouse button; it was corrected to use the same input
gesture as gameplay. A real buoyancy transition failure led to the spring/feed
forward fix, not a relaxed water-height tolerance. The retained rural float
target assertion uses the new draft with its unchanged6cm error bound and
unchanged swimming speed bound. A separate full-main phone/stone gate first exposed a real input ownership bug:
automatic non-focus pocketing cleared the held forward command at the water
boundary. A longer route produced the identical stopped position, proving it
was not a traversal timeout. Focus changes now clear owners; ordinary prop
draw/pocket preserves them. The final14 checks exercise actual screen-touch
movement through water, focus cancellation, ownership and explicit release.

All local native/render checks use official Godot4.6.3 with executable SHA256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
The rendered BEFORE/AFTER images were independently inspected; the body now
lies near the surface while moving and treads upright when stopped. Opaque
water hides most submerged legs in those images, so the leg solve evidence is
numeric rather than a claim of visible underwater art. OpenGL skin exposure
remains harsher than the native Mobile renderer; this does not establish final
character art, A35 frame rate or subjective swimming sound quality.

Exact-source Mobile/Android export and regression acceptance are required in
the checkpoint workflow. No physical Galaxy A35 or two-phone Wi-Fi result is
available. LR-005 auditory acceptance remains pending because the video review
tool explicitly reported that this model environment cannot receive audio.
