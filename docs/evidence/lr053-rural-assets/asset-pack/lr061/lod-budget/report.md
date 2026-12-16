# LR-066 · Swap sensitivity

56 pairs · 448 matched views · [method and limitations](README.md)

| Set | Pairs | Triangles, near → far | GLB bytes, near → far |
|---|---:|---:|---:|
| baseline | 5 | 11,154 → 1,950 | 610,756 → 84,812 |
| orchard | 10 | 28,452 → 6,618 | 703,244 → 163,252 |
| riverside | 17 | 33,968 → 8,454 | 796,328 → 244,120 |
| stone | 8 | 6,292 → 1,418 | 191,676 → 55,628 |
| timber | 6 | 7,040 → 1,376 | 316,224 → 94,540 |
| props | 6 | 10,048 → 1,480 | 305,448 → 69,776 |
| materials | 4 | 1,904 → 340 | 148,408 → 107,576 |

Material JSON definitions: 2. Unique embedded images: 1. 180,824 image bytes stored across all GLBs; 262,144 bytes at RGBA8 if each unique image is decoded once, excluding mip levels. No automatic deduplication assumed.

![Lowest silhouette overlap for each set](changes.png)

The angle refers to the lowest IoU. The span and RGB columns show independent maxima over all views. Flags identify review cases, not release verdicts.

| Set / pair | Min IoU | Angle | Max p95 at 40 m (px) | Max RGB error | Review |
|---|---:|---:|---:|---:|---|
| baseline/apricot | 0.864 | 180° | 6.20 | 14.62 | span |
| baseline/blossom | 0.847 | 315° | 2.90 | 20.56 | span, RGB |
| baseline/crate | 0.951 | 180° | 0.50 | 16.56 | — |
| baseline/prunings | 0.914 | 0° | 1.12 | 9.33 | — |
| baseline/wall | 0.929 | 225° | 0.96 | 13.44 | — |
| orchard/autumn_poplar | 0.929 | 90° | 2.29 | 10.62 | span |
| orchard/bank_willow | 0.889 | 225° | 7.27 | 10.31 | span |
| orchard/courtyard_mulberry | 0.897 | 45° | 6.67 | 12.78 | span |
| orchard/lane_poplar | 0.928 | 90° | 2.87 | 9.17 | span |
| orchard/leader_pear | 0.909 | 45° | 5.39 | 8.21 | span |
| orchard/old_walnut | 0.920 | 180° | 7.20 | 8.43 | span |
| orchard/orchard_apple | 0.890 | 0° | 4.28 | 7.85 | span |
| orchard/split_pomegranate | 0.895 | 90° | 4.66 | 8.93 | span |
| orchard/spring_apple | 0.885 | 315° | 3.94 | 14.14 | span |
| orchard/training_apricot | 0.834 | 90° | 2.72 | 12.15 | span |
| riverside/boxthorn | 0.808 | 270° | 0.53 | 9.82 | — |
| riverside/cotton | 0.833 | 90° | 0.37 | 13.55 | — |
| riverside/fritillary | 0.858 | 90° | 0.17 | 7.15 | — |
| riverside/gagea | 0.741 | 0° | 0.12 | 9.8 | shape |
| riverside/honeysuckle | 0.730 | 135° | 1.05 | 11.54 | shape |
| riverside/maize | 0.828 | 0° | 0.38 | 8.6 | — |
| riverside/poppy | 0.817 | 270° | 0.09 | 9.23 | — |
| riverside/ravenna | 0.815 | 90° | 0.54 | 8.77 | — |
| riverside/reedbed | 0.776 | 90° | 0.38 | 9.07 | shape |
| riverside/scrub_patch | 0.861 | 0° | 0.68 | 7.8 | — |
| riverside/sedge | 0.783 | 0° | 0.28 | 7.76 | shape |
| riverside/sedge_patch | 0.802 | 315° | 0.27 | 7.51 | — |
| riverside/spring_patch | 0.789 | 0° | 0.11 | 9.87 | shape |
| riverside/tamarisk | 0.873 | 90° | 0.90 | 7.37 | — |
| riverside/wheat | 0.815 | 270° | 0.25 | 9.85 | — |
| riverside/wheat_row | 0.820 | 135° | 0.25 | 10.13 | — |
| riverside/willow | 0.911 | 315° | 2.33 | 8.15 | span |
| stone/border | 0.935 | 90° | 0.32 | 6.61 | — |
| stone/boulder | 0.935 | 180° | 1.00 | 3.89 | — |
| stone/cairn | 0.931 | 135° | 0.41 | 8.3 | — |
| stone/cleft | 0.937 | 315° | 0.87 | 8.8 | — |
| stone/ford | 0.922 | 315° | 0.80 | 7.78 | — |
| stone/gravel | 0.899 | 315° | 0.08 | 5.63 | — |
| stone/shoal | 0.890 | 180° | 0.22 | 7.83 | — |
| stone/verge | 0.914 | 315° | 1.01 | 8.71 | — |
| timber/billets | 0.968 | 45° | 0.38 | 11.98 | — |
| timber/gate | 0.963 | 90° | 0.88 | 6.68 | — |
| timber/hurdle | 0.907 | 225° | 0.72 | 8.92 | — |
| timber/ladder | 0.926 | 45° | 0.14 | 5.48 | — |
| timber/planks | 0.987 | 315° | 0.14 | 8.1 | — |
| timber/trestle | 0.948 | 45° | 0.27 | 4.9 | — |
| props/basket | 0.938 | 0° | 0.19 | 27.91 | RGB |
| props/drying | 0.995 | 270° | 0.02 | 9.15 | — |
| props/grain | 0.940 | 225° | 0.32 | 15.07 | — |
| props/pail | 0.978 | 315° | 0.10 | 22.07 | RGB |
| props/pottery | 0.944 | 0° | 0.20 | 21.2 | RGB |
| props/stool | 0.946 | 225° | 0.11 | 13.58 | — |
| materials/props | 0.966 | 45° | 0.16 | n/a | — |
| materials/stone | 0.869 | 225° | 0.94 | n/a | — |
| materials/timber | 0.900 | 135° | 0.24 | n/a | — |
| materials/vegetation | 0.900 | 270° | 0.16 | n/a | — |
