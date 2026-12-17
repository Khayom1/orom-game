# F01M01 • offline character build

**Design review only.** This is one newly authored interpretation of one roster slot, not a completed family or a set of interchangeable NPCs. The two levels below represent the **same** adult. The appearance is an art choice, not additional canonical biographical data. No supplied portrait, private image, address, name, photo projection or saved game is an input.

| Detail | File | Vertices¹ | Triangles | Surfaces | GLB bytes |
| --- | --- | ---: | ---: | ---: | ---: |
| Close | F01M01_LOD0.glb | 22,256 | 31,958 | 7 | 2,993,588 |
| World | F01M01_LOD1.glb | 6,176 | 9,435 | 6 | 719,528 |

¹ After UV splitting; both use the same 24-joint rig, four or fewer influences and in-place idle and walking clips. LOD1 removes lashes and extra shader inputs, simplifies the dressed geometry with a normal/UV/weight-aware reducer and regenerates a less dense hair groom. It is for distance only. Use one representation at a time. Neither an automatic game LOD switch nor budget on any physical phone has been demonstrated by this build. Do not multiply standalone compressed sizes into an assumed performance result.

## Reproduce on a workstation

Run these commands in this folder, with the sibling `../tools/motion.py` and `../tools/character_audit.py` from the same checkout. The clean-room environment used CPython 3.12.16, NumPy 2.3.5, SciPy 1.17.0, Pillow 13.0.0, Node 24.24.0 on Linux x86-64. Build tool and codec differences can change output bytes. Use a disposable checkout or a separate working copy outside any Godot import path.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
npm --prefix devdeps ci --ignore-scripts --no-audit --no-fund
python prepare_assets.py --download
python -B rebuild.py
```

* `prepare_assets.py` is opt-in. The five original archives total 417,073,113 bytes on the authoring machine, **not** the phone. It verifies each SHA-256 before extracting only 72 allowlisted data files and checks each member independently. If a mirror updates its archives the build stops; do not silently update the lock. To work offline, supply exact archives by `cache_name` and use `python prepare_assets.py --cache /path/to/archive-cache` with dependencies installed.
* `rebuild.py` writes the baked bind-pose model, source-vertex correspondence and final animated GLB for each level to an empty `out/`. It checks final SHA-256 and runs the Khronos validator. Only the animated outputs are review candidates. The temporary bind exports and input packs are not game assets to ship.
* The base body is fitted, overlaid by proxy garments, culled under them and re-atlased to exposed regions. Fitted eyelid contours and articulated eyes supplement 42 head-shape controls. This build includes original strand cards and scalp fitting, brow strand projection, physical stubble/pores computed on surface samples, relaxed fingers and reduced shoes. It uses the optional glTF specular extension as a hint; material response varies between renderers.
* Expected final hashes are listed in `rebuild.py`. Replay motion independently with `python ../tools/verify_motion.py out/F01M01_LOD0.glb` and similarly for LOD1. Ground contact checks are mathematical bind/clip checks; stock IK and device behavior are distinct.
* **Still open:** art approval against the owner's high-detail benchmark, hairline/temple blending and skin close-up realism, animated garment/silhouette continuity across LODs, more than the two motion clips, real game lighting, device profiling, and other people. Do not use this actor as a visual clone template. The designated face and groom calibration are for this adult only. This is not a child-sizing method.

## Sources and rights

See [SOURCES.md](SOURCES.md) and [the archive/member lock](inputs.lock.json). Build data, private references and downloaded programs are not committed here.
