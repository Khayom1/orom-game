# F01M04 graphical sources and rights

F01M04 is a new fictional, fully clothed character design for an existing OROM family slot. The neutral studio light and realism bar are arts-direction parameters, not copied source identity. No photograph, family name, address, biographical likeness, or image from the user is read by the builder or present in the GLBs. Do not backfill private identity records. Visual design gender presentation and garments are art choices, not additions to the owner’s roster.

Only archive members listed by SHA-256 in [inputs.lock.json](inputs.lock.json) are supplied to the builder. MakeHuman application code is not executed or distributed by this workflow.

| Data | Copyright / provenance | Use |
| --- | --- | --- |
| [MakeHuman graphical data at a8bc2d5](https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data) ([CC0 notice](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md)) | Data Collection AB, Joel Palmius, Jonas Hauquier, MakeHuman contributors, CC0 1.0 | hm08 topology, native joint landmarks and source weight fields, child macroshapes and local facial deltas read as data. |
| [MakeHuman system assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) | Data Collection AB, Joel Palmius, Jonas Hauquier et al., CC0 1.0 declared in the material and proxy files | Long-sleeved casual shirt and trousers (male_casualsuit01) redesigned in plum/sage; shoes02 with altered sock cut and rigid sole weighting; high-poly eye shells with newly generated irises; fitted rear portion of ponytail01. |
| [Mindfront brows](https://static.makehumancommunity.org/assets/assetpacks/eyebrows01.html) and [lashes](https://static.makehumancommunity.org/assets/assetpacks/eyelashes01.html) | Mindfront, CC0 1.0 | Sparse brows and lashes reduced and refitted against the new face; no image mapping from the user. |

New contributions include the size-specific physical shape, original facial blend, exclusion of the covered body mesh, neutral albedo and micro-normal skin fields, optical iris maps, complete ray-fitted scalp topology and fibre atlas, original look-dev and animation compensation. Two runtime visual levels retain the same twenty-four named joints, inverse binds and in-place curves. Developer-only tools use the [MIT meshoptimizer](https://github.com/zeux/meshoptimizer) and [Apache-2.0 Khronos glTF Validator](https://github.com/KhronosGroup/glTF-Validator) pinned in the npm lock; those tools are not embedded in game binaries.

The published [Creative Commons Zero 1.0 text](https://creativecommons.org/publicdomain/zero/1.0/legalcode.en) applies to the listed upstream visual ingredients. No rights to trademarks, privacy or recognizable people are claimed. The geometric search for a natural render was stopped on the technically validated candidate, not treated as visual or device approval.
