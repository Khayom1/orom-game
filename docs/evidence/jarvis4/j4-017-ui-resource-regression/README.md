# J4-017: static mobile UI regression budgets

This offline CLI compares selected resources in two local Git snapshots. It makes
no network requests, executes no game or JavaScript, creates no files itself,
and reads neither saves nor working-tree edits. Use it before a candidate is
proposed for integration, not as permission to integrate.

## Run from the repository root

Requires Git and Python 3, with no Python package dependencies. All selected
commits must exist locally. The `stock` profile is anchored to exact #90. The
`hud` and `phone` profiles are separately anchored to the published standalone
J4-011 and J4-013 commits. Use the appropriate independently assembled candidate
and do not combine prototype and native numbers.

```sh
TOOL=tools/jarvis4/j4-017-ui-resource-regression/ui_budget.py
python3 "$TOOL" --profile stock --candidate HEAD
python3 "$TOOL" --profile hud
python3 "$TOOL" --profile phone
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v -s tests/jarvis4/j4-017-ui-resource-regression
sha256sum -c docs/evidence/jarvis4/j4-017-ui-resource-regression/SHA256SUMS
```

Pass `--repo /path/to/local-checkout` if the tool and checkout are separate. Use
`--candidate COMMIT` to check a candidate; without it, the CLI reproduces the
pinned baseline, not the working tree. Read `findings` for the file/metric,
observed value and bound. Exits: **0** pass, **1** candidate regression or
unmeasured selected resource, **2** tool/input error. A scan with
`complete: false` contains partial metric totals and cannot pass.

## Measurements and checked scope

| Exact profile | Source scope | Files | Raw blob bytes (largest) | Static workload proxies |
| --- | --- | ---: | ---: | --- |
| #90 stock | `game/{phone_ui,phone_map,settings_panel,touch_controls}.gd` | 4 | 90,812 (49,519) | 1 textual frame-hook declaration |
| #90 stock | `assets/phone/icons/` and `assets/phone/wallpaper.svg` | 19 | 17,859 (1,121) | 259 SVG elements |
| J4-011 HUD | standalone contextual HUD tool directory only | 2 | 4,727 (2,977) | 21 HTML start tags |
| J4-013 phone | standalone phone interactions tool directory only | 2 | 4,197 (3,259) | 15 HTML start tags |

Commit IDs, limits and reproducible full-report SHA-256 values are in
`baseline-receipt.json`. To compare a baseline receipt, pipe a profile command
**without** `--candidate` to `sha256sum`.

Raw bytes are Git blob bytes, not compressed downloads or client memory.
The structural counters are static proxies. SVG counts include the root,
unrendered definitions and all child elements, but omit comments. HTML counts
include explicitly written start and self-closing tags; they exclude markup
inside ordinary script bodies and do not count elements created by JavaScript.
The GDScript counter is a lexical top-level `func _process(` /
`func _physics_process(` declaration pattern. It does not resolve script
inheritance and may match text in a multiline string.

The absolute caps set small initial headroom from the checked inputs. Group
file, total byte, maximum file and applicable structural limits are independent.
For each existing file, additions may not exceed
`max(256 bytes, ceil(10% of baseline bytes))` even if the group is still under
budget. A candidate cannot improve the score by quietly dropping a baseline
resource. Unsupported extensions, missing files, symlinks/submodules, Git LFS
pointers and unparseable selected structured sources are findings. These caps
are source-review triggers, not target hardware specifications.

## Validation and limits

Eight synthetic regression cases passed under normal and optimized Python
3.12.16 with Git 2.56.1. These exercised stable output, inclusive byte
boundaries and Tajik UTF-8, each static overhead proxy, group caps, removed
assets, unsupported/malformed/non-regular resources, LFS pointer detection,
missing Git revisions and exclusion of unrelated changes. The real CLI passed
for all three exact profile baselines; the stock profile also passed comparing
the exact J4-013 commit with #90, with zero change in the selected assets.
An independent Git object replay matched the reported sizes and IDs for all
27 selected inputs.

**NOT MEASURED:** Godot import, browser/device runtime, frame time/FPS, input
latency, draw calls, memory, CPU/GPU, thermal behavior and APK size. Dynamic
resource loads, texture decode and shipped-scene traversal are outside the
static scope. For native acceptance, use an authorized target build on a real
target device and record repeatable baseline/candidate traces of the same
HUD, map, settings and phone actions with frame pacing and memory.
