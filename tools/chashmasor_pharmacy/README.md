# Chashmasor pharmacy V12 offline source and native rebuild
The pharmacy has its own authoring path. The original grocery V10 source under
`../chashmasor_storefronts` stays untouched. The supplied wrapper verifies the
release source hashes, copies six files into a temporary directory, applies
the pharmacy changes only inside that disposable copy, and builds only the
pharmacy. `pharmacy.py` is the editable geometry and set dressing; the patch
contains the matching UV/texture/AO updates and the optional
pharmacy selection for the temporary compiler and packer.

Usage from a checkout with verified grocery V10 sources:

    GODOT=/path/to/Godot-4.6.3 tools/chashmasor_pharmacy/rebuild.sh /tmp/orom-pharmacy-proof

Requires Python 3 with Pillow/NumPy and system DejaVu fonts, a C++17 compiler,
GNU patch, GNU coreutils and Godot 4.6.3. The output must be new or empty.
The PNG evidence is independent of the authoring workspace. The command will
produce an `author-validation` folder and a separate `runtime` folder.
Only `runtime/pharmacy_{near,far}.scn` are shipping resources. GLBs and their
generated sidecar textures or caches never enter the shipping game. Do not
delete/modify grocery files to install a pharmacy-only change.

Author input/output GLBs reproduce byte-for-byte with the same versions of
the tools; native SCN metadata may vary in another editor workspace. Test
the promoted exact binary resources with `qa/pharmacy_pack_test.gd` and
`qa/storefronts_test.gd` before publishing. The game visit harness and
ordinary installed world assets are required for the direct in-game shots.
