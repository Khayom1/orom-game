# Authentic OROM VAЗ 21074-30 visual, bounded V7.1

Exact assets in viewer/assets; artifact hashes in evidence/sha256.txt. Body near d43adbdd33714edc0e7b90785c36ae33d265b3ed4c00139cec404b026468c7a5. Body far 814e0076d0e83906da9ce5b0a2626af488990b9e4c41539ebb462463e669e2da. Wheels and accepted cockpit byte-identical to V6, cockpit 9f557107a2d51d0e7f1746f9798f08f80ab7637a7eff313c5d704863cf8beea9. Not the inverted-winding b8663f8e preflight.

Physical author changes: a single swept wraparound rear bumper with recessed deflected metal strip; individual convex, thin lens zones in one curved stamped frame, shared reveal and nested prisms, not rectangular boxes; a single gently bowed rear pane, thinner dark weatherstrip, no doubled silver border and milder quarter-to-roof join. Real 2010 factory car reference [CC0 exterior photograph](https://commons.wikimedia.org/wiki/File:2010_Lada_210740_black_rear.jpg) and [AVTOVAZ catalogue](https://www.lada.co.uk/manuals/2107.pdf#page=262). Photos, real logos and plates not embedded; OROM 07/TJ is intentionally fictional. See provenance.md for roster and no external model import.

Author: `python source/build.py source-glb`; source is Python+NumPy+Pillow+DejaVu Sans Bold. Exact animation cockpit separately authored, asset kept unchanged. `python source/deduplicate_delivery.py viewer/assets assetsonly/assets` losslessly externalizes interleaved geometry and deduplicates shared maps. Run `bash verify-detached-2107.sh final-v7.1` from above to regenerate cold pack and guard receipts; no normal maps require automatic tangents; explicit authored separate LODs retained. Both all five authoring GLBs and all five compact glTFs validate at Khronos 0 errors/0 warnings.

Package actual Android-target asset-only cold 1,174,880 B; 35.36% smaller than naïve V5 1,817,628 B; 1.06% larger than exact V6 1,162,528 B but still fills the same budget. Original 105,696 B extremely low-detail prototype is still smaller. Cold load in empty separate project achieved all 5 roles/40 imported surfaces without accessing source scenes. This is not an APK or real device benchmark.

Guarded synthetic LR127 demo05 runtime remained identical baseline and V7.1 across all 19 tests and all 5 timed telemetry checkpoints, byte for byte; 11 swept-casing assertions / 360 sampled actual wheel poses, zero wheel-to-body intersections, four nominal tyre contacts, exact hubs, loaded wheel ratio and steering ±42.6716°. Near mounted 45,540 loaded triangles across four wheels + near body/cockpit; far 6,764. Existing roof/cabin constraints and exact attached cockpit pivots untouched. No publication, authorization changes, actual registration or changes to Main or released vehicle.

Proof: viewer/evidence are direct Godot 4.6.3 Forward Mobile (software Vulkan) fixed camera frames; exact V6 in ../final-factory/viewer/evidence; matched legacy isolated in ../viewer-original/evidence. Exact near model passed independent scoped art review; see review.json.

## Try this exact review
Copy `viewer/` outside the OROM project and extract `authored-glbs.tar.gz` into
its `assets/` directory. Open the isolated Godot project, import and run
`godot --rendering-method mobile --script res://verify.gd`. The studio PNGs refer
to the exact hashes in `review.json`. `chashmasor-front.png` is a screenshot from
the real OROM Main world, with the exact near model mounted temporarily as a
stationary visual fixture. It was not driven in Main. The reproducible detached
yard driving result is not a physical handset test or proof of regular gameplay.
The 81 score covers the near model only, not the distant substitute or the APK.
