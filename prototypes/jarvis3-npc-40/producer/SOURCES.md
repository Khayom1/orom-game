# F01M01 • asset lineage

All imported graphical ingredients below are from the published CC0 1.0 collections. The separate MakeHuman application code is not executed, copied into the build or shipped. This producer uses its own data reader. See [MakeHuman's graphical asset license](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.md) and the [CC0 text retained by the project](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md).

| Author / upstream | Exact selected data | Contribution |
| --- | --- | --- |
| [MakeHuman project](https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data), Data Collection AB, Joel Palmius, Jonas Hauquier and contributors | hm08 base, default skeleton, default weights, 48 targets (6 body and 42 face) | Vertex order, control fields, joint landmarks and native skin influences. The generator fits and collapses the rig and retains only dressed/exposed surfaces. |
| [MakeHuman system graphics](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) | male_casualsuit05, shoes01, high-poly eyes, brown_eye | Fitted work jacket, shirt, denim, shoes and eyes. Normal/AO for the jacket on LOD0; shoe surface simplified with sole extrema retained. The transparent eye shell is omitted. |
| [MargaretToigo and Mindfront](https://static.makehumancommunity.org/assets/assetpacks/skins02.html) | toigo_light_skin_male_bronze diffuse and Mindfront Aksel normal map only | Exposed UV islands re-packed for a clothed adult; custom linear-light pigmentation and shallow regional normals. The Aksel diffuse map is not used. |
| [Mindfront](https://static.makehumancommunity.org/assets/assetpacks/eyebrows01.html) | mindfront_eyebrows_12 | Fibre topology projected onto a custom mask and fitted skin-distance grid. |
| [Mindfront](https://static.makehumancommunity.org/assets/assetpacks/eyelashes01.html) | mindfront_eyelashes_03 | Curated strands fitted into short tapered ribbons at close range. |

Each archive URL, SHA-256, member name and member SHA-256 is specified in [inputs.lock.json](inputs.lock.json). The two lockfiles in this directory are build inputs, not blanket licenses to import different characters or packs. No upstream artwork is represented as wholly original. The custom hair, sculpt adjustments, authored facial mix, wardrobe fitting, procedural skin fields, geometry reduction and motions are project work. No personal reference imagery or recognizable copied character is embedded.

The developer-only npm lock pins [meshoptimizer](https://github.com/zeux/meshoptimizer) (MIT) and [Khronos glTF Validator](https://github.com/KhronosGroup/glTF-Validator) (Apache-2.0). They do not run on the phone. Plain glTF integer and float buffers, PNGs and JPEGs are embedded for playback; no mesh compression plug-in is required.
