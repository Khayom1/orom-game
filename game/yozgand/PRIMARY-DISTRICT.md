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
