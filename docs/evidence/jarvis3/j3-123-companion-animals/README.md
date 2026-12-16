# LR-123 C6 · Саг ва гурба · companion animal visuals

First isolated dog and cat slice, sculpted with original procedural
geometry, metric proportions and warm rural palette. Medium yard dog:
elongated muzzle, folded ears, deeper chest, heavier paws. Small
household cat: triangular upright ears, cheek patches, slimmer limbs,
higher curled tail and narrower muzzle. These are fictional visual
profiles, not documented local breeds or size standards. Horse,
chicken, cattle, birds and other livestock remain out of scope. No
external asset, texture, downloaded geometry, or prior species replacement.

## Interface and scale

Each species owns a 16-joint native Skeleton3D: body, head, two tail
joints, and four stable named upper/lower/paw chains. Both LODs use one
opaque vertex-color skin surface; every vertex has one unit bone weight.
One active mesh is swapped without altering the shared pose or skin.
Seams between parts are overlapping stylized shells, not simulated
anatomy or high-resolution morphs.

The visual component exposes set_visual_sample(seconds, gait) for a
finite explicit clock and gait mix in [0, 1], contacts() for the native
posed paw positions and source-only stance/lift flags, and
set_visual_lod(0 or 1). Zero gait is a breathing idle with head and tail
detail. Full gait uses distinct traveling phases, a two-link sagittal
paw solve, level sole counterrotation, stationary stance relative to
the paired nominal host translation, and a Hermite swing with
continuous horizontal handoff. The scene preview only supplies a
clock; the rig has no autonomous process or locomotion. The host must
decide world motion, blended timing and uneven-ground adaptation.
"Paw contact" here means an exact algebraic target on a fictional flat
plane, not measured ground collision, motion capture, actor movement
or anatomical force response.

One Godot unit is one metre, y up, forward −z. Connection is via a
synthetic root ID and an unscaled parent. The functions never move the
root, enroll animals, set controller/ownership, read saves or place
anything in a world. There is no collider, AI, navigation, feeding,
trigger, companion system, networking, fur shader or gameplay.

## Reproduce

Supply the [official Godot 4.6.3 Linux desktop binary](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable),
verified executable SHA-256
f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3.
The standard-library replay builds only in a disposable separate project,
imports, briefly opens the local stage headlessly and runs the native
Skeleton3D/resource/target probes. The build contains no dependency
beyond bundled code and that exact engine.

```sh
export PYTHONDONTWRITEBYTECODE=1
d=docs/evidence/jarvis3/j3-123-companion-animals
python -IB "$d/replay.py" --engine "$GODOT463" | cmp "$d/receipt.json" -
python -IOB "$d/replay.py" --engine "$GODOT463" | cmp "$d/receipt.json" -
```

Optional project-staging writes a *new*, separately openable visual
project; it never overwrites a directory. Optional render-input writes
a new JSON dump of the exact emitted native skin, local transforms
and posed vertices/normals for render_blender.py. The JPG is a Blender
4.3.2 Cycles CPU corroboration of these exact poses, with preview-only
camera and illumination, not a Godot framebuffer.

## Measured isolated result

| Item | Yard dog | Household cat |
|---|---:|---:|
| Metric rest height / overall length | 0.761 m / 1.0912 m | 0.450 m / 0.7696 m |
| Active near / far triangles | 1,412 / 660 | 1,448 / 678 |
| Opaque skin surfaces / bound joints | 1 / 16 | 1 / 16 |
| Gait / idle samples | 289 / 61 | 289 / 61 |
| Minimum synthetic support paws / target clamp samples | 2 / 0 | 2 / 0 |
| Maximum measured IK target error | 0.077 µm | 0.052 µm |
| Max sampled handoff velocity difference | 0.003522 m/s | 0.001682 m/s |

57 controls passed, including inverse-rest native bind matrices, exact
LOD-invariant posed joints, unknown species, malformed startup identity/LOD and bad pose/LOD refusals,
stance and swing windows, floor alignment and budgets. An original malformed starting LOD allocated an incomplete rig and made
inventory dereference a null mesh. Startup now rejects every non-0/1 LOD
and noncanonical fixture identity before creating any children. Invalid
instances have zero bones/surfaces and safely expose the reason; valid
far startup is independently tested. Replays in normal and optimized
Python emit the same machine-readable receipt.

The separate weighted-vertex peer test swept both LODs and mixed gait:
193,629 native bind/pose vertices and 914 planted paw instances, with
worst authored flat floor error 0.07 µm. A deliberately lowered 24 mm
paw-mesh mutation (unchanged joint targets) demonstrates why the paw
surface needs checking independently of nominal joint contacts.
[The independent replay and exact mutation receipt](peer/README.md) are separate
from the visual stage. The peer suite used Python 3.11+ and exact Godot 4.6.3,
and both default/optimized repeats matched.
[Software posed preview](preview.jpg) depicts the native exported meshes.
No physical terrain/AI, stock integration, visible Godot GPU frame,
Galaxy A35 result, APK, CI or release validated.
