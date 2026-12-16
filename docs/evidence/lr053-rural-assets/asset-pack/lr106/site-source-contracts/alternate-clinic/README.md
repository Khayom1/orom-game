# LR-106: alternate Суман clinic source site

**Dry source geometry only. No clinic, map pin, reception, patient data, NPC, save, or runtime is activated.** The original Чикал location at **(−221, 800)** remains withdrawn: its proposed floor intersects historic household p022's real floor by **2.398336 m³**. No household, inherited land, path, parking, world source, or existing business moves. This separate candidate does not change the previous art-only hold until a later independent placement and native review.

| Source candidate | Exact world point X, Y, Z (m) |
|---|---|
| Clinic centre | **(−208, 34.025, 800)**, entrance faces +Z |
| Doorway | **(−208, 34.245, 803.11)** |
| Reception focus | **(−208, 35.315, 798.84)** |
| Existing east loop shoulder | **(−234.70, 34, 810.40)** |
| Existing gravel edge / loop centre | **(−235, 34, 810.40)** / **(−238, 34, 810.40)** |

The clinic is on the eastern Чикал / stable `bogiston` terrace. Visitors would leave the existing east village loop, cross unchanged dry ground north of the original bakery, and turn onto the southern clinic porch. The **31.10 m** two-way outdoor centreline uses a **1.40 m** turn radius and nominal **1.80 m** width. Its final link to the loop uses the existing 3.30 m shoulder-to-centre connection. Only **1.70 m** is proposed new taper surface: 46 checked clockwise triangles, 25 mm rise, 20 mm overlap beneath the existing ramp toe, at most **4.12%** modeled local grade. The rest of the link is existing land. No new road, road widening, hillside fill, altered stock grade, or world implementation is included.

## What the dry evidence covers

- Exact public world [#90 b4b69a39](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1), [older a627ebd households](https://github.com/Khayom1/orom-game/commit/a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e), and [owner cut LR-106](https://github.com/Khayom1/orom-game/blob/7b36ad06126304417e9453978838509971eb0a41/LIVE_REQUESTS.md) remain separate. The proposed clinic clears the conservative p022 lot by **1.98 m** at the shell and **4.35 m** at the foot link; the nearest original bakery boundary is **3.70 m** away. It also excludes the other original plots/services, p021, p023 home pad/rear yard/footway/link, both disputed older and separate north-routed newer west feeder footprints, approved scope of other housing/livestock projects, the held school, all 17 rotated historic #38 pool bays plus four original stock vehicles. The closest authored stock vehicle pose/hull is still **25.40 m** away. V3's west feeder remains a separate source comparison, with its closest conservative piece still **18.07 m** away. This evidence does not assume any reserved cut is already live together.
- Exact [original near/far Суман project source](https://github.com/Khayom1/orom-game/commit/8e6b7fefacc2710a685c742ac873347f978f840e) and [accepted porch correction](https://github.com/Khayom1/orom-game/commit/04ad5381a6babcd1660f4a0ce921ead7d085ff93) are reused by hash, not copied. Clipped actual **5,880 near / 1,336 far triangles**, 21 existing collision pieces plus matched level and ramp support, the **0.265 m** additional centered near clearance, **0.530 m** entrance headroom, and both reception focus rays reproduce. A real off-centre 0.70 m approach contacts the rail in the modeled capsule. The future near-only physical scope does not substitute a visual far shell when the original near is unavailable. This is not a general accessibility certification.
- All **97** required stock **2 m** terrain vertices in cells **(8,12),(8,13)** are exactly **34.000 m**. The stock road ledger samples 364 unchanged route/trunk centreline points and 224 approach centres. The finer and coarser geometry are **not equivalent**: at the east face of the clinic, 4 m triangulation gives **34.122–34.125 m**, and 8 m gives **34.187–34.192 m**. Require actual same-owner 2 m physical and visual terrain in both cells before any future visibility or service. Bare source readiness, one ready cell, visual-only terrain or mesh import is not approval.
- The only future service encoded is a fictional rural reception and hours **08:00–17:00**. Literal local role, ownership, availability and both sightlines produce a standalone Tajik text preview, never an appointment or real ticket. No medical treatment, health records, staff, hospital or police is implied. At a perfectly plausible old stock position **(−208, 34.06, 797.0)** the new rear collision would intersect a restored standing player. This is a source counterexample without reading any user save: **never activate for Default, Continue or LAN**. A separately reviewed isolated clean source/seat, reviewed new-game access and full native rendered/physical/composition checks are still needed.

## Reproduce

Use standard Python only and the immutable public Git object store. The referenced source proof only reads available authorized raw GLBs and embedded atlas bytes; nothing is rendered, imported, loaded into the game, downloaded, or repackaged. `--road` refers to the pinned older travel-v2 data; `--travel-v3` supplies the additional distinct current west feeder proof. `--rich-dir` contains the frozen older roster, house scripts and p023; `--rich-world-dir` contains exact older `rural_world.gd` and `rural_layout.gd`.

~~~sh
python3 -IB verify_clinic_alternate.py --stock-git "$PUBLIC_90_BARE" \
  --v1 "$CIVIC_V1" --v2 "$CIVIC_V2" --clinic "$ACCEPTED_CLINIC_PROXY_DIR" \
  --clinic-peer "$INDEPENDENT_CLINIC_BINARY_DIR" --assets "$LOCAL_ORIGINAL_CLINIC_ASSETS" \
  --travel-v2 "$TRAVEL_V2" --travel-v3 "$TRAVEL_V3" --fleet-dir "$HISTORICAL_FLEET_REFS" \
  --rich-dir "$A627_HOUSE_INPUTS" --rich-world-dir "$A627_WORLD_AND_TERRAIN" \
  --road "$TRAVEL_V2_GD" --yoqand "$YOQAND_SOURCE_EVIDENCE" --chikal "$CHIKAL_SOURCE_EVIDENCE" \
  --debland "$DEBLAND_SOURCE_EVIDENCE" --goats "$LIVESTOCK_PLACEMENT_RECEIPT" \
  --goats-v21 "$LIVESTOCK_HELD_COORDINATES_V21" --sheep "$HISTORICAL_SHEEP_SITE_GD" \
  | cmp - clinic-alternate-source-proof.json
~~~

Both ordinary and optimized Python yield the same report. `--emit-plan` reproduces `alternate-clinic-site.json`, the byte-frozen non-runnable candidate. Geometry/lineage tests and 21,870 standalone reception cases do not deliver native acceptance. Zero new mounted buildings.
