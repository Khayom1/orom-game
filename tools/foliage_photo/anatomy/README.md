Offline rebuild from the official CC0 source linked in the asset README:

1. Blender opens the original Tree Small 02 1K blend with its official
   textures in the source directory. Run:
   blender -b /path/tree.blend --python tools/foliage_photo/anatomy/extract_source.py -- /path/source
2. Bake the original source branch sprays using existing
   tools/foliage_photo/bake_cards.py with the same source path.
3. With NumPy, SciPy, Pillow:
   python tools/foliage_photo/anatomy/reduce_source.py /path/source /path/project
4. Godot 4.6.3 headless --script tools/foliage_photo/anatomy/pack_meshes.gd
   then pack_texture.gd. In a displayed GL Compatibility session, run
   TREE39_OUT=/path/source godot --script tools/foliage_photo/anatomy/bake_far.gd.
5. Temporary bin and PNG are build inputs only; keep persistent res
   resources after successful validation. Test
   qa/yozgand_anatomical_tree_art.gd in actual Godot.
