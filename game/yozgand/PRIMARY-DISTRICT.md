# Primary OROM district

The normal game entry point is the original walking start in Ёзғанд.
Панҷ remains a continuous 7.198 km journey from the village; the menu
offers the existing stock district car. No old coastal world is
instantiated, paused in the background, or shipped in the district
Android resource package. The separate GitHub ref
`archive/orom-coast-before-yozgand-primary` preserves the full old scene,
Android export preset and dependencies. No old save is read, migrated
or deleted, and this district does not yet save the player's world
progress or simulate residents.

The physical pocket handset retains its authored 3D model, hand-pose
check, touchscreen apps, focus camera and real district-world camera
texture. The map app draws the same positions as the district route
mesh, not the old beach or a real-world location. Its media and
settings write into `user://yozgand-panj/phone`. Both phone viewports
are disabled when pocketed; the phone is initialized on first use.
There is no live LAN service or NPC calling in this version.

The Android preset includes only the district and the assets it uses,
plus the documented selected dynamically loaded models. Refresh with
`python3 tools/refresh_district_export.py` after adding dynamic content.
The headless script `qa/yozgand_primary_handset_test.gd` verifies the
normal launch, touch action, grip/focus, route map, lens lifecycle and
car boarding/exit. Use `OROM_DISTRICT_PACK_ONLY=1` when running this
script from outside the checkout against the exported .pck to check
that old scenes and unused resident models are absent. The Android
resource pack is not an installable APK or a Galaxy A35 test.

## On-screen navigation

The circular north-up HUD map follows the current player's actual world
position and heading. It uses the authored village, the real road
vertices, and the transformed Panj street plan and supported civic
entrances, without importing the old coastline. Tap it to see both
settlements in the large map. Drag with one finger and pinch with two;
the touch midpoint anchors zoom. The top-right × restores the small map.
The lower-right locate control recenters only the map. Neither button
nor a gesture teleports or rotates the player, and walking/driving
input is blocked while the large map owns the screen.

`qa/yozgand_minimap_test.gd` and `qa/yozgand_hud_integration_test.gd`
exercise the stock startup, actual viewport touch/mouse events, map
coordinates, tap/cancel, panning, pinching, ×, and returning to gameplay.
No physical Android multitouch test is claimed.

## Spawn-area parking fleet

The village now has 24 separate drivable cars, eight model families and
three paints per family, staged 17.6–76.1 m from the walking spawn.
The first eastbound parking bay, visible in the initial viewing
direction, holds an Opel Astra G. Cars begin frozen and keep solid
collision; walking up to a driver's door presents the normal context
control. Only a boarded vehicle runs its powertrain integrator and
animated wheels. The original optional Sarband 4×4 remains in the menu.

The actual approved site layout preserves the main roads, house and
civic approaches. Native collision/ground verification checks every
bay, every pair of parking envelopes, and all 120 support rays. Minimum
spacing is 1.099 m between the deliberately wider reserved envelopes;
no scene geometry is deleted. The district's 79 runtime checks mount
the eight trims, see 24 individual bodies, test hull clearance, and
use the actual controls to board, move, brake and safely exit an Astra.
The parking oracle has 662 checks and 276 pair comparisons.

Shared model meshes keep all three paints efficient. The premium Astra
uses its authored medium and distant geometry; the heaviest display
mesh from its authoring project is not bundled. The other seven use
the existing public LR-127 model-family geometry with its near/far
variants. The 1.33 MB packed art is reproducible with
`python3 tools/materialize_district_fleet_art.py`. Original car
chassis/gearbox/condition logic is reused without the synthetic test
yard, old identifiers, vehicle owners, LAN or external network service.
No physical Android performance, final exterior-art approval, or APK
release is implied by these Linux native checks.
