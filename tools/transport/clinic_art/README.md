# Clinic UAZ (offline import only)
Source: [XYZ_HW_Destruction]UAZ-452-new by diSSSlocated (https://sketchfab.com/russian_kOndr), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), https://sketchfab.com/3d-models/xyz-hw-destructionuaz-452-new-4cbad782fab942b2938d23a063cee4fb . The artist describes modelling a UAZ-452, including the original wheel, cab and interior components; the GLB's own attribution confirms title, creator and license. OROM uses adapted vehicle artwork; there is no endorsement or official ambulance identity.

Public original GLB via Objaverse: https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-146/4cbad782fab942b2938d23a063cee4fb.glb . SHA-256 e07474650bad17b76d91b045117ced324486109d1c645ddc7cb838b548e5dd03. The licensed original asset is not copied into the app data. The source's off-vehicle staging scenery, road and signs are excluded.

Adaptation: retained original body panels, doors, windows, wheels and cab; fitted to existing service body's envelope, four circular tyres at 306mm radius matching existing animation; near/far meshes; vertex-colour dielectric paint/trim/optic/glass finishes; corrected normals, re-batched far geometry into one opaque material; fictional OROM signage, brake lamp anchors, and one-time service-only actor limb fit. No changes to service collider, routes, timings, authoritative networking or player physics. The market service body is unchanged.

Rebuild (Blender 4.3.2 and Godot 4.6.3):
```sh
blender -b -t 2 -P tools/transport/clinic_art/adapt_uaz.py -- /path/to/original.glb /tmp/out
for lod in near far; do godot --headless --path . --script res://tools/traffic_art/pack_w202.gd -- /tmp/out/clinic_${lod}.glb "$PWD/assets/panj_service_bodies/clinic_${lod}.scn"; done
```
Then regenerate the shared solar silhouette using tools/traffic_solar_bake/README.md. Existing release quality gates include the native cabin/geometry checks; handset GPU performance requires separate Android measurements.
