# Rural traffic art: original works, licences and changes

The following distinct original meshes are licensed **[Creative Commons Attribution 4.0 International (CC BY 4.0)](https://creativecommons.org/licenses/by/4.0/)**. Art modifications described below are by OROM contributors. The authors and vehicle manufacturers do not endorse this project. Keep these credits and links in the distributed game's accessible third-party notices and with redistributed assets. These credits cover only the named art.

* **[Old Car - VAZ 2107](https://sketchfab.com/3d-models/old-car-vaz-2107-91270dab9d1a47c7ba7ffaaf8c8b0beb)** by **[Arkady Gribachev (prephonat)](https://sketchfab.com/prephonat)**. CC BY 4.0. [Public original glTF copy in Objaverse](https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-134/91270dab9d1a47c7ba7ffaaf8c8b0beb.glb). Original SHA-256: `7edd98d8001ee394693fa506116c6933681bf095bd506508a4960a20dee90bc8`. Modified: unified coordinate system, physical size and grounding; separated four original wheels/rims/hubs with local roll pivots; adjusted window transparency; optimized original colour and normal maps, authored roughness values, created distance LODs, and exported self-contained Godot scenes. Weathered original body and interior retained.
* **[Lada Niva Low Poly](https://sketchfab.com/3d-models/lada-niva-low-poly-f685db8377ef4979839d7a99d63aeb8f)** by **[kuwalol93](https://sketchfab.com/kuwalol93)**. CC BY 4.0. [Public original glTF copy in Objaverse](https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-091/f685db8377ef4979839d7a99d63aeb8f.glb). Original SHA-256: `a0d7ea5be482335d300bf78deda5e610d7609908957d8622122c2e0575df2222`. Modified: unified coordinates, scale and grounding; regrouped artist's wheels around four local pivots; corrected inconsistent face winding; modeled steel rim details, lamp optics, seats/headrests, bench, dash, steering wheel and cabin floor; tuned paint, indicators, brake lenses and transparent glazing. Original material colour/metal/roughness were batched into small palettes and distance LODs were made for Godot.

Both source GLBs embed author, title, CC BY 4.0 and artist URL in `asset.extras`; original bytes intentionally excluded from the shipping assets. Model names identify the depicted vehicles; the license of the artwork does not imply trademark rights.

## Native bundle validation

Measured in Godot 4.6.3 after loading the four independent PackedScenes. Each has zero external resource dependencies and no scripts/collision shapes/cameras/lights. Measurements below describe the assets, not device FPS.

| Asset | Triangles | Mesh surfaces | Packed bytes | SHA-256 |
|:--|--:|--:|--:|:--|
| VAZ 2107 near | 19,905 | 10 | 615,744 | `dab95109efc1583b754cd6865b0524b20dcbed7a454444ac1ef62eb3a9cfa15f` |
| VAZ 2107 far | 4,422 | 10 | 189,933 | `9d5a1250d3499e83de0c91b57d01cdb7b189220a0b5ac56cb70dc31926bda74d` |
| Niva near | 13,785 | 6 | 189,178 | `691b258ea336d2639a13177b205954a835a498899600e167d4305d51e6661eda` |
| Niva far | 6,387 | 2 | 96,311 | `773b73356398db7c73394f7cdf3ca63539ba1ef65d021bd16aebf0444bd6abff` |
