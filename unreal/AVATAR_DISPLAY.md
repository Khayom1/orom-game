# Private static avatar preview (Unreal 5.8)

Optional editor-side input for the existing Panj preview. It displays one unanimated avatar beside
the walking area. It is **not** the player mesh, a rig, a likeness generator, or proof of execution
in Unreal or Android. The first-person pawn, its camera, and all controls remain unchanged.

## Prepare and build locally

1. Keep the private input out of Git. Copy the Unreal project to a disposable directory outside
   any repository. Start an editor preview from this local copy; do not share, commit, or package
   the local map or Content directory created with the private avatar. The generated assets
   contain the visible likeness even if the original GLB remains private.
2. In Blender select a single joined mesh. Apply its transforms, bake modifiers/shape keys and
   remove any rig from the export. Export binary glTF 2.0, Y-up, scale 1 metre/unit, with only the
   mesh selected, without animation. Embed PNG or JPEG textures. Geometry: 120k triangles max.
   The foot level and horizontal midpoint are anchored automatically after native import bounds
   have been checked against the existing Panj axis probe.
3. Set OROM_AVATAR_DISPLAY_GLB to the absolute local GLB path and run the usual script
   in the disposable project with a fresh OROM_PREVIEW_ID. Clear the environment variable
   entirely for ordinary builds and APK packaging. If it is not set, no import or actor occurs.
   The code refuses a Git checkout and CI, and uses a neutral temporary source filename for Unreal
   (automatic reimport is not supported; rebuild in a new local preview).
4. In the map a single stationary avatar appears at the specified ground anchor, with shadows but
   without collision or interaction. The player's first-person view can already approach it.

## Hook in the existing builder

Place avatar_display.py next to build_panj.py and panj_axes.py. Before any import or map
operation, add these two lines in main:

    from avatar_display import prepare, place as place_avatar
    avatar = prepare(PROJECT)

After new_level, after civic mesh helper and before save_current_level, call:

    place_avatar(avatar, import_mesh, mesh,
                 landmark(center, (-8.5, 0.015, 12.5), yaw), yaw, axes)

Review that anchor in the active scene before a private preview; this optional stationary display
actor never becomes a second pawn, blocks navigation, or changes the map when absent. The
builder's mesh callback must accept collides=False and shadow=True.

Offline tests use synthetic geometry, never a real person's likeness:
python -m unittest test_avatar_display.py. Unreal itself must run the import and render before
any screenshot may be described as an in-game avatar.
