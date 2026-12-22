# Чашмасор · OROM fictional public reception

The fictional visitor-facing reception is across the village street network from the already integrated school. Its origin is **(309, 92, 1530)**, 58 m from the school's origin. Both buildings face the village from opposite sides. The reception faces west, reaches the east village loop at X=292 via its pedestrian footpath, and has a map pin at the building with routing to its ramp toe at (301.08, 92, 1530). The original road, home and workshop remain unchanged.

The original public-reception art was refined at the entrance and reception counter, then packed as standard self-contained glTF before installation. One pass provides a high-detail close scene with a public waiting room and a separate opaque distant visual. Read the two included GLBs using the normal Godot import pipeline. The roof, ramp, entry and furniture use independent simple collision shapes; camera distance controls LOD with hysteresis. This module streams with the ordinary Chashmasor site. No real facility, non-public rooms, police operations, staffing, vehicle/security systems, LAN messages, or save-schema changes are introduced.

To test using Godot 4.6.3, perform the original project's normal licensed asset preparation and import, then run from the project root:

    godot --headless --path . --script res://qa/reception_mount_test.gd
    godot --headless --path . --script res://qa/reception_surface_test.gd
    godot --headless --path . --script res://qa/reception_walk_test.gd
    godot --headless --path . --script res://qa/civic_map_test.gd

Native desktop/software Mobile renderer checks are not Android device benchmarks. The prior standalone approved GLBs are the baseline for comparisons. New art uses original project geometry, own baked materials and lettering. No images are needed at runtime outside the embedded GLB textures.

## Optimized delivery

| Visual | Approved review GLB | Integrated GLB |
| --- | ---: | ---: |
| Near | 3,081,444 bytes | 2,031,508 bytes |
| Far | 138,984 bytes | 124,120 bytes |

The native matched-camera review saw the added door trim and hardware, post bands and reception desk inlay without a visible quality regression. Checks on the raw refined versus packed near images covered 14 matched Godot Mobile camera frames, all with mean RGB change below 1/255. This is a perceptual QA result, not a claim that lossy images are byte-identical.

SHA-256:
- Near: c6a6c081485f8bcf26d8ed218e8d471e16062847cbe8c205ec08075c2211b424
- Far: 9eb5549dc300b8a537dfdef4d65fce41a50ef61a8ac596894e8856fd127405cd
