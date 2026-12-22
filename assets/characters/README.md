# OROM: authored people

Seven textured Microsoft Rocketbox humans are prepared for the native game:

| Runtime model | Original asset | Role | Triangles |
| --- | --- | --- | ---: |
| `player.glb` | `Male_Adult_09` | Player in a black T-shirt and jeans | 7,426 |
| `companion.glb` | `Female_Adult_01` | Walker in a pink top and jeans | 8,732 |
| `visitor.glb` | `Male_Adult_05` | Visitor in a walking vest | 7,836 |
| `manizha.glb` | `Female_Adult_17` | Манижа | 8,516 |
| `kamol.glb` | `Male_Adult_01` | Камол | 7,440 |
| `nilufar.glb` | `Female_Adult_08` | Нилуфар | 8,276 |
| `firuz.glb` | `Male_Adult_16` | Фирӯз | 7,064 |

Each has an authored 80-bone skin. They are not generated from capsules or
primitive limbs. The original Microsoft assets and the glTF conversion are
MIT licensed; complete notices are included in this directory. Sources,
commit IDs and SHA256 values are recorded in `sources.json`.

`python tools/fetch_character.py` downloads only the selected files, checks
their hashes, removes meshopt/quantization extensions unsupported by the
target Godot importer, and produces native importable GLBs. Existing NumPy,
Pillow, Blender and Node tools are reused. No downloaded script runs before its
hash is checked. `tools/convert_character_run.py` is adapted from the conversion
project under its included MIT notice.

The animation packs retain their original individual pins. If the mutable Pages
copy differs or is unavailable, the builder verifies the exact v0.1.3 release
ZIP and both original member sizes and SHA-256 values before writing either to
the local cache. It doesn't repin changed inputs, extract arbitrary ZIP paths or
fetch assets at game runtime.

The motion library includes authored breathing, idle weight shifts, looking
around, walking, strolling, sitting down, seated rest, standing up, listening,
phone typing, phone calls, conversation gestures and waving. All characters additionally include the
original Rocketbox neutral running cycle, converted from its FBX source and
retargeted by bone name while preserving each character's proportions. Locomotion
retains only the pelvis's vertical movement; physical movement belongs to the
game controller, so animations cannot walk through collisions. Chair clips
retain the authored backward hip shift (about 46 cm), normalized consistently
across sit-down, seated idle and stand-up. The seat lies behind the standing
foot marker; the caller keeps body facing fixed while a seated camera turns.
Loop endpoints are matched and transitions crossfade in the engine.

The gameplay renderer adds restrained blinking, gaze and breathing, plus
analytic two-bone arm IK for taking, carrying, placing and throwing a stone.
Ground-level interactions lower the hips and bend the knees while leg IK
keeps the sampled foot contacts planted; water touch uses the same reach system.
These interaction poses are procedural additions to the authored skin, not
motion-capture claims. Gestures cancel when the player moves. Animation does
not change the physics body's position.

`player_arms.glb` is a filtered copy of the player's actual skinned hand and arm
triangles (2,195 triangles; a 183 KB GLB). It uses the same external textures and the evaluated body bone poses;
it does not load a second animation library. In first person the complete body
casts a shadow while its head and torso are excluded from camera rendering.
The full model returns for third person. Only six facial morphs are retained,
and all textures are limited to 1024 pixels with mipmaps. Generated binaries and
textures are build outputs; nothing is fetched by the running Android game.

Runtime API: assign `model_index` (0–2) before adding `character_visual.gd` to the
scene, then call `update_motion(delta, velocity, sitting, in_water, on_floor,
yaw, first_person, exertion)` from the owner's physics tick. `play_action`,
`set_carrying`, `set_gaze_target`, `set_interaction_target` and `hand_transform`
provide interaction hooks. The scene converts the model's native +Z facing to
the controller's Godot -Z facing convention.

`action_event(action, phase)` reports `contact` at 58% of the action and
`finished` at its end. Durations are 0.85 s for pickup, 0.68 s for throw,
0.80 s for placement, and 1.15 s for water touch. Set the target before starting
the action, then attach or release the physical object on the contact event.
Events fire after the current pose and first-person bones are evaluated; a
finished callback may safely start the next action. The caller keeps pebble
targets within actual arm-and-crouch reach: the player is tested at a target
0.80 m forward and 0.26 m sideways (about 0.85 m from the foot marker), with
less than 0.15 m between the hand attachment and pebble at contact.

For seating, the player pelvis rests about 0.592 m above and 0.460 m behind
the standing foot marker; at controller yaw 0 the seat is toward world +Z.
The caller locks the body yaw to the seat facing while camera orbit remains
free. The seated player head is about 1.26 m above the marker. A rock seat's
contact surface should meet the lower body around 0.48–0.51 m above it.

Verification:

- `python -m unittest discover -s tests -p 'test_character_assets.py' -v`
- `godot --headless --path . --script tests/character_runtime.gd`
- `python tools/local_render.py --script tests/character_visual.gd`

The last command creates neutral-light asset inspection views, not gameplay or
device performance evidence. Character rendering and animation still require
visual review in the actual lakeshore, and Galaxy A35 performance needs a real
device measurement. Recorded Tajik voices are a separate audio asset task.
