# LR-130 | Loss-aware vehicle-asset optimization

[Verified results](verification/REPORT.md) and [clean replay](verification/README.md).
The exact 24-vehicle [isolated predecessor yard](https://github.com/Khayom1/orom-game/commit/b6a011458cda6d88faa7b4540b2dc9a8e040f846)
and its eight source masters and calibration remain immutable.

- **Approved as an exact detached transport alternative:** 40 rigid
  visual roles retain decoded geometry, indices and materials. Container
  bytes 3,301,444 → 2,491,820 (−24.52%); deterministic ZIP −9.27%.
  Generated assets are reproducible from the published predecessor.
- **Same physical state in the eager-loader yard:** all 24 exact synthetic
  vehicles, 775 controls per edition and 50,320 physical leaf comparisons
  (zero differences), plus fault-detection controls. No stock installation.
- **Separate loader experiment:** much shorter worst measured main-thread
  work at the cost of slower all-24 visibility. It is not a tested combined
  progressive playable path. No measurable generic RAM/load gain from
  changing the container alone.
- **Texture and animation scope:** exact rigid control tests, compressed
  synthetic texture codec probe only, no vehicle textures and no production
  texture savings. Arbitrary skinned/morph inputs are refused; no character
  inventory belongs to this package.

No display, device, A35, FPS, network integration or physical GPU claim;
no gameplay, stock, save, APK, CI, merge or release changes.
