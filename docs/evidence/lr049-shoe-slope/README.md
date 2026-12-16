# LR‑049: graded planted shoe fit

**Source checkpoint only: acceptance is pending a matched native witness.**
Approved baseline: `bc4d4c0d493da16959023bafc352112264408500`, PR #43.
Keep that calibrated flat-ground gait and all assets, action clips and
locomotion code unchanged.

The stock near-NPC foot solve places ankle height but restores the authored
foot basis. In an offline source scan the six existing Rocketbox rigs'
mid-stance shoe-up markers were generally 1–6° from flat but 16–25° from
20° slope normals, including longitudinal and lateral directions. The
native test checks that the continued gap is actually observable after the
original Godot solve. This source scan is not an actual screenshot.

## Boundaries

Only a locally authoritative dry NPC for which #43 already supplies
a ground speed can use the fit, and only without a competing action.
The same current ankle collision hit supplies the support normal for stationary ground only. Only
the known interior of walk/stroll stance or a quiet stand is eligible;
near-flat/steep planes, swing, run, player, water, chair/driving and LAN
replica poses keep the original behavior. A minimal orientation rotation
is limited to 14°, fades out near the steep cutoff, and falls back safely
for an invalid rig or implausible support point.

The foot-local box bounds (.084 to .108 down, -.080 to .222 forward and
±.071 lateral) include the low, heavily foot/toe-weighted bind vertices
sampled from all six original rig GLBs. It conservatively approximates
a physical sole rather than copying geometry into the runtime. Compare
its projected minimum along the hit normal before and after rotation;
compensate in the existing ankle-height IK target with at most 28 mm
vertical trim, or decline the fit if a larger upward trim would be needed.
This is preservation of **relative clearance** against the local support
plane, not collision-free full shoe deformation on arbitrary stairs or
proof that the stock flat solve has collision-free soles. The rotation,
trim and rest geometry are bone presentation only; no casts, pose locks,
asset or solver tick additions. Original movement and collision stay in
their own scripts.

## Reproduce the matched witness

Provision and import the same original assets in both exact source
checkouts. Copy only this QA into base. Use Godot 4.6.3 and fresh
out-of-tree HOME/XDG directories, with identical scripts and inputs:

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path . --script res://qa/npc_planted_sole_test.gd
```

The `OROM_NPC_SOLE_ORIENTATION` record is native CPU skeletal readback
using the original Actor/representations at real fixed floor colliders.
Compare physical traces and protected pose digests across copies. The
witness reports local-plane shoe-envelope clearance and angles, not a
render of mesh vertices. Android visibility, complete sharp-edge shoes and
phone performance are outside this witness.

Primary API references: [Godot 4.6 Skeleton3D](https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html),
[Basis](https://docs.godotengine.org/en/4.6/classes/class_basis.html),
and [PhysicsDirectSpaceState3D](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectspacestate3d.html).
