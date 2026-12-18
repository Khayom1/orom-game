# OROM Ёзғанд · GTA V = 100, target ≥80

**Status: open.** This is an art acceptance gate, not a claim about one patch or a score inferred from pixels. Reference: Rockstar Games-published [GTA V Legacy gallery](https://store.steampowered.com/app/271590/Grand_Theft_Auto_V_Legacy/), specifically the [dry settlement eye-level shot](https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/271590/ss_f64515607fd627aa9436be3b15fdcb9e1c89bb19.1920x1080.jpg) and [terrain depth shot](https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/271590/ss_43e9c59d968e7f99f1eef065af85b3e542100366.1920x1080.jpg). Keep the reference for comparison only; copy no Rockstar textures, models, geography or images into OROM.

The dry settlement reference has distinct plant sizes and believable contact with soil, aged wall materials, real shadow structure, and practical building details. The distance reference retains silhouettes in several recognizable depths of terrain and vegetation, not a straight cutoff. OROM remains identifiable as its own Tajik village; a real local westward vista can still be flatter than Blaine County. Do not invent new hills or change address/road coordinates to imitate the reference.

## This pass, from `9e0b5ba3a5cc7ca7364cd1d024145ee4da316f8e`

- Extend the private-visit camera and dress the valley around the village using historical regional heights and sampled local color. The new mesh is visual only; its inner points use the existing terrain heights and its shader yields to actual streamed corridor tiles. Collision, ownership and map placement stay unchanged.
- Give walk-height soil distinct mineral beds and spatial relief rather than the stretched aerial ground color. Add grounded verge colonies beside safe paths using the same clearance index as district greenery. No plants are positioned as new barriers, light sources or survey claims.
- Use matched native Godot eye-height day/night evidence. Any art rejected for visible issues stays out of the branch.

## 80+ gate

Use matched Gameplay/QA views of the west gate and a real house exterior/interior; a north road and school; the mosque approach; the moving Chorsu corridor; and the Panj arrival. Compare fixed-camera daylight, dusk, nighttime without the torch, and actual motion. Rubric: near/mid/far composition 25, models and silhouettes 25, materials and ground contact 20, day/night lighting 15, lived-in detail and stability in motion 15. Judge the common scene types, not just the strongest shot; do not report a village-wide pass without motion and the full set.

Priority after this terrain pass: replace blank foreground-yards at several walkable landmarks with original coherent site dressing, improve wall/door material depth and foliage silhouettes in moving ground views, and cover the incomplete interior/road/Panj comparison set. **Optimize after a visual candidate is accepted**, not in place of art work. Do not treat software rendering or its FPS as a phone acceptance result.

## Evidence in this snapshot

The farther sky silhouette is a daytime-only angular profile from documented local DEM samples, not copied promotional scenery. Native Godot 4.6.3 checks: 301/301 backdrop and streaming-priority cases, 40/40 native approaches and 145 fence contacts, 22/22 visits, 22/22 lighting controls, and 30/30 private vehicle visit checks. These validate scope and basic regressions, not FPS or an art score.
All six matched captured views rendered in Godot 4.6.3 Compatibility. The
night control image was byte-identical with and without the new daytime
skyline. The skyline is clearest behind the orchard; neither this nor the
ground detail establishes the remaining visual acceptance or handset fps.
