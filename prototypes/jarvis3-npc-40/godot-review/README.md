# OROM | Portable character review

One trusted, self-contained GLB at a time. This harness is an isolated engineering check. It never starts Main, edits a game checkout, assigns a household, or marks a visual pass. It does not measure device performance, infer identity, or verify an asset's rights. Use only original or redistribution-cleared models.

## Run

From this directory, use Python 3.11+ and the official Linux x86-64 Godot 4.6.3 binary. Set `OROM_GODOT` to its executable. The binary hash is checked before and after the run. Each invocation requires a fresh output directory. The program is offline; it stages a temporary project and verifies the GLB has not changed there.

```sh
python3 -m unittest -v test_review
python3 review.py character.glb --out results/import --require-walk
python3 review.py character.glb --out results/resident --stock-root /path/to/stock --require-feet
python3 review.py character.glb --out results/frames --capture --identity
python3 review.py character.glb --out results/offline --cycles-only --identity --samples 32
```

- The import run checks a fresh Godot PackedScene, surface materials, first rig, animation player and stock naming. Eight walk poses drive a sampled CPU linear blend of up to 192 vertices per surface. Movement greater than 1 mm is counted, not proof of anatomically correct walking. This measurement excludes node transforms and morphs.
- `--stock-root` expects an existing checkout of `Khayom1/orom-game` at `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`. The small allowlist in `stock.json` pins 22 scripts and material dependencies by Git blob ID. The stock game is OROM 0.5.0; the older lake-only default branch is not interchangeable. Nothing in the checkout is written. An isolated copy temporarily resolves NPC slot 1 to the input. It uses the real RuralResident, VillageResident, NPC and CharacterVisual classes and a simulated flat site with a single waypoint, no planner or production roster.
- There are 30 idle and 120 movement ticks at 60 Hz. The report distinguishes capsule-ground contact from the stock foot marker rays. It expects idle then walk, 2.10–2.34 m travel, 1.17 m/s peak speed and at least 148/150 floor ticks. Each marker must be supported for at least 18/20 idle checks and each side must have at least five single-support ticks across 90 steady walking samples. A permanently grounded swing is **not** a pass. Marker positions and movement during support are diagnostics, not shoe geometry or a guarantee of no sliding.
- Exit 4 with `--require-walk` or `--require-feet` means no sampled walking skin movement. Exit 5 with `--require-feet` means the stock proxy check was not met. Without these switches a successful inspection can still report a hold. Other non-zero exits indicate setup, import, render or execution failure.
- `--capture` needs **actual Vulkan display access**. It runs the Mobile renderer on a controlled stage using the 1280×720 / 0.85 render scale project settings. It saves untouched scene frames: front, three-quarter and profile portraits, full body, back, night, and four walk poses when a walk clip exists. Godot captures are in `godot.captures` and SHA-256 hashes in `frames` in `result.json`. Headless mode generates no native pictures. Its configured renderer is not evidence of GPU use.
- `--cycles` adds offline Blender CPU inspection; `--cycles-only` skips Godot. Tested with Blender 4.3.2. These separate 4:5 studio images are not game footage. `--quick` limits ordinary visual views to front and three-quarter. Use `--yaw`, `--face-height`, and `--portrait-span` for atypical proportions; defaults assume a standing adult facing +Z with Y up.
- `--identity` adds two **diagnostic** views after normal captures. In memory only, it gives the skin a neutral material and hides hairstyles, brows and lashes, retaining the dressed body. Requires the names `Face Neck Hands` and `Hairstyle`. Headless runs can check the overrides but do not emit pictures. No diagnostic override counts as final visual evidence.

Inspect the actual source meshes, eyes, hair silhouette, seams, motion, and repeated facial geometry, then review in the complete world and on a real Android device separately. Preserve the original reports and unchanged PNGs together. Generated import logs may contain local paths; do not commit those logs. No input GLB, local assets, render caches or images are bundled here.
