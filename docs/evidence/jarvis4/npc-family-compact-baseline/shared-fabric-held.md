# Cross-age wardrobe shared-atlas transport study: REJECTED

**Decision:** keep the two separate corrected texture sets. Do not replace Rustam C02 or elder v02. This is a local static transport counterexample, not integration approval, a physics change, a clothing simulation, or a device/performance claim.

The qualified pilot tried one external 1024×1024 PNG, with distinct garment color quadrants and periodized woven/leather normal quadrants. Its two GLB texture roles share image bytes but select their intended tile using independent material texture transforms. A packed but non-periodized control is retained for byte accounting only. Raw means both GLBs and one referenced PNG. ZIP means both assets delivered together and the shared PNG counted once. Compared with separate corrected 1K transports:

| Measured item | Separate | Shared | Savings |
|---|---:|---:|---:|
| Raw package bytes | 14,103,768 | 12,595,228 | 10.70% |
| Encoded image bytes | 1,836,008 | 325,328 | 82.28% |
| ZIP package bytes | 9,854,912 | 8,323,668 | 15.54% |

In actual paired Blender GLB reimport, both shared alternatives visibly lost garment color and structure (olive workwear and russet striped tunic washed out). For the 8-bit RGB cloth ROI smoothed by 5 px before comparison, MAE was 56.92 and 20.93 near/mid for Rustam; 57.14 and 16.66 for the elder. The mid framing is an actual 5 m camera. Still images and receipts preserve exact camera/material/render setup. The perceptual rejection is based on visual mismatch, not a claimed automatic visual threshold; the exact cause of the Blender wash is not established.

Cold GLTFDocument import on official Godot 4.6.3 stable build 7d41c59c4 instantiated all four GLBs with the expected mesh workloads but retained zero of 13 required independent normal-tile transforms (Rustam 0/9, elder 0/4). In these imports, the albedo tile offset survived as the material's one UV1 transform. Godot render, mobile output, VRAM, pose quality or physics behavior were not tested. No colliders existed in either local transport and none were added or changed. All accessor values and geometry/node/primitive declarations were unchanged within each paired candidate, with 168,868 tris/22 surfaces Rustam and 244,904 tris/51 surfaces elder. Nontexture material constants were unchanged.

Qualified sizes and asset hashes: `transport/periodic/fabric-library-receipt.json`; Blender pixel and target readbacks: `evidence/paired-blender-fabric-pixels.json` and `evidence/godot-4.6.3-atlas-transform.json`. The separately archived early elder controls do not qualify because of an export-time marker bug corrected before this comparison. Any future separate role-aligned atlas or shader would be its own candidate and require fresh exact target and visual comparison.
