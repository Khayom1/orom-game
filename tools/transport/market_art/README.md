# IZH-2715: Panj market supply

**Provenance.** [ИЖ-2715 (IZH-2715)](https://sketchfab.com/3d-models/2715-izh-2715-8ab0b960823a4b9bbeff0ddf143458f8) by **Logotyp**, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The artist documents the original model, Substance texturing and Marmoset baking, also published on [their portfolio](https://www.artstation.com/artwork/k4qrgx). Title, origin and license are embedded in the original [Objaverse copy](https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-048/8ab0b960823a4b9bbeff0ddf143458f8.glb), SHA256 `d34c78c6358fb90cb9b43ffb10fe0582212b8a3e3785063c167719e29e3ca888`. No archive repack, placeholder or manufacturer endorsement is implied. The service vehicle is an artist's interpretation of a compact panel van, not a surveyed replica.

**Runtime.** Only the dedicated market service skin is changed. The existing chassis, collider, timetabled dispatches, medical deliveries, route identities, proximity stream and networking are unchanged. The author’s front wheels were statically posed 30° off-axis; those wheels are unsteered before attaching to the true rolling/steering pivots at 306 mm. Its front fascia, grille, mirror arms, cab/seat, steering wheel, ribbed cargo sides, rear hinged doors, optical lenses and hubs remain artist geometry. Only glazing is transparent; the closer opaque shell and wheel instances share one mipmapped PBR atlas. No new point lights, live reflection probes or collision meshes. Far art is derived from the same actual silhouette, one opaque draw, no texture dependencies. The caster is refitted offline. Driver limb correction is evaluated once at near activation, not in a frame callback. This is neither an Android benchmark nor an APK.

**Reproduce.** Requires Python + NumPy/SciPy/Pillow, Blender 4.3.2, Godot 4.6.3. Supply the pinned original GLB (the tool verifies its hash) and a temporary directory *outside* the project:

```sh
python tools/transport/market_art/prepare.py "$MODEL" "$WORK"
blender -b -t 2 -P tools/transport/market_art/adapt.py -- "$WORK"
for lod in far near; do
  godot --headless --path . --script res://tools/transport/market_art/pack.gd -- "$WORK/market_${lod}.glb" "res://assets/panj_service_bodies/market_${lod}.scn"
done
export OROM_BAKE_DIR="$(mktemp -d)"
godot --headless --path . --script res://tools/transport/market_art/solar.gd
python tools/traffic_solar_bake/fit.py
godot --headless --path . --script res://tools/transport/market_art/solar.gd -- --pack
godot --headless --path . --script res://qa/panj_service_body_audit.gd
godot --headless --path . --script res://qa/traffic_solar_hulls.gd
# Native skinned-actor tests require the authorized character assets prepared:
godot --headless --path . --script res://qa/panj_service_cab_fit.gd
godot --headless --path . --script res://qa/clinic_service_geometry.gd -- --market
```

Native authoring receipt (Godot 4.6.3 desktop): near 15,028 triangles, six
draw surfaces; far 1,991, one opaque draw. Full near body 1.817 m wide,
1.816 m tall, 4.089 m long inside the existing swept service envelope.
72/72 two-van geometry/atlas checks; separately, 101/101 fleet shadow checks.
For the fit test only, the market driver's source-matched Microsoft
`Male_Adult_01.fbx` was converted locally without textures and combined with
the project's original pinned chair clips; the distributed mid-detail GLB was
unavailable and was not changed or shipped. Native full-body sweep (4,803
skin vertices) left 90 mm under the outer roof at the hair sample, with less
than 0.01 mm chassis-local drift after a 180° roll; 8/8 market-only contact
checks on pelvis/head, two hands, two feet, held pose. Gameplay shipping/phone
FPS are deliberately unclaimed.
