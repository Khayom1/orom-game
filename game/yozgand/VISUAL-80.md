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

## Current-session close art pass

Real-scale photographed CC0 material detail replaces the generated-only close
plaster and earth response while preserving the authored color and all
positions. Existing mapped contacts now darken at walls and terrain paths
wear in place, the eastern open frontage gains original low planting beds,
near-road seed heads receive actual shadows, and the near trees retain their
positions with original high-resolution leaf silhouettes. The existing
opt-in High setting has native viewport resolution and 4× geometry AA for
the private district; other presets are not forced into that option.

Matched camera comparisons at the lane, eastern yards, roofs, field overview
and night control were rendered on desktop Godot 4.6.3. Native stock
High visit 25/25, lighting 22/22, all 145 fence contacts and 40/40 native
gate/approach supports were checked. This does not establish a phone FPS
or a village-wide 80+ grade. Live geometry, motion, interiors and landmark
continuity still must clear the full comparison gate above.

Six authored public-side garden pockets passed the existing location/approach
clearance, without adding collision. Raw photos and reference screenshots
are not included in the repository; only the documented CC0 material maps,
the original leaf artwork, and derived masks are shipped.

### Native house material studies

The original wall colors and textures remain in place on the five tested
houses (addresses 124, 128, 133, 134, 139). Reused CC0 plaster adds reflected
surface grain to selected full-detail meshes without adding emission or
changing their collision. House 134 retains the existing window lighting
and adds a matte weave to its tailored textiles. The other 15 houses are
unchanged by this material pass.

The native 20-house binding check passed. At house 134, the stock visit
movement test passed 7/7 checks, covering 52 waypoints across the yard,
rooms and stairs. Matching daytime and night fixture frames were rendered
on desktop Godot. This does not establish Galaxy A35 performance or an
80+ game-wide graphics grade.

### Panj civic district and the 7.198 km visit route

The continuous route previously available inside the private visit keeps
the same centerline, road markings, lane widths, and collision. The road,
shoulders and nearby field bed reuse the existing photo-sourced mineral
map at metric scale. Mipmapped anisotropic sampling and pixel-footprint
fade suppress unresolved fine normal and color detail. Panj's entrance,
crossing and existing civic promenade use the same restrained relief.
The promenade's non-painted pale stone is less washed out in daylight.
No shape, painted signage, lamp, collider or main-map preset was replaced.

The school, hospital, public reception, bazaar, pharmacy and grocery use
visit-local anisotropic copies for 37 close-range surface bindings. The
copies retain the exact authored base, normal, roughness and emission
textures and keep the distant shells unchanged. This does not claim
that every imported asset is free of aliasing on every device.

Native material and stream tests passed 130/130; transformed civic
arrival support and six gates 61/61. The route alignment/terrain test
passed 1131/1131. Desktop screenshots use fixed cameras at the road,
promenade, and school, with a separate night check. No new APK, handset
FPS, or game-wide 80+ rating is claimed.

### Route CPU optimization without reducing quality

The route retains its exact segment order, tie-breaking and projection but
caches immutable projection vectors and skips repeated segments in the
original nine search cells. A terrain tile stages the same central samples
and its one-cell halo in double precision: 361 cached height reads per
tile instead of 1,445. Mesh counts, normals, UVs, textures, lighting,
streaming distances and collision settings are not reduced or retuned.

Native parity gate: 56,154/56,154 checks, including 14,250 route lookups
(at route vertices, shoulders, bin borders and off-map points) and exact
vertex/normal/UV checks across 144 streamed tiles. Route survey/support
checks passed 1,131/1,131. Run `qa/panj_route_lossless_test.gd` for parity.

On the same Linux Godot 4.6.3 process, seven alternating warmed CPU
samples compared the actual pre/post implementations on matching route
and terrain data. A batch of 10,703 projections had zero output changes
and median time fell from 868 to 192 ms; 40 terrain mesh builds fell
from 45.1 to 25.7 ms. These are isolated CPU measurements, not whole-game
FPS, GPU, APK size, or physical Galaxy A35 performance.
