# Sourced exterior street-court props (Code39)
These original artist-made source models replace modeled cuboids and 9-sided pottery in admitted exterior courtyard/market sets, without changing map placement, access logic, foliage or collision. Source models do not imply surveyed real-world occupancy.

| Model | Artist | Original triangles | Runtime triangles |
| --- | --- | ---: | ---: |
| [Painted Wooden Bench](https://polyhaven.com/a/painted_wooden_bench) | Kirill Sannikov | 630 | 630 |
| [Planter Pot Clay](https://polyhaven.com/a/planter_pot_clay) | Amal Kumar | 3080 | 560 |
| [Plastic Crate 01](https://polyhaven.com/a/plastic_crate_01) | PierreB3D | 18320 | 1413 |
| [Planter Box 01](https://polyhaven.com/a/planter_box_01) | James Ray Cock | 8094 | 1200 |

Poly Haven [license](https://polyhaven.com/license): assets are CC0, original work supplied by their creators. See tools/panj/street_source/provenance.json for validated source download hashes and exact runtime resource hashes. Author names remain credited.

The source meshes retain original texcoord charts and smoothed surfaces; Blender collapsed near geometry offline within explicit mobile budgets. Source image maps were downloaded at 1024² and packed into 2048² color, normal and AO/roughness/metallic atlases with dilated 16 px slots. Bench and pottery metallic factor matches original glTF zero. Three native self-contained Basis Universal portable GPU-compressed atlases include mipmaps. Offline Godot meshoptimizer indices are packed separately, with source-matched levels and identical base vertices: bench 630/314/156, pottery 560/206/206, crate 1413/269/269, planter box 1200/538/538. No runtime simplification. Batch generation is once per existing street-court visibility cell, one source-PBR draw surface (not one per object); stock 105 m visibility preserved. No source-image files need to be shipped.

To regenerate in a separate writable workspace, set OROM_STREET_SOURCE_BUILD, run tools/panj/street_source/fetch.py (validated public CC0 files), run Blender background with pack_sources.py, run pack_atlas.py using Python/Pillow/NumPy; run bake.gd headless with source_mesh.json and desired output directory arguments, run lod_bake.gd with the native mesh output folder, run crate_compact.gd once to keep validated high-detail near crate budget, then again run lod_bake.gd to produce final source-matched indices; run portable.gd with atlases directory argument to generate the three portable resources. Copy only derived .res assets to game asset folder after validating original checks and reviewing native renders.
