# LR130 detached grade-school child body master

One original fictional, fully clothed neutral stylized child, not a likeness nor a numeric age or anthropometric assertion. Bright denim-blue closed pullover with an original saffron stripe, crew collar and roomy pouch, gray-green trousers, flat laced trainers, rounded cheeks with procedural freckles and a small scalloped chestnut groom. The actual front/oblique review identified an initial inherited hem intersection: the finalized child hem is one continuous shell and the closed soft crew collar fitted separately.

- Exact child art rig: 21 semantics and 8 attachment names, all 29 rest locations differ from the adult joint/slot reference. Own original weighted body, proportions, skin, visual identity, and capsule. Local bone segment ratios relative to adult vary about 0.622–0.793; measured child crown 1.292m and visual sole y=.009m above the separate floor datum. Head pivot is 1.081m (versus the adult 1.554m), hips are .655m (vs .979m), nonuniform proportions. +Y up, +Z forward, X positive anatomical left.
- Dedicated separate data-only capsule r=.155m, whole height 1.20m, center [0,.631,.010]. It is not an in-game registered collider and has no effect until a separately approved mounting/fit test. No old model's gait, stride, clips, pose, retained reader, equipment or clothes are copied as qualified fits.
- Runtime-independent GLB actual 388,364 bytes, 6,677 vertices, 10,962 triangles and 23 color primitives. Exact two-mode verification of rest matrix, normalized weights, bounded named attachments, isolated synthetic 3-bone pose, and 12 malformed cases rejected. No embedded motion.
- Blender 4.3.2 exact separate import: one armature/one skin, 21 named bones, all 8 art slots bone-parented; actual neutral front, oblique and head-and-shoulders reviews. These are standalone intentionally modest art photos, not an in-game frame. No children/actors assigned to real roster, no native engine or APK/device, no donor assets or external data. Prior three preserved.

```sh
sha256sum -c SHA256SUMS
for mode in -IB -IOB; do
  python3 "$mode" src/verify_character.py | cmp - evidence/portable-replay.json || exit 1
done
```

In a separate disposable workspace, rebuild exact geometry using `src/create_age_rig.py` then `src/build_character.py`. The PNGs are made from this exact asset using the standalone `src/render_character_blender.py`; rendering bytes may vary independently on a different installation.
