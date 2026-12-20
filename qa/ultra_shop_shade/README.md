# Hand-tied reed sunshade above the shop produce stalls

An authored detail for the rural game shop, not a survey of a real property. The left shade hangs directly over three existing produce stands; the right roll is furled clear of pedestrians. One opaque 672-triangle vertex-colour mesh, 38 m visibility range. No shadow caster, texture, new collider, transparency or idle update. Lower tiers do not load the mesh.

## Verified locally

Stock title → Settings → selected tier → Solo. Same eye-height inspection camera looking at the real shop; same 1280×720 viewport, Godot 4.6.3 software OpenGL and Android runtime profile. Baseline uses Clarity APK imports and all 29 newer runtime source/resource entries through 98c34d8. Candidate replaces the shop script and adds the shade mesh. No APK or real handset frame-time measurement.

Tier | Visible draws | Visible primitives | Pixels with RGB difference >2
---|---:|---:|---:
Ultra | 333 → 334 | 203576 → 204248 | 15461 / 921600
High | 299 → 299 | 197506 → 197506 | 0 / 921600
Low | 208 → 208 | 197506 → 197506 | 0 / 921600

Run geometry_test.gd headless with --main-pack candidate.zip: verifies 9 assertions on both bindings, original 44 colliders, mesh/material budget and placement above stands and outside the doorway.

Run capture.gd as an external --script with the real display, --main-pack <pack>, --fixed-fps 60 and -- --android-safe-profile. Set OROM_COMPARE_PROFILE=low|high|ultra, OROM_COMPARE_PNG to an absolute PNG path and use a fresh XDG_DATA_HOME for each case. Replay both packs separately using identical renderer, resolution, configuration and camera. Desktop WebRTC extension is unavailable in the Android resource replay; Solo does not depend on it. Pre-existing path/terrain coplanarity at the entrance is outside this change.
