# Storefront model sources (offline, not shipped)

The working assets in assets/storefronts are four self-contained Godot 4.6.3
PackedScenes. These procedural sources generate ordinary, authored GLTF/GLB
models in a separate fixture and assemble the same native scenes. The mesh,
textures, placement, art and product catalogs are fictional; no third-party
images, real shops, medicines, online services, prices or vendors.

Requires Python 3 with Pillow/NumPy, a C++17 compiler, system DejaVu Sans/Serif Bold fonts and
Godot 4.6.3. Typography is rasterized; fonts are not shipped. Build the four
draft-independent source GLBs, inspect their geometry or texture atlases,
then use the compiler. Do not put the source GLBs or editor-generated JPEG
files into the shipping assets:

    mkdir -p /tmp/chashmasor-shop-source
    printf 'config_version=5\n\n[application]\nconfig/name="Chashmasor Storefront Compiler"\n' > /tmp/chashmasor-shop-source/project.godot
    g++ -O3 -std=c++17 tools/chashmasor_storefronts/ao.cpp -o /tmp/chashmasor-shop-source/local-ao
    python3 tools/chashmasor_storefronts/build.py --stage /tmp/chashmasor-shop-source --ao-exec /tmp/chashmasor-shop-source/local-ao
    cp tools/chashmasor_storefronts/pack.gd /tmp/chashmasor-shop-source/
    godot --headless --path /tmp/chashmasor-shop-source --editor --import
    godot --headless --path /tmp/chashmasor-shop-source --script res://pack.gd -- lossy

The compiler creates four author test scenarios under optimized/lossy.
For the grocery-only release take just grocery_near.scn and
grocery_far.scn. Delete the old two grocery GLBs from the shipping folder,
never any pharmacy GLB. Do not copy the generated art GLBs, local JPEG
sidecars, or any editor/import state.
The packed
For this release adopt only grocery_far.scn and grocery_near.scn. Keep the previous pharmacy GLBs.
resources use accepted core glTF inputs and Godot's PortableCompressedTexture2D
(with mipmaps) and ResourceSaver's native compression. The compression stage
ships the maps, not paths that require the original GLBs. The target codec
uses WebP color/roughness and lossless normal maps; this is packaged-data and
source size reduction, not a claim of GPU-compressed textures on all phones.

The build is offline and deterministic in source GLBs with the same Pillow,
NumPy and DejaVu versions. Native scene bytes may differ with an editor's
generated resource UID. Verify new packages with qa/grocery_pack_test.gd
and qa/storefronts_test.gd and inspect the actual town after any changes.
