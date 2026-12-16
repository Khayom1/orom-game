# LR-060 · Original sheep and lamb art

This is an **unspawned art package** on [`#40` at `91f4a89b9bd76b03222dabbb6bf5aa4037acbc25`](https://github.com/Khayom1/orom-game/pull/40). There are zero animal or property changes. The new factory only constructs a figure when explicitly called, returns a detached Node3D, and has no process, collision, audio, save, LAN, schedule, graze or movement controller. No downloaded model, texture, image, sound, brand or photo tracing is used. The procedural profile geometry and colors are original to this contribution.

## Regional reference and artistic choices

- The [FAO Hissar entry](https://www.fao.org/4/ah759e/AH759E12.htm#:~:text=HISSAR%20(Gissarskaya)) describes central Tajik sheep with a deep body, short thick neck, hanging ears, a comparatively large rump and commonly dark tan/black coats. Its historical samples put adult ewe withers around 75–80 cm. The art uses these broad regional cues without reproducing a pedigree, exact specimen, coat range claim or exaggerated reserve-fat type.
- [Tajik Institute of Animal Husbandry and Pastures, *Чорводорӣ – Животноводство* 2(18), 2024, p. 5](https://agrodonish.tj/wp-content/uploads/2025/10/%D0%9C%D0%90%D2%B6%D0%90%D0%9B%D0%9B%D0%90%D0%98-2-18-2024.pdf#page=5) reports locally studied proportions and dates from the Hissar-region historical measurements. Its [p. 17](https://agrodonish.tj/wp-content/uploads/2025/10/%D0%9C%D0%90%D2%B6%D0%90%D0%9B%D0%9B%D0%90%D0%98-2-18-2024.pdf#page=17) documents separate lamb-age observations. Do not treat the game's juvenile dimensions or colors as measured lamb ages, veterinary criteria, or a pure-breed standard.
- [FAO Tajikistan livestock overview](https://www.fao.org/tajikistan/tajikistan-at-a-glance/en) corroborates the current local context. No specific in-game village distribution follows from the national numbers.

This hornless adult has a robust body and low, broad rear pad; the lamb has a rounder forehead, finer body, a shorter nose and a much smaller tail. The head profile, legs and barrel are individually sculpted, not scaled copies. In both tiers the ears hang, legs visibly reach the ground and head/neck meet at the shoulder. Near details include coarse wool variations, contrasting ear interiors, small eyes and split toes. The three art palettes (rust, charcoal and silt) are author choices, not labels for distinct breeds or heredity.

## Engine interface and budget

- `Art.new().make(&"adult", &"rust")` or `make(&"lamb", &"rust", true)`; the latter starts far. Use one main-thread factory for shared resources. Unknown stage or coat returns null. Prewarm outside a measured gameplay frame if adopting this package; first use builds both tiers.
- Metres, +Y up, front -Z. The torso, head and four legs are six separate rigid pivots. `set_far()` swaps their shared mesh resources and turns off cast shadows at far range; it does not reparent nodes, change transforms or pick its own distance. No hidden duplicate model nodes. Four distinct mesh objects are used per tier/combination because each leg pair shares one resource. No bones, inverse kinematics, auto-planted walk cycle or slope compensation are implied.
- One shared opaque rough material, vertex colours, no texture/shader load, no per-figure background work. Design caps: 1,800 near / 650 far submitted triangles per animal and six visible mesh parts. The factory caches at most 12 tier combinations (2 stages × 3 palettes × 2 tiers). These are art budgets, not GPU timings or handset FPS.
- `hoof_contact_local(i)` returns the digit-sole center for each transformed pivot in figure coordinates, without modifying terrain or acting as a collision shape. Numeric art and pivot results cannot substitute for a later Main, actual walk/pen and phone visual gate.

## Verified static shape witness

Read back the three Git blobs from the draft and independently reconstructed the exact authored ring profiles and segment formulas in JavaScript without loading Godot. Each row covers one figure; colors do not change topology. Masks use the same 112×84, 67/68 px-per-metre orthographic projection for both tiers, with triangle fill and identical pose. IoU is the area of intersection divided by the area of union.

| Stage | Near → far triangles | Near bounds in metres, X × Y × Z | Near/far mask IoU: side / front / three-quarter | Maximum near/far bounds-corner difference |
| --- | ---: | --- | --- | --- |
| adult | 1688 → 640 | 0.4731 × 0.9126 × 1.2460 | 0.9522 / 0.9514 / 0.9580 | 0.0024 m |
| lamb | 1640 → 640 | 0.3467 × 0.6920 × 0.7610 | 0.9562 / 0.9593 / 0.9752 | 0.0011 m |

All four reconstructed sole minima were Y=0 in both stages and tiers; no degenerate triangles in the independent reconstruction. These static results do not constitute a Godot parser/run, rendered comparison, working hinge test in the engine, physics query, Main activation, or device-performance evidence.

## Focused native test

```sh
godot --headless --path . -s qa/lr060_sheep_lamb_art_test.gd
```

The standalone fixture creates only a synthetic static floor and art figures. Checks cover material/mesh formats, indexed winding, near/far triangle and bounds limits, rasterized silhouettes at side/front/three-quarter views, actual color differences, physical-plane hoof rays, a driven articulation retaining pose through a tier switch, and rejection of unknown stage/coat. It intentionally does not depend on any default world asset. **Independent native result: 65/65, exit 0, no reported warnings or errors.** An independent reviewer retrieved the source and QA by exact tested commit [`975d17c1e064754503fe880c0a1ed438fecf8a4c`](https://github.com/Khayom1/orom-game/commit/975d17c1e064754503fe880c0a1ed438fecf8a4c) and ran only those two files in a minimal private project without autoloads, Main, imports or licensed world assets.

- Godot `4.6.3.stable.official.7d41c59c4`, verified Linux executable SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
- Run from the isolated project parent: `timeout 15 "$GODOT" --headless --path mini --audio-driver Dummy --fixed-fps 60 --script res://qa/lr060_sheep_lamb_art_test.gd`. Require exit 0 and the final `LR060_SHEEP_LAMB_ART` JSON line. Observed private raw log SHA-256 `7b20b0e3aebfd3fd09820c3ac050b6db9d716f7c4098092146dae0dce704a045`.
- Exact source Git blob `b410479c73e26c897fd348dd388dc5eb7dec23be` / SHA-256 `166ca21e195b401cffe69351b6ed55d907e03f03a64cd43ae37dd194bafad7fa`. Exact QA Git blob `2e17d7de45efdccf779a7d1d1ba1f10589243047` / SHA-256 `d5b8aeb94ae747059dbf7fa2fa17cae13cb00fcf940c8a04a5c5fba7c426e717`. This receipt changes neither tested blob.
- Adult **1,688 → 640** triangles; lamb **1,640 → 640**. Runtime bounds round to the static measurements above, near/far CPU-projected silhouette IoU reproduced at the three tabulated views. Each stage passed eight physical-plane hoof contacts (four per mesh tier); externally driven test leg displacement **0.1611 m** adult, **0.1197 m** lamb, both held through the tier switch. The figures themselves remain art: they are not game entities, do not own colliders, and have no autonomous gait.

This was a native asset/plane test, not a rendered image or handset frame measurement, Main integration, real placement, livestock behavior test, or a released APK.
