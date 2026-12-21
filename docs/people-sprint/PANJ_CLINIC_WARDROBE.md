# Panj clinic roles, existing work clothes

## Audit before changing anything

The original 800×450 Solo market aisle frame at in-game minute 574 visibly shows a light-vest figure and a charcoal/green-shirt figure carrying a basket in front of two stalls. Those two nearby silhouettes and outfits are already distinct enough in this view; this candidate does not touch the market, the featured vendor's existing apron, or any named shopper. A frustum list alone does not mean every actor it lists is unobstructed in the frame.

Panj's existing purposed workwear path for the market seller, grocery clerk, pharmacy assistant and hospital orderly is a separate native system and is also unchanged. The named family-roster people at the Panj hospital instead use the ordinary adult body rig, outfit shader and identity-hash palette, not a hospital uniform. For example, care worker Shirin and desk workers Shahnoz and Hanifa share F01M01 and the same original clinic clipboard; recurring shirt hues differ, but don't identify a duty. On the existing resident schedule those roles can be present in the same building. The clinical audit is a source and palette inspection, not a claim that the existing outdoor clinic image shows their faces or clothes. Hash calculation can be reproduced from the pinned [Godot 4.6.3 String implementation](https://github.com/godotengine/godot/blob/4.6.3-stable/core/string/ustring.cpp).

## Targeted distinction

Only five pre-existing adult IDs are eligible on their original scheduled Panj hospital duties. Care staff get a muted blue/teal family, with a subdued slate-blue night variant. Desk staff get warm oat and muted cinnamon families. These are original fictional color choices, not logos, real badges or claimed real institutional uniforms.

| Existing named game resident | Original duty | New cloth tone |
| --- | --- | --- |
| Shirin | Care | Cool blue-teal |
| Davlatbi | Care, including the existing night round | Slate blue |
| Karima | Care | Muted sea teal |
| Shahnoz | Desk | Warm oat |
| Hanifa | Desk | Muted cinnamon |

A presentation-only copy preserves the canonical row and ID. The cloth shader uses the original texture, fold luminance, roughness, AO and normals. The same skin, hair, skirts/trousers region, body proportions, original uniform geometry, clipboard, and near/far asset selection are retained. Other locations, waiting patients, off-duty spawns, protected exact-costume actors, and the independent orderly uniform retain their original paths. A retiring on-duty actor does not visibly change clothes at the door; clothes stay with that body until it is retired by the existing director. No new shader file, texture, geometry, UI, crowd, external asset, or Android allowlist item.

## Validation boundary

Run the native material fixture in qa/district_people/panj_clinic_workwear.gd against a package containing this source to check canonical rows, active and negative scopes, both shipped rig tiers and the source fabric materials. Then compare paired normal Solo Panj clinic indoor views at the same observer and time. For that camera only, verify the actor label and actual line of sight, not just frustum membership. Until then this is a source candidate with an existing market reference and a deliberate palette design; no new gameplay screenshot, phone FPS, or GTA comparison is claimed.

## Native material witness

The 8b diagnostic replay (unchanged Android-preset game with only these three source files overlaid) passed **225/225** on Godot 4.6.3 desktop headless. It checked all 159 original rows, only the five named scheduled profiles, and 15 direct original LOD mounts across those same identities. Skin/geometry, selected garment textures, tangent normals, AO, and non-clothing surfaces matched the source; unrelated scope stayed unchanged. This is not a screenshot or a full in-game clinic entry capture.

The market reference was the original 80ef stock aisle at minute 574 (800×450). Roster, scheduler, original cloth shader, palette helper and separate Panj workwear modules have identical Git blobs between that source and 8b. Existing outdoor medical footage is the rural Ёзғанд first-aid site, not this Panj clinic.
