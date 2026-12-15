# Resident activity props · OROM 0.5

## Runtime behaviour

`game/resident_activity.gd` attaches a finite prop controller to each of the six
existing residents. Their utility AI, route finding, room allocation, social
avoidance and fishing/swimming decisions remain in the existing living world.
The controller waits until the resident has finished the route and stopped, then
shows a tangible handheld object for the selected activity. Walking, danger,
shelter or a different activity releases the contact pose and stows the prop.

Phone users hold the same original blue handset geometry as the playable phone.
A single shared 96 × 192 texture supplies a small original decorative home screen;
it is not a second simulated player phone, invented message conversation, or
additional render viewport. Resident phone meshes use the ordinary world layer,
so the player's real camera can photograph them. The authored texting animation,
right wrist contact, restrained finger curl and a resting left hand cooperate.
The handset follows the resident's actual facing and blends to the pocket.

Anglers hold an original tapered 2.34 m carbon rod with cork grip, ferrules, guides,
reel, moving crank, a finite nine-point line and a gently bobbing cork float. Both
wrists and curled fingers have explicit world contacts. The hand positions are
within the actual rig's reach: the first render exposed an overextended right
arm, so the hold was raised and brought closer to the body. The line follows the
actual pole tip and float; it updates at 20 Hz and reacts to the waterline. No
fish capture, reward, inventory, or fishing mini-game is fabricated.

A swimmer in the casting lane immediately retracts the visible line and float.
The existing AI still decides whether to warn, move, change activity or seek
shelter. This prop safety check does not teleport a resident or override their
navigation. Poles can stay held while the water is occupied.

## Bounds and integration

The production integration adds one controller to every existing resident:

```gdscript
var activity = preload("res://game/resident_activity.gd").new()
resident.add_child(activity)
activity.setup(resident, game.player)
```

`automatic` defaults to true. Isolated QA can set it false and call `tick(delta)`.
The controller reuses its already created props on subsequent activities. Phone
activity begins inside 28 m; rod activity inside 32 m; fine line and float stop at
23 m. Mesh culling bounds are 20–32 m and props cast no extra shadows. There are
no additional viewports, always-running phone apps, render cameras or audio
sources. Geometry is original runtime authoring in this module and
`game/phone_model.gd`; no downloaded asset or external service is involved.
Original generated rod, float and small screen artwork are CC0-1.0. Human mesh
and animation provenance remains in the existing character manifest/notices.

`CharacterVisual.set_driving_pose(right, left, weight, grip_strength=0.72,
grip_bases=[])` retains its existing three-argument contract and also supports a
generic two-hand contact with explicit wrist bases. Finger targets are bounded,
rest-relative rotations blended over the authored pose. Bone poses reset before
each animation sample, so curls do not accumulate. The phone turns the right palm inward around the case and opposes the thumb
behind the glass; its unused authored left forearm is solved down beside the body
so it does not cross the close phone camera. A native full-player capture caught
an initial thumb occlusion that a wrist-only test had missed. The corrected
right wrist is at phone-local (0.034, -0.083, -0.045); the actual phone screen
remains clear, with the forearm below and beside it.

## Evidence and limits

`qa/resident_activity_test.gd` executes the actual resident mesh, animation and
skeleton in Godot 4.5.1. All 18 checks passed: deferred creation while walking,
real phone mesh and visible layer, wrist contact, authored phone clip, correct
facing, resting left arm, urgent stow, rod/reel/line/float, both hand contacts,
actual curled finger positions, pole/line continuity, swimmer exclusion,
resumption, distance culling and finite prop reuse. The two measured finger tips
were 2.97 cm and 2.95 cm from the shaft axis. The left phone wrist was at 0.874 m
while the phone centre was at 1.321 m, away from its touch surface.

`qa/resident_activity_capture.gd` renders four real views in the playable scene:
`build/resident-phone.png`, `resident-phone-back.png`, `resident-fishing.png`, and
`resident-fishing-grip.png`. Activity states and inspection cameras are arranged
for repeatable visual review; these captures do not by themselves prove that an
NPC autonomously chose the activity. Existing living-world/resident tests remain
responsible for those decisions. Local rendering is Compatibility/OpenGL on
llvmpipe and is not an A35 frame-rate measurement.

These are contact-correct procedural additions to existing authored motion, not
new professional motion-capture clips. Fine finger deformation varies by human
mesh. The fishing prop does not include a cast/reel mini-game or simulated fish
catch, and the resident screen is a decorative offline prop, not a private
messaging simulation. The larger autonomous NPC feature list remains subject to
the living-world checkpoint and its stated limitations.

`qa/phone_hand_test.gd` adds 16 real imported-rig checks for that visual regression.
The full player, copied first-person arms and a resident are evaluated at two
headings. Wrist contact error is below 0.2 mm in these fixtures; the foremost
digit sample remains about 12 mm behind the phone origin, while front glass is
at +4.3 mm. The left arm stays beside the hip, and pocketing releases the solver.
These geometric checks complement the inspected full-player capture; they are
not a guarantee of zero skin intersection in every animation or camera angle.
