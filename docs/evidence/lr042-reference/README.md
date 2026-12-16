# LR-042 · Android source16 reference, not release acceptance

The [Dec 15 run](https://github.com/Khayom1/orom-game/actions/runs/49544759209) produced
[artifact 16883639785](https://github.com/Khayom1/orom-game/actions/runs/49544759209/artifacts/16883639785)
from [1cefb799](https://github.com/Khayom1/orom-game/tree/1cefb799ad4b6519b02ead0aded31d546c5cdf31).
GitHub listed expiry 2026-12-22 13:39:22 UTC. **Retain the exact original ZIP privately**;
the receipt is not a backup. No key, binary, generated resource or temporary URL belongs in this PR.

[comparison.json](comparison.json) records a local independent Android signature verification,
not just a copy of CI's signer text. The pinned ZIP, APK checksum, badging, signed build
metadata and archived commit agree on the development build. This identifies the reference,
not which bytes are on an owner's phone. The second side is **source plus local bakes** at
[6fab2c41](https://github.com/Khayom1/orom-game/tree/6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21),
not another signed or installed APK. Both Android presets still use versionCode 16.

| Measure | Signed reference's source | Review source |
|---|---:|---:|
| X × Z envelope (m) | 1,536 × 2,048 | 1,536 × 2,048 |
| Rectangle diagonal (m) | 2,560 | 2,560 |
| Sum of named centerlines in plan (m) | 2,786.001 | 3,604.683 |
| Same polylines including grades (m) | 2,789.835 | 3,612.024 |

The owner's approximate 3 km could refer to road lengths, not necessarily map width.
These are sums across distinct routes, not a single unobstructed journey. The ridge
lane and short footpath lie **inside** the old rectangle. The larger-world guard
therefore rejects this candidate. The 3.145728 km² rectangle is **not** measured
traversable area. Road joins mean shared 3D vertices, not continuous driving surfaces.
All four original named road records, both rural village records including homes,
three bridge records and eight original landmarks persist. Sarband's layout source
is unchanged. Of 48 signed settlement resources verified against their manifest, 47
match the candidate bakes byte-for-byte; `sarband_05.res` differs (+12,485 bytes).
A different file size does not prove improved quality.

The normal scene uses perimeter walls tied to `Rural.BOUNDS` in `game/main.gd`.
In both revisions, the foreground cell request radius is 384 m, near physics 80 m,
and foot/car far planes 640 m. None indicates the full map, loaded area, or actual
sight distance. A separate graphics difference merits a matched-device check:
for a hypothetical 2340 × 1080 buffer, automatic Medium's maximum 3D target
changes from 1989 × 918 (source16 `game/main.gd` scale 0.85) to 1560 × 720
(`game/render_budget.gd` cap). This is arithmetic, not an observed frame or FPS.
The signed APK has resolved animal, sparrow texture and vehicle imports; neither
actual spawn visibility nor vehicle handling follows from that fact. Source16
lacks the Pass Wagon script; the review revision applies it specifically to
`family_03_car` at `home_03` in `game/village_vehicle.gd`, not the beach SUV.

## Reproduce without signing or installing

Run from this checkout with both exact Git commits available, Python 3.11+, a JDK
17+ and [Google apksig 8.6.1](https://dl.google.com/dl/android/maven2/com/android/tools/build/apksig/8.6.1/apksig-8.6.1.jar)
(pin checked by `tools/assemble_delivery.py`). Supply the original Actions archive,
not a repack. Use a separate clean candidate worktree prepared with the project's
Godot 4.6.3 import pipeline and `tools/bake_settlements.gd`. The directory is the
one containing the generated manifest and .res files. The checker verifies the
three declared generator source hashes and all listed resources, not the origin
of arbitrary local files or the entire candidate binary.

```sh
python3 -B -m unittest discover -s tests -p test_lr042_reference.py
compare() {
  python3 -B tools/check_lr042_reference.py "$ORIGINAL_ZIP" "$APKSIG_JAR" \
    6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21 \
    --baked-dir "$BAKED_DIR" "$@"
}
compare | diff -u docs/evidence/lr042-reference/comparison.json -
compare --require-expansion  # expected REFUSED here
```

Default success means these specific preservation checks passed. Strict mode
additionally requires a larger containing envelope and a connected surveyed
vertex beyond the old bounds. It rejects an empty border or another road inside.
The literal parser intentionally covers these layouts, not arbitrary GDScript;
review changed syntax or legitimate moves rather than disabling a failed check.
Neither mode certifies runtime quality. Still needed: equivalent saved starts,
on-foot and vehicle traversal/collision, streamed visibility, render, sound,
performance and stability comparisons, then an authorized signed candidate
and physical Galaxy A35 verification. Keep the old reference until these pass.

Technical references consulted 2026-12-16: Android's
[APK v2](https://source.android.com/docs/security/features/apksigning/v2) and
[v3](https://source.android.com/docs/security/features/apksigning/v3) definitions;
Godot 4.6 [camera clipping](https://docs.godotengine.org/en/4.6/classes/class_camera3d.html)
and [3D resolution scaling](https://docs.godotengine.org/en/4.6/tutorials/3d/resolution_scaling.html).
No third-party game content added.
