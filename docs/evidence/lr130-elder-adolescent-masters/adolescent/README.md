# LR130 detached adolescent body master

One original, fully clothed stylized fictional adolescent, not a likeness or a specific age claim. Independently authored narrower upper body/arms, adjusted relative head and lower limbs, rounded cheeks, smaller nose and an asymmetric dark chestnut groom. Aubergine zipped overshirt with mint trim, slate trousers, lined and laced shoes. These are visual geometry and materials rather than an existing adult with new colors or uniform scale.

- One fully skinned original GLB: 389,704 bytes, 6,724 vertices, 10,990 triangles, 22 material primitives. Crown 1.563m, visual soles 0.009m above origin.
- 21 joints and 8 anchors share only original semantic name/order and metre/+Y up/+Z forward. Every rest datum moved in 3D or by local proportion. Segment lengths relative to the adult range 0.7885–0.9665. New **data-only** central capsule radius 0.18m, full height 1.45m, center [0,0.755,-0.006]. This does not register a colliding shape, authorize locomotion or legitimize older meshes, clothing or animations on this body.
- Both portable execution modes have identical results: recognized neutral inverse binds, local three-bone synthetic pose, movement in 3,712 vertices and the opposite arm stationary; reject 12 bad cases. Actual isolated Blender 4.3.2 import sees one armature/skinned mesh, 21 exact bones and 8 correctly bone-parented anchors; all three actual preview images included.
- No game mount, roster/custody, gameplay, animation assignment, donor media, clips, stocks, loading of older scenes, device, APK or FPS claims. No child master made; adolescent art does not stand in for a younger child.

```sh
sha256sum -c SHA256SUMS
for mode in -IB -IOB; do
  python3 "$mode" src/verify_character.py | cmp - evidence/portable-replay.json || exit 1
done
```

Run `src/create_age_rig.py` and `src/build_character.py` in a separate copy to rebuild; use `src/render_character_blender.py` in a separate Blender 4.3.2 profile to reproduce views.
