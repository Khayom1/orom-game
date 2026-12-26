# Astra natural entry review — rejected experimental candidate

This branch is **QA research only**. It does not change playable boarding,
exit, saves, vehicle authority, Android exports or the release candidate.
The user requested rejecting non-natural movement. The existing full-world
motion gate still rejects the instantaneous seat transition; no APK is built
from this research.

## Source and review method

- The original Opel near pack contains four independent, authentic authored
  door pivots. The project already has a staged animation reference
  (`prototypes/astra_studio/evidence/entry.mp4`, 4 seconds). It is not a
  capture from the current running game. The original source door wheel and
  adjacent-door BVH sweep passed 286/286 sampled comparisons.
- The actual native detailed wheelbase-centred mesh and imported game
  character are instantiated in the Godot test. Each cabin mesh surface is
  converted to a test-only collision shape. The existing staged chair-motion
  sequence is compared with a modified, continuous version using the game's
  real 2.9-second chair animation, sequential leg movement, earlier arm
  placement, measured seat endpoints and a guarded two-bone solve.
- This is a sparse joint-sphere clearance probe, not exact skinned-mesh
  collision proof or an optical gameplay test. Source seat upholstery and
  headrest overlap with joint spheres even in the existing native seated
  baseline, so these are recorded separately and NOT silently waived.

## Observations

The first attempt to evaluate the original studio sequence with the game
avatar's default animation blending left the hips at standing height until
the last frame, causing a 0.326 m head jump. Sampling the actual manual
animation with explicit zero blend eliminated that evaluation error. The
original open-door entry then had a maximum tracked joint displacement of
0.0286 m per 60 Hz sample but still passed limb spheres into steering/trim.

The exploratory candidate has a maximum tracked joint displacement of
0.02993 m per 60 Hz sample, no degenerate or non-finite IK solve in the
verified selected run, and a 0.000374 m pelvis endpoint gap to the real
seat pose. The final ankle/knee targets are within millimetres of the
evaluated native cabin-foot pose. Initial right-calf hard intersections
were reduced to two of 235 samples; those still intersect the actual
steering leather/column. Left forearm and seat/headrest sphere contacts
remain. Tested alternative knee timing, foot progression and local biases
did not eliminate every hard contact. Some earlier experimental timing
choices produced non-finite IK and were rejected; the candidate now checks
finite inputs and handles degenerate direction/pole cases.

**Strict gate: 4/5, rejected.** Continuity, valid IK and endpoint
registration are progress, not clearance certification. Do not connect the
prototype to production or distribute it as a completed entry animation.
A production implementation additionally needs motion from the true exterior
standing pose, actual hinge swing with obstruction checks, authentic exit
motion, safe interruption, protected seat/save/peer authority, and real
rendered review. The Corolla, BMW, Porsche and converted traffic models
have merged body doors or lack confirmed independent pivots, and require
source-model-specific articulation work.

Reproduce the selected conservative rejection locally with the pinned
Godot version and imported original assets:

```sh
godot --headless --path . --script qa/veylroad_astra_entry_pose_probe.gd -- --candidate
```

The nonzero exit is intentional until all required gates pass. No external
asset or music was added, and no player saves were touched.
