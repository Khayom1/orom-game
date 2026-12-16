# Chashmasor: one original courtyard house for isolated inspection

**Status: implemented as an opt-in QA build, not native-tested, integrated, assigned, or released.** The existing game, stock homes, saved games and residents remain unchanged. The new geometry is original and procedural; no third-party asset or shared file is added. This is fictional game architecture, not construction or structural guidance.

## Character and constraints

The small courtyard house combines a shallow stone plinth, original buff clay/plaster palette, dark timber posts, an asymmetrically divided roof, an open paved yard and a sheltered ayvon. An open approach and a 70-mm ramp lead to the room; a screen separates the single-bed room from the two-bed wing. A contextual indoor seat and a veranda seat are provided for testing. This is distinct from the stock Bogiston infill and p023 home; it is not a clone of either. The three bed footprints are physical objects intended to be reachable; there is no new sleep interaction.

The scale and modest shaded living space are inspired by the [Geres building guide produced with Tajik construction and architecture partners](https://www.geres.eu/en/news/guides-and-studies/how-to-build-an-energy-efficient-house-in-tajikistan/). The [Voice of Tajikistan report on reconstruction at the Khujand fortress](https://vot.tj/en/?p=13984) is a historical *urban* reference for clay, wood and courtyards, not evidence that all Tajik rural houses look alike. No external textures, meshes, photographs or plans are embedded.

## Immutable starting points

- Base [#71](https://github.com/Khayom1/orom-game/pull/71): `7de8fdde1c7f80f6a9ca4177cd9a01a1ff213444`; roster Git blob `7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0`. `household_p033` is an existing fictional three-person Chashmasor household still marked `awaiting_placement`. It is a concept reference only; no residence, ownership, spawn, role, calendar link or new identifiers are assigned.
- [#38](https://github.com/Khayom1/orom-game/pull/38) `f5a17e69` is a separate vehicle candidate; the Chashmasor bay coordinates are surveyed conservatively and the fixture must also check actual loaded collision geometry. It is not imported into this PR.
- [#87](https://github.com/Khayom1/orom-game/pull/87) is a separate empty sheep-enclosure candidate east of this site; this PR neither incorporates nor activates it. The pad's east edge is 40.60 m from that candidate's west boundary.

## Source evidence, separate from a native run

| Source-only check | Measurement |
| --- | ---: |
| Concept origin (stock world metres) | (258.0, 92.0, 1536.2) |
| Reserved pad X × Z | 253.1–264.1 × 1530.6–1541.4 m |
| Approach X × Z to stock west spine | 264.1–277.0 × 1536.8–1538.3 m |
| Floor-height survey | 3,192 pad + 594 corridor samples at approximately 0.2 m; each at 92.00 m |
| Nearest pad gap from modeled road edge | 12.60 m; corridor intentionally overlaps the stock road by 0.30 m at the endpoint |
| Nearest modeled stream center, pad / approach | 160.35 / 148.03 m |
| Nearest existing west fence boundary | 4.25 m |
| Nearest surveyed vehicle-bay centre | 6.60 m, about 2.35 m beyond the conservative 4.25-m preflight radius |
| Independent planar sweep of designed route | 6,143 samples over 60.947 m, nearest authored blocking footprint 0.55 m from centreline |
| Remaining planar margin | 0.10 m after stock 0.29-m capsule radius and 0.16-m steering allowance |

The source survey checked the pinned nearest road and stream segments, terrain shelf, published candidate bay centres, neighboring stock houses and foliage exclusions. The planar sweep is not a collision simulation or performance measurement. It checked solid wall/partition/furniture footprints, not live traffic. No terrain stamps, moved stock objects, widened road, removed foliage, room transfer, LAN changes or default placement are required.

The **QA-only** entry point refuses non-inspection/connected/save-enabled conditions, an already staged house, the absence of the stock site or loading bounds, and a player not standing near the stock approach. It checks fixed swept prisms over *both* pad and approach against bodies in all relevant collision layers, including vehicle layer 16. It excludes only the declared test player after checking that player is outside at the stock endpoint. It checks physical ground height and surface normal to avoid unsupported construction. It refuses geometry beyond hard design caps: **4,000 triangles, three mesh instances, four surfaces, 32 collision shapes**. Actual triangle, surface, collider, walk and obstruction results remain pending native runtime; no FPS, GPU, handset or rendered-art claims follow from the source caps.

## Native acceptance procedure (pending)

Use the pinned, licensed full stock project at this Draft head, reviewed assets/collision bakes and isolated HOME/test data. No signer is required. Engine: official Godot `4.6.3.stable.official.7d41c59c4`, official Linux binary used in prior gates, SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.

```sh
timeout 185s godot --headless --audio-driver Dummy --path . \
  --resolution 1280x720 --fixed-fps 60 \
  --script res://qa/lr049_chashmasor_court_home_test.gd
```

The fixture opens the actual Main scene with one scoped initial player placement on the existing road. It tests refusal of a real overlapping layer-16 body at the pad and along the approach before attachment; then checks roof/ayvon/sky rays, a blocked wall and traversable entrance, support for all three beds and bounded geometry. It injects the game's ordinary walking input to reach both bed zones and a contextual seat, checks real sit/stand, and walks back to the same road. No teleport/reset after initial placement or repositioning of stock vehicles is credited as movement; the native test requires more than 40 m, more than 580 measured movement ticks, at least 96% grounded movement and no measured step of 0.13 m or more. Stock homes, resident keys and save status must remain unchanged. Use the `LR049_CHASHMASOR_COURT_NATIVE` footer plus a clean process exit and full errors review; the printed command is not a test result.

Until that exact run passes, this draft is **not** a proven playable house or evidence for placing p033; it should not be wired into default gameplay.
