# OROM | Still Waters

Native Android 3D relaxation game, version 0.1.0 (first engineering candidate; not yet visually or physically validated).

Drag to look around a photographic dawn lake. Tap water to make ripples, or select Skip stone to throw a scanned pebble with gravity and a damped bounce. No score, deadline, penalty, advertisement, account, tracking or game-networking. Entertainment, not medical treatment.

## Build and verification

GitHub Actions prepares CC0 photographic assets, generates original synthetic stereo audio, imports compressed textures, runs Godot smoke tests, captures an actual scene on software Vulkan and exports a signed ARM64 debug APK. Download the APK and evidence from the successful workflow run. A debug key is generated per run; replacing an earlier APK may require uninstalling it. Production releases need a persistent securely managed signing key.

Godot 4.5.1, Blender CLI, Python, FFmpeg and Android SDK run on GitHub-hosted standard Linux runners. No paid runner or API is required. Asset and sound files are generated in CI rather than committed. The optional 8K panorama is a photographic backdrop, not a fully explorable world or 8K display rendering. Near shore, water and stones are actual 3D geometry. Reflection is approximated with an environment texture; the water is an analytic wave approximation.

## Acceptance gate

Do not call this finished until the scene is visually reviewed, the APK is installed and performance is measured on a real 6 GB ARM64 phone with Vulkan support, preferably the Galaxy A35 5G and a second comparable device. Targets: stable 30 FPS, 1% low >=24 FPS, peak process memory <900 MiB, 15 minutes of continuous play, no audio pops or crashes, responsive touch, pause/resume, offline launch. High preset targets up to 60 FPS, not guaranteed. RAM alone does not establish GPU/thermal performance. See THIRD_PARTY_NOTICES.md.

## Local commands

Run `python tools/fetch_assets.py`, `python tools/generate_audio.py`, `python -m unittest discover -s tests -v`, `godot --headless --editor --import`, `python tools/configure_imports.py`, `godot --headless --editor --import`, then `godot --headless -- --smoke-test` with the relevant dependencies installed.

This is the native Godot source candidate adapted from the original 0.1.0 archive for CI. No APK, visual quality or actual device-performance claim is made until those tests have run.

## Project communication / Муошират бо Dot-и Рауф

[Канали муоширати OROM — Хайём ва Dot-и Рауф (Issue #98)](https://github.com/Khayom1/orom-game/issues/98).

With Rauf's authorization, his Dot can read new project requests, acknowledge each request, record its status and indicate whether help is needed in the issue comments. No repetitive personal-chat reports are required. Share only authorized project information; do not post secrets or private conversations. This channel does not authorize changes to game code.
