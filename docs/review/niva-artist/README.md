# Artist-authored VAZ-2121 Niva 1600 traffic replacement

This is the complete **original artist-created exterior and cabin** adapted to the existing regional Niva traffic role, not an OROM primitive reconstruction or a simple colour replacement. The public CC BY 4.0 donor is [Lada Niva 1600 - ВАЗ-2121 «Нива» by marcteuber](https://sketchfab.com/3d-models/lada-niva-1600-2121-f6f344ba44464afcaecd6e73ac59f50b). The artist explicitly describes creating the model himself over several weeks with Blender, Maya and Substance Painter. The [public Objaverse archive copy](https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-057/f6f344ba44464afcaecd6e73ac59f50b.glb) includes the author's name, source URL and CC-BY-4.0 license in `asset.extras`. Original archive SHA-256: `cccd87352a0d6fbbbb6d3258d2fa46b9c03a91f870bed120e0731048409fa4f9`. No viewer extraction, game rip, account, purchase or unverifiable repost was used. The artist and manufacturer are not represented as endorsing OROM.

Changes: the artist's showroom pose had a lifted bonnet, open left door and raised rear hatch. Return their actual original mesh to its closed assembly matrices; use the matching original door assembly on the opposite side, including window and fittings; align the real body and source wheel geometry to the old Niva metric road profile; preserve dashboard, seats, trim, tires/rims, lamp geometry and source UVs. Mirror the matching original mirror. Omit concealed display-only engine/hinge material and detached demonstration pieces. Preserve original textures, weathering, metal/roughness and normal details with one shared 2048² guarded atlas set; mute extreme yellow paint while retaining original corrosion structure and map clear glass to the artist's actual panes instead of his smashed/opaque presentation windshield. The car remains a visibly weathered used Niva rather than a showroom vehicle. Near and far use source-derived decimation and the same original artist palette. Far glass goes opaque and far interior detail is omitted; physical collisions and road traffic remain unchanged.

Preserve original road envelope, axle positions, wheelbase (2.2423 m), tire radius (0.3488 m), track (1.486 m), traffic trip ID, route admission, collision-body registration and actor identity. A one-time W202-style arm/leg bone fitting for the Niva's real cockpit corrects household drivers' feet and hands, no per-frame IK. The brake visual anchor is revised to the original artist's red tail-optic location (±0.410, 0.690, 1.776 m). The same existing solar shadow proxy remains, shared and non-processing.

## Rebuild source assets
The original download is not copied into the APK or source repository. With Python/NumPy/Pillow, Blender 4.3.2 and pinned Godot 4.6.3:
```sh
curl -fL 'https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-057/f6f344ba44464afcaecd6e73ac59f50b.glb' -o /tmp/niva-artist.glb
python tools/traffic_art/niva_artist/prepare.py /tmp/niva-artist.glb /tmp/niva-derived
blender -b -P tools/traffic_art/niva_artist/adapt.py -- /tmp/niva-derived
godot --headless --path "$PWD" --script res://tools/traffic_art/niva_artist/pack.gd -- /tmp/niva-derived bake
godot --headless --script res://qa/niva_artist_traffic.gd
godot --headless --script res://qa/traffic_solar_hulls.gd
```

CPU-based native evidence is Linux x86_64: actual production regional traffic skin and matching camera setup; the capture is a staging scene, **not Android gameplay or a physical Galaxy A35 benchmark**. The real software renderer is Mesa llvmpipe Compatibility at 960×600 render scale 100%. Original source 315,453 triangles and 35 MB GLB. All three shared artist atlas resources are only loaded when the Niva scenes require them; they add package bytes and shading samples even though near/far draw counts remain unchanged. Physical phone performance is not established and no APK was built.


![Native front, side and rear matched captures](before-after.jpg)

## Final verified results

- Native geometry 3865/3865 including 84 real roster household adult profiles, actual wheel radius/rolling pivots, head/foot clearance, braking lamp anchor, far detail retirement, source texture sharing, and chassis-local vertex identity before/after a 180° chassis roll. 496,859 posed vertices sampled per orientation. Minimum roof clearance 132.2 mm; lowest skinned point 0.416 m above the road. Existing common traffic NPC generated player/Kamol sources were unavailable in this checkout; this does not claim those rigs or actual LAN/device operation were retested.
- Shared shadow tests: 101/101.
- Matched staging scene: near remains 13 submitted draws, far remains 4; skin mesh triangles 13,785 → 14,562 (near, +5.6%) and 6,387 → 6,241 (far, −2.3%). The actual existing vehicle-only geometry surfaces are six near and two far. Render resolution unchanged. The higher-detail normal/albedo/metallic-roughness textures are shared but add about 8.11 MiB of native compressed resource data; do not infer zero performance overhead or 30 FPS.
- The first donor review rejected its damaged opaque windshield and passenger-side door gap; the final asset uses the original matching closed panel and proper clear glass. Both sides and rear now align with the coupe body. See matched screenshots above and exact hashes in native-receipt.json.
