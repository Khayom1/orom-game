# OROM LR130 — original adult villager, detached art v1.1

This is one original, stylized, fully clothed fictional adult, not based on any personal likeness or external asset. The visual identity is a petrol-teal everyday work jacket with one original geometric pocket trim, canvas underlay, slate trousers, laced shoes, and the baseline short groom. The package contains actual source masters, a real skinned GLB, and front, three-quarter, and portrait renders of this exact GLB. It is not the game's currently installed or released character set.

## Singular change from technical v1

The v1 scalp shell intersected the head and the shoulder/collar layers did not sit visually. This isolated v1.1 recalculates the original short groom against the neutral scalp, adjusts the two jacket sleeve caps, and replaces the faceted collar overlays with surfaces following the exact jacket. No new hair options are introduced; separately authored modules do not become v1.1-certified merely because their collar and rig are unchanged.

- Exact world-neutral GLB sampled 4,343 candidate scalp points; none penetrate deeper than 1 mm, versus 1,074/3,719 original samples. Minimum measured candidate clearance was 7.15 mm. Separate now-covered portions were not extrapolated: 106 candidate samples outside tested head vertical range were not claimed.
- No >1 mm intersection in candidate 630 jacket lapel and 344 canvas projections versus 18/29 and 7/8 valid predecessor projections respectively. This is a bounded finite neutral-rest test: 160 lapel and 15 canvas locations outside sampled surface projection were excluded, and the independent images also show the treatment. It is not collision proof under arbitrary poses.
- Both sleeve apexes drop from 1.521m to 1.487m; this is visual geometry only, not a joint/rest change.
- Exact 32 assembly nodes, 21 named joints/order, 8 named art slots, matrix coefficients, front/up convention, original head/face/skin geometry, all materials, and capsule JSON stay byte-identical to their stated v1 parts (18 entire vertex/index/material primitive payloads unchanged). The same data-only central .22 m radius × 1.66 m full-height capsule is not engine registered or a limit on locomotion.
- The exact dress A-pose is 1.7945m including groom, has a 0.009m visual sole clearance above the ground plane reference, and embeds no clips. Includes 6,956 verts/11,407 triangles and 23 authored material primitives; 402,512 bytes. For future in-game crowds require an actual LOD/material budget and profiling, not architectural inference from this isolated art proof.

## Reproduce without touching stock

```sh
sha256sum -c SHA256SUMS
for mode in -IB -IOB; do
  python3 "$mode" src/verify_character.py | cmp - evidence/portable-replay.json || exit 1
  python3 "$mode" src/verify_visual_polish.py | cmp - evidence/visual-polish-replay.json || exit 1
done
```

The visual polish comparison needs sibling exact technical v1 archive `orom-lr130-shared-character-rig` read-only, while the character verifier uses only this archive. In a disposable copy, `src/build_character.py` deterministically reconstructs the GLB and geometry evidence. `src/render_character_blender.py` renders isolated Blender 4.3.2 Cycles CPU review views solely from the local GLB; this is a practical pixel proof, not a claim about exact repeatability on every renderer/hardware. No Godot/Android import, real-device FPS, child or elder binding, mounted scene, existing stock asset edits or gameplay effects. Independent final static validation is a separate check.
