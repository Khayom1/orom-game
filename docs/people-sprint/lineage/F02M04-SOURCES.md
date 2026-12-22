# F02M04 graphical inputs and licensing

All graphical ingredients from upstream are CC0; selected archive members,
archive URLs and SHA-256 values are pinned in [inputs.lock.json](inputs.lock.json).
No supplied user photograph, captured identity, copyrighted game avatar,
personal record, placename or account identifier is a build input. No upstream
application code is executed or packaged.

| Upstream | Exact scope in this build |
| --- | --- |
| [MakeHuman asset grant](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.md), [CC0 text](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md) | Pinned hm08 base, default skeletal landmarks and default weights; four 10/25-year morphology targets and a bespoke facial coefficient set. The producer reads data files only. |
| [MakeHuman System Assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) | Fitted male_casualsuit03 long-sleeve garment geometry and textures, shoes06, the high-poly eye mesh without commercial textures, and the young_asian_female source skin diffuse. The source asset filenames are not canonical demographic assertions. Garment grading, textile response and all eye colours are authored for this slot. |
| [Mindfront eyebrows01](https://static.makehumancommunity.org/assets/assetpacks/eyebrows01.html), [eyelashes01](https://static.makehumancommunity.org/assets/assetpacks/eyelashes01.html) | Eyebrow 11 and lashes 03 fibre meshes. Brow pigment is rebaked from fitted fibre positions and the lashes are simplified. |

The scalp ray fit, fibre-coat texture, visible ribbons, nape tie, pore normal and ponytail
topology are procedural original geometry; they do not reuse a stock hair cap.
The youth-specific head/body fitting, pigmentation, waist and sleeves, degree
of asymmetry, palette, hair and iris edits are a new interpretation of one
fictional slot, not a reconstruction of either reference image. The MakeHuman
inputs remain CC0. The optional meshoptimizer MIT and Khronos validator
Apache-2.0 dependencies are authoring-only. No downloaded upstream archives,
personal content, development dependencies or caches are included in this
actor checkpoint.
