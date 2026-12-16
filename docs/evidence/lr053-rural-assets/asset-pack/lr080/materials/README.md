# Longer ground patterns · LR-080

Two original alternatives to [LR-074 #76](https://github.com/Khayom1/orom-game/pull/76)
at exact commit [84f0351d5660b36647df14403fac173de78c8b2e](https://github.com/Khayom1/orom-game/commit/84f0351d5660b36647df14403fac173de78c8b2e).
The [LR-075 gallery](https://github.com/Khayom1/orom-game/pull/88)
brought out the recurring wet islands across the silt and the repetition
of width and mottling along the cart ruts at practical scale. Neither was an
edge-seam defect. The original low-cost maps, previews and all runtime
files remain untouched.

| Old → alternative | Pixel dimensions | Exact repeat U × V | Authoring change |
|---|---|---|---|
| Canal silt | 256² → 512² | 1.6 × 1.6 → 3.2 × 3.2 m | New damp pool contours and rough dry islands, varied flow streaks and dry crust mineral flecks. |
| Cart lane | 256² → 256 × 512 | 3.2 × 3.2 → 3.2 × 6.4 m | New variable rut width and drift, independent wear, fine aggregate and roughness variation along V. U is intentionally unchanged. |

Neither candidate upsamples, offsets, smooths or stitches the old map.
Silt retains **160 texels/m** and the track **80 texels/m**; periodic noise,
wrapped mineral scatter and derivatives generate all three channels.
Cart ruts remain a pair at nominal 1.31 m spacing. Bands, weather
state, and traction are not simulated. These fictional patterns are
constructed from noise and geometry, not source images or scans.

[Six PNGs and hashes](../../../../../../assets/rural/reference_pack_lr053/lr080/materials/inventory.json)
· [Measurement report](scores.json) · [Generator](make.py) · [Audit](audit.py)

![Same-scale 6.4-by-6.4 metre silt preview: original repeats four islands across; candidate has a longer motif](silt_long.jpg)

![Same-scale 3.2-by-12.8 metre cart preview: two tracks retained; variation along the lane changes](cart_long.jpg)

Top-down CPU diagnostics only; plates render original asset PNGs with the
same UV pitch, directional tangent-space light, matching camera and
linear-light preview filtering. Detail insets keep the same physical window
within each pair. Silt roughness has darker, smoother wet areas. The new
repeat is still visible when viewed over many multiples of the longer period.

## Measured correction

Pearson correlation is the normalized centered product of a signal and its
periodically shifted copy. Albedo uses weighted **encoded** luma here; both
luma and linear roughness are band-limited with a periodic Gaussian
(σ = 5 texels) before measurement only. The reported peak is the maximum
absolute correlation over the old-repeat band (224–288 texels, centered at
one old repeat); exact lag results are in the JSON. A perfectly repeated
copy scores 1, which is what all original target lags do.

| Target | Peak original | Peak candidate central band, luma / roughness |
|---|---:|---:|
| Silt U: 1.4–1.8 m | 1.000 | .336 / .315 |
| Silt V: 1.4–1.8 m | 1.000 | .079 / .079 |
| Cart V: 2.8–3.6 m, raw | 1.000 | .110 / .391 |
| Cart V, subtract each cross-section U-column average | 1.000 | .234 / .199 |

Detrending the cart removes the fixed lateral twin-rut profile so the
longitudinal motif can be inspected; the raw numbers are also shown.
No reduction is claimed across cart U or at the new exact periods.
Independent linear-luma checks with σ = 0, 2, 8 and 16 texels and the
same band also found worst peaks **.376 / .358 silt**, **.351 / .245
detrended cart** (luma / roughness).

Local detail, measured as RMS residual from a separate σ=0.8 texel
Gaussian, stayed within **0.949–1.150×** of original across luma, normal
X/Y and roughness. Mean luma changed from .32569 to .32535 (silt) and
.50847 to .50772 (cart); wet occupancy in silt (roughness below .40)
was 48.97% → 47.67%. This does not imply every detail is identical.
The initial silt candidate had only **0.52×** the baseline roughness
microcontrast; fine crust and wet-grain variation brought it back to
1.15× by this metric. The first cart roughness candidate still scored
.777 in the raw lag band; reauthoring the macropatch strength and rut
roughness variation lowered it to **.391** without dropping the wheel lines.

Worst new edge/interior step ratios are **1.305** silt and **1.071** cart
(below the existing 1.5 threshold); decoded normal length errors remain
under .0055 with positive Z. These numbers check wrap, not visual
repetition. The three maps use the same UV origin, PNGs preserve
albedo RGB8, linear OpenGL +Y normals RGB8 and roughness L8.

## Costs and what to integrate

| Payload, bytes | Original silt | Longer silt | Original cart | Longer cart |
|---|---:|---:|---:|---:|
| Source PNG triplet | 185,561 | 770,613 | 227,832 | 465,899 |
| Full mip ETC2 RGB8 + EAC RG11 + EAC R11 model | 174,816 | 699,104 | 174,816 | 349,600 |
| Albedo-only ETC2 RGB8 mip model | 43,704 | 174,776 | 43,704 | 87,400 |

Total new PNG bytes **1,236,512**. Both candidates replacing the
original textures would add a theoretical **699,072 B** of compressed
payload (~683 KiB): ~4.00× for silt and ~2.00× for cart individually.
The model uses 4 × 4 block counts including complete terminal
levels, 8 B + 16 B + 8 B per combined set. Driver padding, export size,
GPU residency and compression artifacts are not measured.

**Recommend a targeted trial, not replacement by default.** Use the
longer cart lane for isolated visible lanes where 6.4 m V variation is
worth the extra 174,784 B. Keep the original silt for small or
non-contiguous banks; if authoring separated patches, change the UV
origin of disconnected originals jointly across all three channels
(no new texture); do not randomize origins between connected segments.
A similar-budget long-distance option is longer silt **albedo only**
(174,776 modeled bytes, 40 B below the original complete triplet),
flat normal and scalar roughness **only if** the near normal and
roughness aren't resident. It loses the damp/dry glint difference;
retain full maps near raking light. No shader, import profile, native
geometry, collision, phone test, frame-time or release claim.

## Reproduce

Python 3.12.16, NumPy 2.3.5, Pillow 13.0.0 and SciPy 1.17.0.
Shell commands from this folder; BASE names a local exact #76 checkout
or export, and DejaVu system fonts are used for plate labels.

```sh
python3 -B audit.py "$BASE"
out=$(mktemp -d)
python3 -B make.py "$out"
python3 -B plate.py "$BASE" "$out"
cmp "$out/silt_long.jpg" silt_long.jpg
cmp "$out/cart_long.jpg" cart_long.jpg
```

Audit pins all six original PNG hashes, rebuilds all six new PNGs and
inventory byte-for-byte, checks material budget and channel semantics,
and detects the repeated-half negative control. Other library versions
may differ in PNG/JPEG bytes. Original procedural visual patterns
follow the [rural art dedication](../../../../../../assets/rural/LICENSE.txt)
to the extent applicable. Code retains the repository code license.
