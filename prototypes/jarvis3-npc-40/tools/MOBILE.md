# Character source and motion checks

These are standalone asset checks. They do not launch OROM, import its Main scene, export Android, or measure a phone. A structural pass is **not** visual acceptance, an identity count or a gameplay release.

## Reproduce

Use Python 3.11+ with Pillow, NumPy and SciPy. From the folder containing the scripts:

```sh
python3 -B -m unittest -v test_character_audit
python3 -B character_audit.py --profile close path/to/actor.glb
python3 -B character_audit.py --profile world --strict-budget path/to/actor.glb
python3 -B verify_motion.py path/to/actor.glb
python3 -B compare_lods.py path/to/F01M01_LOD0.glb path/to/F01M01_LOD1.glb
```

For the matching **unanimated** OROM 24-joint fitted rig only, generate a new output before the last two checks:

```sh
python3 -B motion.py path/to/rest.glb path/to/actor.glb
```

The audit needs only the standard library plus Pillow for image decoding. Each input is a separate, whole glTF 2.0 asset; supply an actual LOD file when testing that tier. This script does **not** generate LODs or assert that Godot switches them. Exit 1 indicates malformed/unsupported data or a failed contact check; audit returns 2 for exceeded limits only with `--strict-budget`. Ordinary review prints overruns without discarding otherwise valid source. Run locally on trusted project files.

## Per-actor review targets

| Asset tier | Triangles | Surfaces / materials | Joints | Largest side | RGBA8 incl. mips | Raw / ZIP |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| close | 32,000 | 12 / 12 | 128 | 2,048 | 48 MiB | 10 / 4 MiB |
| world | 9,500 | 6 / 6 | 96 | 1,024 | 20 MiB | 6 / 2 MiB |
| crowd | 2,400 | 3 / 3 | 64 | 512 | 4 MiB | 1.5 / 0.5 MiB |

All tiers aim for four or fewer nonzero skin influences per vertex. These are **proposed engineering review thresholds**, not owner requirements or hardware guarantees. As context, the [stock asset notes](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/assets/characters/README.md) describe 7,064–8,732 triangles, 80 bones and up to 1,024-pixel textures. [That revision](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/project.godot) uses the Godot 4.6 Mobile feature tag and enables ETC2/ASTC imports. This does not prove the runtime format of any specific image.

- Submitted counts include every mesh instance and primitive in the default scene. Shared materials and joint nodes are counted once. Surfaces are not measured draw calls. `missing_stock_*` lists are name comparisons with the selected [stock animation driver](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/character_visual.gd), not complete compatibility tests.
- Raw bytes count the exact input plus each referenced external file once. The ZIP comparator uses fixed timestamps, permissions, lexicographically sorted **actual basenames/relative paths**, DEFLATE level 9. Renaming the file changes archive bytes and hash; compare under a consistent name and zlib version. It is not APK/PCK size. Do not sum independent packages to estimate shared resources across families.
- Each declared PNG/JPEG/WebP image is decoded and counted once per image entry, even if unused. The RGBA8 estimate assumes four bytes per texel at every mip through 1×1. The alternate estimate uses 16 bytes per 4×4 block with each mip rounded up separately. Neither estimates mesh memory or process RAM, nor measures VRAM, import time, FPS or device performance.
- This is a constrained review subset of [glTF 2.0](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html), not a full conformance validator. It checks local dependency bounds, active scene references, floats, indices, normal lengths, paired weight/joint sets, skin dimensions, core PBR image/UV references and animation channels. It expects decoded triangles with float positions/normals, weighted deformation and local dependencies below the model folder. Unpack Draco/meshopt first. Optional material extensions are not a complete shader inventory.

## Motion and known host limitation

`motion.py` authors an in-place idle and walk. It requires a topologically ordered, translation-only rest skeleton in metres (+Y up, +Z forward), one packed skin and no earlier clips. It calibrates two leaf ankle pivots and compensates their inverse bind matrices, so no rest vertex moves. A constant-speed stance joins a smooth return swing. The exported cycle scales with proportions and is synchronized to 1.4 m/s at playback rate 1, before any external actor scaling. Other stock actions are not supplied.

`verify_motion.py` independently reconstructs the exported clips, checks bind inverses and loop closure, then samples 201 times per clip by default. It measures each ankle and stock sole marker during authored stance, and replays linear blend skinning on exported vertices within 5 cm of the rest floor. A drift or marker error above 2 mm, penetration past 3 mm, stance gap above 4 mm, or walk clearance below 35 mm fails. These are bounded CPU samples, not all-pose collision certification.

**Stock walking contact remains on hold.** In the unmodified flat-ground stock fixture, the driver can pull both ankles down during swing: its ground correction applies below 230 mm, overlapping this walk’s free swing. Idle support, body travel and import do not establish natural walking contact. Do not change a plausible swing just to clear the threshold. A future isolated host adapter should separate stance from swing based on locomotion phase and floor samples, preserve offsets for sloped ground, and retest both original and new actors before integration. No stock gameplay edit is made here.

## Comparing two levels

`compare_lods.py` requires matching fitted actors. Joint hierarchy and rest transforms, inverse bind matrices and all exported animation key times/values must match. For each of the four named core surfaces, it computes bidirectional point-to-triangle distances for up to 2,048 deterministic samples of unique vertices and triangle centers at rest and a quarter of the way through the exported walk. The source surface is sampled; the target search uses a nearest-vertex upper bound and triangle bounding spheres. This is neither a full Hausdorff distance nor a quality verdict. In particular, the skin group includes neck and hands, hair and lashes are not included, and these measurements cannot establish likeness, texture fidelity, clipping or pop-free runtime transitions.
