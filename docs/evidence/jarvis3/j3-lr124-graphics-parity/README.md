# LR-124 detached graphics parity

**The zero-power ripple guard was within 2 binary32 ULP on this Mesa software fixture, not bit-exact.** No stock, J2, world-stream, frame-admission or Android runtime code is changed. The result applies to the sampled material outputs only.

The adapter extracts the exact stock `ring` and `fragment` bodies and accepts the published J2 variant only when its sole logic change is the zero-power early return. It compiles both into a surfaceless GLES3 wrapper, then compares four RGBA32F attachments per fragment. Both runs use the same original 1024×1024 stream-bed JPEG, decoded to RGBA8 by Pillow and sampled as sRGB8-alpha8. The affinely sampled world coordinates and UV scale use pins from the source; this is not the original Godot mesh, material import, lighting, cameras, or Android pipeline.

## Result and falsification

Desktop EGL 1.5; OpenGL ES 3.2 Mesa 25.0.7-2+deb13u1; `llvmpipe (LLVM 19.1.7, 256 bits)`; two requested LP workers. Eight paired 160×104 cases give 133,120 paired fragments. Cases include default slots, expired and signed-zero slots, mixed and all-six active slots, positive power whose packed age rounds to six, a near-inland control, bounded tiny inputs, and clamped publisher input.

| Readback | Compared components | Different numeric values | Largest absolute difference | Largest binary32 ULP |
|---|---:|---:|---:|---:|
| Albedo + roughness | 532,480 | 2,687 | 2.9802322387695312e-08 | 2 |
| NormalMap + specular | 532,480 | 267 | 1.1920928955078125e-07 | 2 |
| Six raw ring values | 798,720 | 0 | 0 | 0 |

The two material channels had no signed-zero-only differences; the raw ring channels had **265,930 opposite zero signs**, kept separately from numeric differences. The digital material bound checks both ≤2 ULP and ≤2⁻²² absolute. The custom RGB8 inspection conversion had zero changed pixels for both RGB channels across all eight cases; that does not establish float bit parity. `fragment-channel-atlas.png` shows just the mixed active probe: old left, candidate right, gamma-inspection albedo above, linear normal RGB below. It is not a screenshot of the world.

The active-ripple negative control changed 99,823 material components (max 0.11597785353660583) when all positive impulses were removed. A wrong age-shortcut control changed 96,972 material components (max 0.0004002898931503296) when it suppressed a positive impulse whose age packed to exactly six. Neither control may be introduced into the candidate. Metallic-zero and the write sentinel are checked for every fragment.

## Source and acquisition limits

`pins.json` specifies seven exact commit/tree pairs, 24 file paths and Git blob/SHA-256 digests. It does not depend on an active writer or mutable branch name. The J2 physical-queue artifacts, J2 admission correction review, exact offer, and synthetic timing artifact are read-only custody evidence. The synthetic timing artifact has 10,521 intervals (10,599 input timestamps minus one per 78 windows), across 26 traces. It contributes **zero** real device frames; this run contributes none. `source-subset-replay.json` records a separate read-only replay of public physical and ripple modeled sections, not a new performance result, physical candidate activation, admission retest, or replay of any private producer packet.

Historical weather values (wet climate 0.844796951809, fog density 0.02699) establish provenance only. The stream fragment has no direct wet or fog parameter; no wet-surface, fog, native scene, Android FMA/denormal, elapsed time, occupancy, or performance equivalence is implied. The debug targets change shader compilation context. An independently authorized real-GPU stock-scene visual check is a separate test.

## Replay

Run from the package/repository root using Python 3 with Pillow, Git, surfaceless Mesa EGL/GLES and 32-bit floating-point draw attachments. The original byte evidence used Pillow 13.0.0. The test does not silently downgrade to lower-precision attachments or a non-software renderer; exact hashes need the recorded Mesa/Pillow stack. Fetching below populates only a new local bare repository; an existing bare Git object store with all seven pinned commits also works.

```sh
inputs="$(mktemp -d)/sources.git"
git init -q --bare "$inputs"
git --git-dir="$inputs" fetch --depth=1 --no-tags https://github.com/Khayom1/orom-game.git \
  b4b69a392ca76e466fcdce5cdce02d6bed38a5a1:refs/heads/base \
  5e3ed30e2daa1d22a1019f6c2b6ba29652c47d93:refs/heads/ripple \
  b749e2d296c18dc8feadd1c910088b4c408288b9:refs/heads/physical \
  5fe5ba6e41e54571879bd5501f7983176c02f233:refs/heads/a35 \
  b3450cd0fa827afe2a7053d0ef9f43bd21d442e6:refs/heads/custody \
  03966c6010b0c90b83cb1a0d2aeab90b71ecaa4f:refs/heads/wind \
  218257810d4cef564776dc250cfce616b321d545:refs/heads/offer
p=prototypes/jarvis3/j3-lr124-graphics-parity
t=tests/jarvis3/j3-lr124-graphics-parity
d=docs/evidence/jarvis3/j3-lr124-graphics-parity
out="$(mktemp -d)"
export OROM_GRAPHICS_PRODUCER_GIT="$inputs" PYTHONPATH="$PWD/$p"
python3 -B -m unittest discover -s "$t" -v
python3 -OB -m unittest discover -s "$t" -v
LP_NUM_THREADS=2 python3 -B "$p/software_parity.py" --git-dir "$inputs" --image "$out/plain.png" > "$out/plain.json"
LP_NUM_THREADS=2 python3 -OB "$p/software_parity.py" --git-dir "$inputs" --image "$out/optimized.png" > "$out/optimized.json"
cmp "$out/plain.json" "$d/receipt.json"
cmp "$out/optimized.json" "$d/receipt.json"
cmp "$out/plain.png" "$d/fragment-channel-atlas.png"
cmp "$out/optimized.png" "$d/fragment-channel-atlas.png"
sha256sum -c "$d/SOURCE_SHA256SUMS"
```

Both Python modes passed all 16 tests. The two complete software captures produced byte-identical JSON and PNG. A third capture by an independent runner matched both.
