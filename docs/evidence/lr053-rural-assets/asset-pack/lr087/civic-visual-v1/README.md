# LR-097 · Civic asset visual reference and regression guard

[**Open the 24-view contact sheet**](contact-sheet.png) ·
[exact source and pixel receipts](reference.json) ·
[negative controls](controls.json) · [Blender import readback](blender-receipt.json)

Static desktop QA for the accepted fictional
[clinic](https://github.com/Khayom1/orom-game/tree/8e6b7fefacc2710a685c742ac873347f978f840e/docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic),
[school](https://github.com/Khayom1/orom-game/tree/fa4ccb34e8e3119e671ca9023009a531e2d39a64/docs/evidence/lr053-rural-assets/asset-pack/lr087/school) and
[public visitor office](https://github.com/Khayom1/orom-game/tree/2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b/docs/evidence/lr053-rural-assets/asset-pack/lr087/public-office)
pairs. This package contains no duplicate GLBs, third-party graphics, new placement, or actual facility plan.

The render uses the actual indexed triangles, a fixed orthographic camera and local origin per asset, front/angled/rear/entry poses, normalized linear vertex tints, material base factors and the real embedded clinic enamel PNG. Lighting is deterministic reference diffuse shading, not the game's material pipeline. The near and far file always use the same camera and scale. Wide views fit without cropping; entry close-ups intentionally crop the shell. Raw silhouette masks, unlit albedo and lit RGB each have separate SHA-256 witnesses. The CPU sampler deliberately uses the embedded level-zero PNG with nearest/clamp; this does not model hardware minification, mip selection, shadows, PBR, texture residency, draw batching or Android performance.

| Asset | Source triangles near / far | Source draws near / far | Entry pixels that sample clinic enamel near / far |
| --- | ---: | ---: | ---: |
| Clinic | 5,880 / 1,336 | 2 / 2 | 2,718 / 1,710 |
| School | 4,186 / 588 | 3 / 1 | — |
| Visitor office | 2,352 / 580 | 17 / 11 | — |

**The silhouette is not a substitution decision.** School entry masks are identical in this camera, yet the mean absolute shared-pixel albedo difference is 37.33/255 per RGB channel: desks and the parked leaves disappear in the far composition. The visitor entry mask overlaps at 0.9985924 IoU but differs by 29.98/255; the far mouth intentionally closes the visual aperture. Preserve each package's own near-when-exposed/occupied policy and persistent collision contract. Do not attach native collision to the visual LOD. Clinic reports are for these exact immutable files and do not approve another geometry/collision pair. J1 still owns native interaction, visibility timing, actual site, device validation and placement.

## Replay or guard a local candidate

Use Python 3.10+ standard library. From an existing **complete** local checkout with immutable Git objects, prepare the six source files into a disposable directory. The replay is offline and executes none of the assets. It does not checkout or alter any branch.

```sh
root="$(git rev-parse --show-toplevel)"
inputs="$(mktemp -d)"
export GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1
prefix=docs/evidence/lr053-rural-assets/asset-pack/lr087
while read -r commit asset; do
  git -C "$root" cat-file blob "$commit:$prefix/$asset" > "$inputs/$(basename "$asset")" || exit 1
done <<'EOF'
8e6b7fefacc2710a685c742ac873347f978f840e clinic/suman_near.glb
8e6b7fefacc2710a685c742ac873347f978f840e clinic/suman_far.glb
fa4ccb34e8e3119e671ca9023009a531e2d39a64 school/school_near.glb
fa4ccb34e8e3119e671ca9023009a531e2d39a64 school/school_far.glb
2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b public-office/public-office-near.glb
2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b public-office/public-office-far.glb
EOF
python3 -I -B civic_visual.py --inputs "$inputs"
python3 -I -B civic_visual.py --inputs "$inputs" --selftest > "$inputs/controls-replay.json"
cmp "$inputs/controls-replay.json" controls.json
python3 -I -B civic_visual.py --inputs "$inputs" --candidate "school.far=/path/to/proposed.glb"
```

The local candidate gate is **strict visual equivalence** at four reviewed cameras: exact masks, albedo and lit pixels, local bounds, material/sampler and decoded embedded texture identity, and no individual source-budget increase. It returns exit 1 for unsupported/invalid data, 2 for a detected difference or budget increase, 0 only for a pinned replay or a passing candidate guard. Budget fields include byte size, source vertex/triangle/primitive/material records, encoded texture size and a modeled RGBA8 full mip chain. Deliberate art improvements may legitimately be refused; separately review them and create a new pinned reference rather than weakening this guard. Hidden geometry and all other camera poses are not certified. To regenerate the two artifacts byte-for-byte, use the optional **new** directory argument: `--emit /tmp/civic-new-replay`.

Optional Blender 4.3.2 recheck, desktop import only:

```sh
blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 --python blender_import_check.py -- "$inputs"
```

The labeled receipt matches all six imported triangle counts, bounds and embedded enamel images. It is not a rendered-frame or device profile. Ten refusal controls plus one exact-input positive control distinguish unsupported materials/transforms/external files, invalid accessor bounds, palette and roughness changes, silhouette motion, wrong LOD, and valid-but-replaced enamel pixels.

No native scene, gameplay, Android APK, CI workflow, placement, or performance gate was run.
