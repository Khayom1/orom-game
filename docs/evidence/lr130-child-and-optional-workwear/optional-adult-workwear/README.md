# OROM LR130 original adult workwear

An original oatmeal long-sleeve shirt with an olive V-neck vest: curved arm
scoops, two offset utility pockets and five unbranded fasteners. This replaces
the upper outfit on one exact v1.1 adult; the garment is not layered on top of
its prior jacket. No identity assignment or new age/body/hair model.

- `asset/work_vest_shirt_modular.glb`: 74,580 bytes, 1,164 vertices,
  2,010 triangles, one indexed vertex-color primitive, no texture dependency.
- `asset/work_vest_on_exact_adult_review.glb`: detached fitted preview,
  402,512 → 354,032 bytes and 23 → 16 primitives. All 15 retained
  face/hair/skin/lower-clothing/footwear primitive payloads and materials are
  byte-exact. Exact 21 joints, inverse-bind bytes and eight attachment slots.
- `evidence/`: three reviewed actual Blender 4.3.2 Cycles CPU renders of the
  fitted GLB. A first render informed a shoulder refit before this seal.
- Rest contour slices: 180 paired neck rays with 4.99 mm minimum clearance.
  Each wrist has 44 paired rays (minimum about 3.22 mm), 64 unmatched rays
  excluded per wrist. Three small CPU pose probes show positive triangle area
  ratios ~0.899–1.101. Those glTF CPU poses are not identical to the separate
  Blender bone-local sample. Neither is full cloth/body collision validation.

```sh
set -euo pipefail
sha256sum -c SHA256SUMS
for f in -IB -IOB; do
  python3 "$f" check_work_vest.py | cmp - evidence/portable-replay.json
done
```

To regenerate in your own disposable directory, with `asset/` empty, run
`python3 -IB build_work_vest.py --new-output asset`. To render, create an
empty `evidence/` there and run Blender 4.3.2 against
`render_work_vest.py`. The exact sibling v1.1 input is used read-only and
pinned by hashes. The included images are evidence from this specific renderer,
not a promise of byte-equivalent pixels on all machines.

Native Godot/Android, full retarget/cloth/physics/device performance, other
adult fitting, youth/elder fitting, wardrobe+new hair assembly, release and
independent visual acceptance remain unverified. No stock changes.
