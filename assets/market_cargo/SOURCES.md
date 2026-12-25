# Solo market cargo: mesh and material sources

- **Wooden divided crate**: [CheeseBox_01](https://polyhaven.com/a/CheeseBox_01), Gabriel Radić. Native glTF box (not its separate display lid); original worn wood color, dovetails, stamped panels, divider, normals and packed occlusion/roughness/metalness.
- **Galvanized return can**: [Metal Trash Can](https://polyhaven.com/a/metal_trash_can), GurJas Studios. Native clean-set glTF body, both handles and original lid. The publisher displays the lid alongside the can; this game seats it level on the original rim. No duplicate rusty can or scenery included.

Both original models and their PBR materials are [CC0, via Poly Haven](https://polyhaven.com/license). Source glTF vertices, normals, UVs, and triangle indices are used directly, scaled to existing prop footprints. Nothing is a storefront preview, billboard, wireframe or runtime-generated stand-in.

## Runtime

Two shared ArrayMeshes; each uses one draw surface and one 1,024 × 1,024 albedo/ORM/OpenGL-normal set with mipmaps. No extra collision or per-body script. The two mesh resources are requested only when Solo mounts its reactive cargo; title and multiplayer do not preload the art. All bodies retain their original simple colliders, masses, interaction/sleep rules and 90 m visibility range. Original five positions (four local + the single staged Panj bazaar placement) are untouched.

The fitted 6,428-triangle can source is reduced in Godot using the source error metric, down to 1,606 / 802 / 400 / 200 triangles. The crate is 698 / 348 / 108 / 76. On the close-range native GL fixture at 1280×720 and 36° vertical FOV, the actual counters at 0.7, 6, 20, 50 and 85 m were 1,606/802/400/200/200 for the can and 698/348/108/76/76 for the crate. These are per-object submitted geometry numbers, not Android FPS. Offline removal of vertices never used by any retained can LOD reduces its vertex/attribute streams from 69,728 to 20,080 bytes. All 9,024 can triangle corners and all 3,690 crate corners across LODs were checked: same decoded positions, normals, tangents and UVs; same bounds.

## Regenerate outside the game

With Python, NumPy, SciPy, curl, and the project version of Godot 4.6.3:

1. Run `python tools/market_cargo/source.py /tmp/orom-market-cargo`. The script checks publisher file checksums and pins the glTF buffer SHA-256s. Sources and derived geometry JSON go into the supplied scratch directory, not the game.
2. Run `godot --headless --path . --script tools/market_cargo/bake.gd -- /tmp/orom-market-cargo "$PWD/assets/market_cargo"`. The saved ArrayMeshes embed compressed, mipmapped source maps and indexed LODs.
3. Run `godot --headless --path . --script qa/market_cargo_source_art.gd`. For the stock walk/settle/leave/revisit test use `godot --headless --fixed-fps 60 --path . --script qa/yozgand_solo_cargo_walk_test.gd -- --solo-only` on a checkout with stock generated assets.
