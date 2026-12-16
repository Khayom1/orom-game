# LR130 detached older-adult body master

One original, fully clothed fictional older adult: receding grey crop, silver moustache, age lines at forehead and eyes, distinct broad cheeks, forward upper rest, clay wool-style work coat, olive trousers and laced shoes. This is stylized art, not a likeness, a medical model, a population average or a guessed role/identity from the roster.

- This GLB is an independent new body master, not the earlier adult with uniform scale or palette only. All 21 joint and 8 slot semantic names/order remain consistent; each ordered rest point differs. Relative named-bone segment lengths range 0.7646–1.1093 versus the prior original adult. Hips: .918 m; head pivot: 1.452 m with .049 m forward shift. Measured crown including groom: 1.694 m; visual sole rest .009 m.
- New **data-only** central capsule, radius .21 m, full height 1.57 m, center [0,.82,.018]; no collider or gait automatically certified. Same metre/right-handed +Y/+Z semantics, no stock gameplay or roster assignments. The original adult rig input is embedded immutable as a semantic reference for offline reproducibility; no old animation is transferred.
- Actual isolated Blender 4.3.2 CPU import accepted one armature/one skinned mesh, 21 bones and 8 exact bone-parented slots, then rendered the front/three-quarter/portrait PNGs. No game mount. Portable neutral inverse binds, real isolated linear blend pose, 12 malformed changes rejected.
- Asset: 420,632 bytes, 7,233 vertices and 11,892 triangles. No model integration, Android/FPS/device, different ages inferred, donor asset or credentials. Art and animation/prefab acceptance are separate.

```sh
sha256sum -c SHA256SUMS
for mode in -IB -IOB; do
  python3 "$mode" src/verify_character.py | cmp - evidence/portable-replay.json || exit 1
done
```

Only in a detached copy, regenerate `src/create_age_rig.py` and `src/build_character.py` for byte comparison, and use `src/render_character_blender.py` with Blender 4.3.2 in a fresh local profile. No assets external to this package are loaded by the model.
