# Panj market: produce a shopper can identify

The `assets/bazaar/bazaar_near.glb` already contained eight named trading sections, original trays, signs, sweets, pomegranates, pots, scales and folded cloth. The test changes the contents of five existing vegetable crates and four top loaves at the hot-bread counter. It does not count these as new stores or NPCs.

- A shopper looking into САБЗАВОТ sees coloured bell peppers and genuinely tapered carrots. The КАБУДӢ section has pale scallion stems, radish bunches and leafy coriander sold on fitted, muted liners. Bunches lie in the trays rather than resembling plants growing through their bins.
- Four stamped non/kulcha samples lean against short wooden rests in their existing bread trays. Horizontal stacks and other bakery stock stay in place. Pattern, silhouette and direction distinguish loaves at eye level.
- The previously authored cut pomegranate on its platter, price signs, pottery, other sellers and their paints are not remade. There is no invented price or new trader identity.

### Geometry and projection gates

Same native mesh count, one material and the identical two embedded textures. Same 512² far model and original collision file; no new scene object, ticking script, local light, texture slot, UI or scaling. The close model changes from **34,985 to 37,527** triangles (+2,542); raw GLB **2,070,880 → 2,342,772 bytes**. In this particular Android-shaped ZIP the independently reimported scene record grew by **137,962 compressed bytes**. These costs are not an APK-size or frame-time measurement.

The independent triangle-attribute audit compares two physical, bounded counter regions, with exact corner positions, normals, UVs, colouring and winding. All **29,323** triangles outside the audited baskets/loaf boxes are identical. The unmodified far asset remains `a257562a37226ed0c8c430ac18de70f08e8191ca0ebd96a01d3b6a7a74dd4465` (SHA-256). [Scope evidence](evidence/interface.json).

Native Godot 4.6.3 test `qa/bazaar_site_test.gd`: **99/99**, 36 standing-capsule sweeps; all 52 permanent shapes retained, independently checked against all 37,527 imported visual triangles. A 768×432 software-GL asset fixture, with equal native daytime lighting and approach/eye-height positions, also verifies the adjacent pomegranate-control frame separately. That fixture is isolated art, not a device or town capture.

### Reproduce

1. Run the existing `tools/chashmasor_bazaar/build.py` as documented. The unchanged prior source was independently rebuilt against its extracted original embedded textures to verify byte-for-byte geometry before purposeful edits.
2. Run `scope_audit.py OLD_NEAR.glb NEW_NEAR.glb` against the baseline and this revision. Compare camera transforms, effective resolution and render submissions using `qa/district_visual_sprint/capture.gd` at `OROM_CAPTURE_NATIVE_540=1`, `OROM_VIEWPOINTS=greens-approach,greens-close,bread`, Android High, Godot 4.6.3; `OROM_CAPTURE_DIR` must be an existing absolute directory.
3. For the isolated original fixture, run `asset_capture.gd` in a displayed renderer, with `MARKET_OUT` pointing to an existing output directory. Do not treat fixture or software frame rates as Galaxy A35 measurements.

The first trial (thin, upright herb spikes, overly dark loaf finish) and second trial (upright plants hiding in a pale slab) were rejected; the reviewed revision lays goods down, uses a textured lining and preserves the unmodified control stall. These localized improvements are not an overall GTA: San Andreas comparison score.

[Three real Solo before/after frames](evidence/panj-market-stock.webp) · [matched native traces](evidence/stock.json). These are fixed in-game cameras on the actual market shopping paths. Both captures entered the real Android-shaped title → High → Solo at native 960×540 / scale 1.0 with the original resident director, on desktop software OpenGL, not a phone. Identical draw calls (141/110/175). Visible submissions before/after: approach 124,175 → 126,717; produce 100,421 → 102,963; bakery 140,037 → 142,579. No geometry/texture budget was hidden by changing resolution, FOV, renderer, viewpoint or MSAA. The isolated adjacent-control picture was exactly identical in all 331,776 RGB pixels.
