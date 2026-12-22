# Sole vehicle candidate: BMW M5 CS (F90)

The only intended car for this Unreal slice is the BMW M5 CS, in BMW's original
**Frozen Deep Green metallic** look, with exposed carbon retained where modeled.
The downloaded mesh is not bundled or represented by a substitute.

Candidate: [BMW M5 CS (F90), fvrenbld via Sketchfab](https://sketchfab.com/3d-models/bmw-m5-cs-f90-8f74fb3420e24213aaeea33dc99450a3).
The page marks it **CC Attribution** and approximately **306,000 triangles**.
Verify download/license details and provenance before shipping or redistribution.
Download requires signing in or an authorized Sketchfab download token. Do not
use a game rip or unofficial download endpoints. [BMW reference](https://www.press.bmwgroup.com/asia/article/detail/T0325152EN/the-new-bmw-m5-cs):
deep satin green, existing carbon parts and gold-bronze trim.

After the signed-in download is available, extract it and inspect the real asset:

```bash
blender -b --python-exit-code 3 --python unreal/vehicles/prepare_bmw.py -- /download/scene.gltf --inspect
```

Visually identify the front axis and the exact material slots of the painted body
and carbon. Create a config with `model_id` set to
`8f74fb3420e24213aaeea33dc99450a3`, `confirmed_license` set to the verified
license, `front` set to one of `+Y`, `-Y`, `+X`, `-X`, and
`paint_materials` / `carbon_materials` arrays containing reviewed material names.
Do not put trim, windows or lights in those lists.

```bash
blender -b --python-exit-code 3 --python unreal/vehicles/prepare_bmw.py -- \
  /download/scene.gltf reviewed.json "$OROM_PANJ_STAGE/interchange/orr_bmw_m5_cs.glb"
```

Run the regular preparation step before the BMW command. It writes a separate
provenance file; retain it together with the model and publish attribution
where the licensed asset is used. In the Panj builder set
`OROM_INCLUDE_BMW=1` only with verified files. It then mounts a single static
preview at the street edge. This is not a drivable car, a mobile-ready mesh,
or a claim that 306k triangles at native resolution is usable. Check the
import, make a visually equivalent mobile LOD/art review, then implement the
wheel rig and Chaos vehicle behavior separately before calling it playable.
