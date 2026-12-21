# Time original adult walking clips to traveled distance

Baseline: accepted district school build `37d9b1f`. While accelerating, the existing actor chose the `walk` playback rate once. Three existing adult/elder rigs then kept 0.55× even at their expected stable ground speeds. A grounded capsule and a slipping animated shoe are distinct things.

This isolated change affects only the two existing adult rigs and the existing elder rig. The runtime uses horizontal distance moved in the actual tick and each configured stride-at-1×, scaled to displayed body size. It does not change the path, capsule shape, acceleration, slope snap, adult/elder walking speed, student animation, labels, gestures, hand props, story, families, materials, asset sizes, or Android resource list. Adults and elders retain their separate existing physical walking speeds. No content or resolution reduction.

## Native flat movement measurements

Three canonical near rigs. The test samples horizontal travel of each low ankle under the original physical actor; the low window is the bottom 20% of the sampled joint-height distribution plus 8 mm. This is a stance **proxy**, not shoe-sole mesh clearance or friction.

| Existing rig | Normal body speed | Baseline median horizontal ankle travel | Tuned median | Tuned p90 |
| --- | ---: | ---: | ---: | ---: |
| F01M01 adult | 1.224 m/s | 0.4743 m | 0.0468 m | 0.0521 m |
| F01M02 adult | 1.176 m/s | 0.4054 m | 0.0498 m | 0.0564 m |
| F02M03 elder | 0.805 m/s | 0.1875 m | 0.0390 m | 0.0403 m |

Both versions kept 295/295 native on-floor body samples for all three displayed rigs. The optional quantitative `--cadence-gate` rejects any near rig with median above 8 cm or p90 above 10.5 cm in this same flat-track fixture. The tuned diagnostic passed **3/3**. This result is for controlled motion at native desktop speed, with a one-script diagnostic overlay on the compiled game. It is not a current signed Android release or a GTA parity claim.

## Regression protocol

`qa/district_people/adult_motion_regression.gd` uses the same loaded actor in clockwise and negative turns, reversals, a blocking wall, plus a settled eleven-and-a-half-percent slope traversed in both directions. It checks body identity, support, maximum per-tick travel, unchanged neutral idle with the wall blocking progress, and genuine near/far rig swaps. Basket, merchant ledger and clinic clipboard must remain single-surface work props mounted to the original hand. Read the joint in the [final Skeleton3D update signal](https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html#signals), not a pre-modifier physics-tick sample: hand posing changes it before skinning. Run the same fixture against both the baseline and candidate. Add `-- --require-cadence` only on the tuned branch.

Whole-town routine/role QA, physical-device heat and FPS, long real-world slopes, Friends behavior, and any original GTA San Andreas comparison remain separate. The adult work is not combined with the student stride or public school return changes in this branch.


## Matched turn, grade and prop results

Candidate **29/29** and unchanged 37d control **26/26**, both without engine or script errors. The candidate's three extra checks require speed-responsive cadence on the adult rigs. For the candidate:

- All four signed headings traversed for each of four actual adult/elder roles. 3,762/3,762 sampled moving-body ticks grounded on the flat turns; greatest step was 0.02086 m. The settled slope runs each reached their ordinary physical target in both directions: 3,554/3,554 grounded, max 0.00401 m deviation from the analytic support grade.
- Sixteen successful near/far rig swaps. The orchard basket, shop ledger and clinic clipboard remained attached to the final animated native hand joint with one mesh and one surface. The elder still carries no invented prop.
- The solid wall halted the actual civilian at X=0, Z=−3.0144 without tunneling; the walker returned to a neutral idle cycle and did not complete the blocked route.

The stock-37d control is the original sealed PCK SHA256 `c336e9699def547035037fd6c81ed4ed353b1499a8e3bdbd50c1cb2d572ce486`.
The tuned witness reuses the exact authored adult script and replaces only the 37d compiled actor entry in a QA replay; external QA scripts are not runtime. Diagnostic replay SHA256: `80bb5d65c63af26aaa6d5478b67fbd7b6a49cdbae1d17eb16fd1de78ea400cd8`.
