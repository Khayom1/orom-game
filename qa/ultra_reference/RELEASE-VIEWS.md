# Stock visual release gate (OROM 0.5.8 Android profile)

This QA harness replays the packed game from the real title → Settings → selected quality → Solo, not a stand-alone render of a model. Only a fixed **inspection camera** and hidden controls are used. The player continues to own the same Solo world. Four poses in order: Yozgand's residential gate, longitudinal lane, view between two village gables, Panj school approach. The third pose **does not show the whole valley**. The last requires all six Panj sites to be built and all 63 school-approach foot-support rays to hit the original walk. School is reached by scripted relocation, not by driving there.

Use the same release engine and pack construction; fresh data directories, 1280×720, real software GL or same verified GPU/driver for both sides. `--fixed-fps 60` is deterministic simulation, never a benchmark for 60 or even 30 FPS on a phone. `LP_NUM_THREADS=2`, `OROM_QA_CPUS=0-1` default. Do not start several whole-world captures on low-memory workers.

```sh
export OROM_GODOT=/absolute/Godot_v4.6.3-stable_linux.x86_64
qa/ultra_reference/run_release_views.sh baseline.zip ultra /tmp/base-ultra
qa/ultra_reference/run_release_views.sh candidate.zip ultra /tmp/new-ultra
qa/ultra_reference/run_release_views.sh baseline.zip high /tmp/base-high
qa/ultra_reference/run_release_views.sh candidate.zip high /tmp/new-high
python3 qa/ultra_reference/check_views.py /tmp/base-ultra /tmp/new-ultra --tier ultra --out /tmp/ultra-deltas.json
python3 qa/ultra_reference/check_views.py /tmp/base-high /tmp/new-high --tier high --out /tmp/high-deltas.json
qa/ultra_reference/run_support_gates.sh candidate.zip /tmp/support
```

Controls: packs are identified by SHA-256. Compare only matching camera transforms/FOV/output/internal pixel size/guard=0/MSAA/software GPU. High must be bit-identical in RGB **and** submit the same draws/primitives in every checked view. If it fails, report or fix instead of treating as a pass. For Ultra the script **flags for review** a view gaining >max(10 calls,4%) or >max(6k primitives,6%); these are engineering tripwires, not claims of hardware FPS. Pixel-delta fractions and per-region absolute differences locate changes; they are not an art grade. A small delta might be a plainly useful recess; a large delta might be a broken material or exposure. Inspect both pictures at 100%. No art claims for areas not visible; a physical device is needed to test paced 30 FPS, GPU, heat or sustained play.

Comparison discipline: use an independently sourced Rockstar still only as a private reference in the prior local board. Compare scale and variation of materials, transitions from ground to wall, silhouette variety, foliage height strata, highlights/shadows consistent with the sun, and depth through windows rather than matching unrelated layouts. Never add external reference imagery to the game/export/repository.
