# LR‑049: graded planted shoe fit

**Integration hold: native motion improvement witnessed; full clearance comparison failed.**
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

## Native disposition: hold, not accepted

First pair ran on native Godot 4.6.3 at 60 Hz. Both scripts correctly
failed the uphill observation count because the witness then sampled
walk frames only. The diagnostic repeat counted the independently
identified stroll support windows and reported the actual clips. The
authored uphill clip really was stroll on 278–280 of 280 retained frames
per rig. No product runtime, threshold, geometry or input changed for
the repeat. Both scripts then passed **11/11** at frame cadence and exited
0 without engine warnings; full acceptance also requires the paired
clearance comparison below.

| Matched native scenario (mean of all six stock rigs) | Original angle from ground normal | Candidate | Exact stance frame pairs |
|---|---:|---:|---:|
| 20° cross-grade walk | 20.932° | 6.953° | 69 |
| 20° uphill stand | 19.174° | 5.194° | 840 |
| 20° uphill stroll | 21.722° | 7.706° | 99 |

Physical traces and all protected pose traces matched on every case.
The protected cases include level gait, steep fallback, run, wading,
replica and the recorded swing window. Max observed paired ankle shift
was 8.136 mm; maximum rotation difference was 13.9802°. Minimum projected
envelope clearance did not worsen in any exact matched pair. The
comparison nevertheless **did not pass**: in two uphill rigs, maximum
envelope clearance of the independently selected near-support cohorts
rose about 54.77 mm, over the prospective 50-mm guard; the maximum
increase of the exact pairs for those rigs was 45.95 mm. One max-increase
matched frame has the envelope approximately 24.2 mm above the plane.
Cohort and paired maxima are shown separately; neither proves rendered
floating or clipping. Investigate contact/appearance at those frames
before considering integration. Do not lower the guard to pass.

- Exact QA witness SHA-256: `642fa650d5f2f0659961dea9c1696753810931d1af1ff611c465ac00cc8ae9f0`.
- Baseline final native log SHA-256: `1d93e35506b31b3ec4ff25a9bff348178c6a9d0eb9a3ede6486e18f56240926b`.
- Candidate final native log SHA-256: `5fe45c33f99f9f335329e582e4fffee49e01abef818c0491b742e2462518ea77`.
- Initial failed observation logs, baseline and candidate respectively:
  `640febd28485cb20dec434c0096b3e78ead9d9f2222c2b6053b358d1e7ef2fa5`,
  `47c197961e9d4e64a87dffdb544ba5dc7f6b93137ccc0443a97ab47af8bf47c6`.

Current disposition: keep the frozen #43 cadence change separate. No
merge, renderer acceptance, real-world shoe contact assertion, or Android
behavior/FPS claim on this change.
