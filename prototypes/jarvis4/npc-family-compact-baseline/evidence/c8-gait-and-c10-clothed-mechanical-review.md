# Canon C8 gait and generic C10 clothed movement review

Two distinct detached experiments for Boghiston family authoring; the generic C10 is **not** Mehrzod. No production actor, art approval, world mount, shipping clip or hardware/device claim.

## Canon C8 (Mehrzod technical fit)

Independently authored 3.2 s idle and 52-frame shorter walk on the frozen C8, not uniform C10 scaling. Source body, exact 53 rest/bind joints and original 918,812 bytes of binary geometry/skins remain identical to the C8 fit. Run speed 0.78 m/s, stride 0.676 m, as animation authoring settings rather than age physiology.

Exact GLB 1,094,252 B, SHA-256 `84ad6077cf1fcc36c09d2707ffcde7a8d46fe3a0afa1cfae145faf771d3f2af6`. Both native Godot 4.6.3-60 Hz reports (reference and intentional wrong speed) are independently reproduced byte-for-byte, SHA-256 `49d6e9b0a721c48109bc4cb7262ed7f431d28ee9cc88774b00256150ac1647ad` and `d30bb3129089e0a200067be50b3892a6ef0f1b7156fb20932251482f61c5f182`. There are 476 tests each including the expected negative behavior. At intended speed, 95 weighted plantar samples across six stance windows show 0.000731 mm max drift and about 66.6 mm swing clearance; the deliberately wrong 0.58 m/s control hits 53.335 mm drift and **fails** the 2 mm stationary threshold. Both fitted capsules (1.23 m high × 0.22 m radius) have 225 floor ticks; the reference stops at 1.89903 m versus 1.9000 m wall limit. No clothing/terrain or imagery in this isolated test.

## Generic C10 P2 clothing + original gait

Exact clothed GLB SHA-256 `9c956ffcb5905b66d0b2ae12d230b8f59a449b6a117f04c3399548f8dbe1947b`. The source clip and binary geometry before the garment graft, 53 ordered joint names/local/bind matrices, and original capsule physics remain unchanged. A native clip is 2.25 seconds, fully clothed, and private; no raw body image is published.
 
Independent replay used the final exact P2 asset and reproduced its native and geometric receipts byte-for-byte, including the 71-pose skin-position dump (SHA-256 `e255a5a7c581a629ce7f08ddbfbf14510cc488a151819f5b80af9e6f48d66da1`) before running the separate BVH scoring:
- 265 isolated native structural/floor checks. At real authored test speed 0.90 m/s, planted-flat shoe drift under 0.001 mm. Raw minimum shoe position −8.474 mm; the separately documented fixed **cosmetic** +7 mm shoe-height offset leaves 1.474 mm maximum rolling penetration in those samples. No hidden update to the physical capsule.
- 71 poses, 1,065 garment/body tests plus 71 shirt/waist tests: main pullover clear of skin and trouser overlap; rest/idle clear. Walk still has pants/skin at 21/55 sampled keys (max 7 intersecting garment triangles) and anatomical-right shoe-upper/skin at 8/55 (max 15). The author-geometry test also identifies garment self-overlap. This is appropriately **held**, not certified clothing.

Keep the two mechanics results separate: C8 clothing and native rolling shoe support have not inherited C10 evidence. **0/40 complete.** No main/merge, APK, device test, or release.
