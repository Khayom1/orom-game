# LR-041 · Two playable rural house courts

Base: [6fab2c4](https://github.com/Khayom1/orom-game/commit/6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21).
These are original house additions carried by the existing streamed settlements,
not a new map, a model pack, a debug scene, or a replacement for Sarband's guest room.

- **Боғистон:** at the house of Саид and Зебо, a timber-post ayvan extends into
  the front yard. The roof, visible supports, inlay and cushioned bench mark
  a sheltered reception space. Approach from the clear path on the bench's
  left; normal gaze and interaction select either seat.
- **Чашмасор:** at the house of Давлат and Фирӯза, a low masonry windbreak
  and an inward-facing seat form an open stone court without a rain cover.
  Its entrance remains wide, separate from the original front door.
- Both rest areas are on the existing grade. The house, garden, beds, doors,
  courtyard-to-door approach and old paths remain. The Sarband guest-room
  function is byte-for-byte unchanged. No terrain, collision perimeter,
  save, LAN, species, vehicle, renderer settings or signing paths were changed.

## Sources and decisions

- Tajikistan Ministry of Internal Affairs, [Ergashboybacha Ethnographic House Museum](https://www.mvd.tj/1096-ergashboybacha-ethnographic-house-museum.html)
  (2020-09-29): its Khujand courtyard/veranda relationship and material
  vocabulary informed the open bay, timber joinery and stone-edged yard.
  It is an urban historical reference, **not** a claim of reproducing a
  particular highland house.
- Tajikistan Television for Tourism and Folk Crafts, [Zevs ethnographic house in Darvoz](https://tvsayohi.tj/en/traditional-highlanders-house-built-in-the-ethnographic-village-of-zevs-in-darvoz-district/)
  (2026-05-21): ordinary usable domestic space was the reference, not decorative
  landmarks. No sacred details, museum design, drawings or images were copied.
- [Godot 4.6 collision shapes](https://docs.godotengine.org/en/4.6/tutorials/physics/collision_shapes_3d.html)
  and [3D optimization](https://docs.godotengine.org/en/4.6/tutorials/performance/optimizing_3d_performance.html):
  retain existing per-material geometry bakes and use boxes only for floors,
  roofs, supports and furniture. Small trim stays visual and batched. No extra
  lights, separate draw for each motif, imported textures or dynamic bodies.
  This is a scope/budget decision, not a measured FPS claim.

Consulted 2026-12-16. New geometry is hand-authored in `game/settlement.gd`.
Existing texture attribution is unchanged in `assets/rural/LICENSE.txt` and
`assets/surfaces/sources.json`. No downloaded or generated game assets in this diff.

## Reproduction

Prepare the normal imported assets on an isolated exact-commit checkout. Use
Godot 4.6.3, the same engine and bake tool as Android CI. Do **not** reuse a
candidate's stale `assets/rural/baked/*.res` across source changes.

```sh
godot --headless --path . --script res://tools/bake_settlements.gd
godot --headless --path . --script res://qa/rural_courtyard_test.gd
godot --headless --path . --script res://qa/settlement_guest_room_test.gd
```

Each courtyard scenario starts once at the existing house approach, then
walks by the real game's W input and uses its actual contextual sit and stand
actions. It tests floor support, live roof/weather classification, physical bench
and roof hits, exact prior anchors, streamed content and baked mesh/box budgets.
It does not compare Android visuals, sustained frame rate, thermal behavior
or audio. Those and the larger playable-world gate still apply before release.

## Initial isolated local results (Linux desktop headless, 2026-12-16)

Godot `4.6.3.stable.official.7d41c59c4`, SHA-256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
Exact runtime source blob SHA-256:
`714edd2438f58d9ef4e6177535586d11c451daf4406a3859ad2d3528b80bc869`
(`game/settlement.gd`). Exact QA blob SHA-256:
`a856b4d0f0de09b2d0db0b1923cba0cbc92ae45f78de331095fa74c951c74c06`.

- `OROM_SETTLEMENT_BAKE_OK 48`. Verified every path/byte count/hash against the
  fresh bake manifest, SHA-256 `f41523ff9f3f9580c5163f1a5fd5c3ae6f4cea25f820fdfb6a91f2219e570e56`.
  Only the two second homes' structure and furniture bakes differ; 44 other
  bake files match the review's prepared files byte for byte.
- `OROM_COURTYARDS_OK`, 21/21; both normal walk → sit → stand → exit routes.
  Maximum observed step displacement across the walk fixtures: 0.040 m.
- `OROM_SARBAND_HOUSING 17/17`: the previous living-room, movement, collision,
  door and lamp acceptance remains green. No script/runtime errors in logs.

| Existing bake path (under assets/rural/baked/) | Byte delta | Fresh SHA-256 |
|---|---:|---|
| `bogiston_04.res` | +8,352 | `08eed99564c63ee0f8b4261c240c95834df47cfe35add220f97f1643194299db` |
| `bogiston_05.res` | +3,115 | `8fd07d6bb83b1890fceed57b999b562643ad5d54959349657ac74e3ba7b5130d` |
| `chashmasor_04.res` | +15,514 | `6cd41a362f0a193552e65fb82b8b0ba35348afdbcd0f7b2c4b4aed42dd9e91bc` |
| `chashmasor_05.res` | +3,335 | `38561ec67eee9fba0fc9d682d9a8a967ea982f974d2819e7ac5d1d5f124e2301` |

The two layers have **no extra material surfaces** compared with the original
neighboring house templates. The ayvan adds 996 indexed triangles and 11
static boxes; the stone court adds 1,932 triangles and four boxes. The four
compressed bakes add 30,316 bytes. These measurements do not establish draw
time, visual quality or phone FPS. No live Android installation, camera capture,
production merge or APK was made.

### Player-only seat contract follow-up

New seats remain normal player context targets (`orom_seat`). They are not
added to the authored household's NPC furniture roster until the corresponding
path/walkability/save anchors exist. This preserves `RuralAnchors` compatibility
and keeps both the original porch chairs and all bed/entry/yard coordinates.

The same Linux Godot engine re-baked 48/48 resources. Every generated mesh and
material layer is byte-identical to the first courtyard result above; only
the manifest generator digest changed. At fixed 60 Hz, the final courtyard
fixture passed **21/21** including both ordinary player sit/stand journeys and
four old NPC seats plus two separate player targets per variant.

The unchanged `qa/rural_life_test.gd` reported 33 passing checks and zero failed
checks before the isolated 110-second cap (no full-suite acceptance marker).
It verified all 62 real furniture/anchor pairs, 79/79 capsule-clear edges,
home/work/garden behavior and initial private history checks. Its later
night-rest and LAN exit checks were not reached in this run.

Follow-up SHA-256: `787b08ba47c6ac78ef1a0871fa6a0989ee46904ff955803205280d8bcd6c59e0`
(settlement source); `12d19fdbecf32af89eb4b19edd7bcc4964ac562f2e7b52cfbfdff0dc59e9980d`
(updated QA); `889b9960309d63b692cd9bac49d0427d1750271925dbef46a846a59c06eeae5e`
(rebuilt manifest); `8ebb36edc818f0b8f572953149bd3cbadf66f9c9841db6c0674d9ade31e86877`
(courtyard witness log). No generated binaries or user state in the draft.
