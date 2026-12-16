# LR-106 · Чикал north bypass · source v3

**Source only. Native/ordinary world, activation, map adoption and device
remain held.** This is a disjoint successor to v2; the older package was not
modified. The original main valley trunk, the Ёҳғанд gravel contact seam,
the Дебланд eastern feeder, original parcels and save coordinates, and
the exact LR-098 label composition remain unchanged.

## Exact conflict and correction

- V2's optional straight west material strip used Z=800 from X−294 to −250.
  In the separate public roster/placement cut a627ebd…,
  [the real p021/p022 source](https://github.com/Khayom1/orom-game/blob/a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e/game/rural_home_plots.gd)
  assigns p021 to bog_infill_01 at (−279, 800), with X−283.055…−271.715
  solid slab length intersecting the former road center for **11.34 m**.
  Nominal p021 stock sample sees the original orchard endpoint at 15 m
  from a 2.6 m half-width. V2 would report 0 m there and fail the exact
  placement check. #90 does not mount p021/p022/p023 and v2 does not arm
  by default; this was neither a current stock-world event nor permission
  to relocate anything. Never co-stage the old p021/v2 alignment.
- V3 leaves the original orchard approach at the exact interior 72/86
  point of its last old segment, **(−308, 33.511628, 799.186047)**.
  A sampled tangent bend passes north at **Z789.60** and reaches the
  old trunk **(−250, 34, 789.60)**. The main road and original orchard
  terminal **(−294, 34, 800)** keep their own coordinates, IDs, grade,
  gravel and graph path. The optional copied survey graph merely inserts
  collinear junction vertices; its new branch ID is
  lr106_chikal_west_north_v3. No stock navigation table, resident route,
  phone map or seat/service changes are supplied. The existing gravel
  sample record wins intact wherever the new west shoulder crosses it.
- The new core is 2.6 m half-width, with 1.2 m material shoulder. Optional
  material is added to the existing ground only, with no slab, fill,
  trench or collision added. The outer bounding rectangle is a coarse
  query clip, not the material/collision footprint or an exclusive plot.
  All currently bound reserves are checked against the full *continuous*
  piecewise swept shoulder, not just chosen vertices: exact original
  house/service footprints and parking; p021/p022/p023 exterior/paths;
  all 17 separate #38 parking reserves; the two selected Chekal north
  house + walk envelopes; civic v1 reserve/current v2 hold; and goat
  v2 pen plus caretaker path. Known unrelated p022/clinic and older
  p023/goat conflicts stay held. No claim for undisclosed or future plots.

## Source collision/material proof, not native play

The recorded proof computes 3,366 stock floor samples and 173 intersected
regular stock 2 m collision quads, using the actual source's float32
heightmap storage scale and triangle diagonal. It checks shared vertices
by one exact unmodified source height field through the existing chunk
boundary. It does not certify native body placement or readiness.
The full shoulder is >1.10 m clear of the conservative p021 exclusion
and >1.38 m clear of the original north-house bound. Both original p021
and p022 dry placement routines recover all 12 of their original source
road samples, unchanged. The old southwest livestock restraint is never
worked around by modifying a caretaker route.

The static tree proof is conservative and non-random: expand the entire
new shoulder by the original 0.30 × 0.30 m tree half-diagonal and a
bounded centerline gap. Every possible procedural trunk that could
intersect it is ruled out by the exact unmodified stock village/old
orchard spawn-exclusion union. The furthest west-side inflated bound is
5.926 m, below the old Orchard's 6.1 m exclusion radius. No decor
respawn/reseed, canopy clearance, dynamic vehicle/NPC clearance or
engine render/heightmap timing was measured.

The deferred graphical operator witness retains the exact v2 same active
SUV/driver, sole original actor, rail-versus-deck and hidden-child gates.
For the new section it separately observes both directions through the
named branch, locked tube and stock-only junction disks. Moving inside
the tube requires the real current in-tree stock WorldStream cell/shape
with correct RID, support height and clock/ready frame; the SUV must
corroborate all four stock tyre rays and contact flags there. The former
slab and unrelated same-height bodies cannot qualify. A source pose or
path graph is not a passed route. Shore boot evidence remains separate;
continuous round-trip coverage begins/ends at the original Ёҳғанд gate.
No engine launch, input injection, scene switching or teleport is built
into these source checks.

## Offline replay

Supply exact original source, public Git tree record, prior v2 root,
Chekal proposed source/independent receipt, and both pinned civic and goat
receipts specified by the verifier. From this isolated package:

    python3 -IB verify_v3_source.py --stock "$STOCK" --public-tree "$PUBLIC" \
      --v2 "$TRAVEL_V2" --housing "$CHEKAL_PARENT" --housing-peer "$CHEKAL_PEER_JSON" \
      --civic-v1 "$CIVIC_V1_JSON" --civic-v2 "$CIVIC_V2_JSON" --goat-v2 "$GOAT_V2_JSON" \
      | cmp - source-v3-replay.json
    python3 -IB qa/replay_v3_witness.py | cmp - qa/v3-witness-replay.json
    python3 -IB build_patch.py --stock-root "$STOCK" | cmp - patch/lr106-travel-spine.patch
    python3 -IB verify_label_composition.py --stock "$STOCK" --labels-patch "$LABELS" \
      | cmp - label-compatibility.json

Repeat with -IOB. The routing patch and existing label-composition receipt
remain byte-identical because the changed optional path is inside this
separately selected addon. Never overlay it onto an active v2 project;
select the exact new additive bytes and revised source-v3 profile in new
scratch only, with one separately approved launcher. Two modified and
two exact prospective stock postimages passed standalone syntax parsing
only. No Godot, profiles, scenes, Git writes, APK, CI, or real travel ran.
