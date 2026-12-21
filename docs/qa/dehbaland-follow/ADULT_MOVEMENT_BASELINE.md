# Adult movement follow-up, unmerged

The accepted school baseline `37d9b1f` still activates adult walking at the speed observed during the first rising movement frame, then retains a low custom clip rate. On the original near rigs the underlying CharacterBody was grounded in 295/295 samples for each test participant. These are fictional exemplars using the original game meshes and native collision.

| Rig | Category | Actual walk speed | Persistent clip rate | Median low-ankle drift | p90 |
| --- | --- | ---: | ---: | ---: | ---: |
| F01M01 | 37-year-old adult | 1.224 m/s | 0.55× | 0.474 m | 0.477 m |
| F01M02 | 34-year-old adult | 1.176 m/s | 0.55× | 0.405 m | 0.409 m |
| F02M03 | 67-year-old elder | 0.805 m/s | 0.55× | 0.188 m | 0.188 m |

This is a tooling baseline, not sole contact, a matched Rockstar metric, or a handset result. The reproducible [native diagnostic](adult_stride_review.gd.txt) follows the same near-bone proxy used for the measured pupil correction. It performs a controlled 40 m straight flat native walk, reports low-ankle displacement, and does not modify the actor, world or timetable.

**Next separate task**: calibrate travel at 1× independently for each of the three adult/elder rigs, with position-derived cadence and existing actual animated speed. Allow slow gait for elders. Repeat on varying grades and 45°/90° corners, align far/near gait continuity, and confirm no prop-hand/near interaction/walking-through-door regressions. Then evaluate real market, clinic and orchard pedestrians using the unchanged stock entry. Avoid importing the existing pupils' numbers, changing pedestrian speed or adding new physics bodies. Child calibration and route branches remain independently mergeable.
