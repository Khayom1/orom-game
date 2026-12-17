# C10 detached age-shape and fit experiment

Technical geometry and rig only, with no production art, clothing, facial quality, or animated child walk certified. A neutral approximate age preset is not individual anthropometry or evidence for a person’s exact age. Do not treat the static shape as a completed actor or household.

Source: [official MPFB v2.0.18](https://github.com/makehumancommunity/mpfb2/tree/v2.0.18), commit `d0a32e57a7f915cb2f2b95410e2117648c7bbb7e`. The [pinned split license](https://github.com/makehumancommunity/mpfb2/blob/v2.0.18/LICENSE.md) identifies the relevant authored mesh, targets and rig assets as CC0; the addon program is separate and not embedded. Fitted the stock game-engine rig de novo to the shaped homologous base with independently resolved skin weights. Neutral macro age = 0.1875, using actual age targets, not uniform project asset scaling.

| Observed authoring measures | Age-shaped C10 | Adult control |
| --- | ---: | ---: |
| Base stature, m | 1.312271 | 1.659431 |
| Upper head width / stature | 11.60% | 10.07% |
| Neck base to hip / stature | 32.05% | 33.02% |
| Hip to ankle vertical / stature | 47.46% | 48.00% |
| Separate test capsule height × radius, m | 1.38 × 0.24 | 1.72 × 0.30 |

Scaling the adult to the child’s exact stature left a 16.18 mm RMS vertex difference across 13,380 homologous vertices. This is an asset comparison, not a recommendation for real-world body measurements.

The checked GLB was **933,468 B**, SHA-256 `8fe712732374889af40bd1c62e86a4ba2a945a51ffa07b2cfa74f813c3ae1be4`; the mesh itself is not published with this receipt. Independent native Godot 4.6.3 replay was byte-identical to the original JSON, SHA-256 `f2da8f4862b4b14fcc8e829efd2603cbd6a920ff0e7a9af0230cc9f608d5064f`: 368 passing checks, 53 imported bones, fixed bind-pose sole checks, two knee perturbations, capsule floor and wall over 140 ticks, wall Z 0.959013 m vs 0.960 m limit. Raw solver foot visual offset exceeded 1 mm in 2 of 118 settled ticks, with worst gap 3.37 mm; a visual-only floor correction aligned the soles without moving the capsule. Translation of the detached capsule is **not** an animated child walk. No production project, runtime, world, merge, APK, device or user-specific data.
