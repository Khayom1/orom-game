# F01M02 asset lineage

Original synthetic adult shopworker visual proposal for canonical slot F01M02
(age 34). The silhouette, grooming and wardrobe below are art direction, not a
canonical gender, ancestry, resemblance to a real person or owner approval.
Neither private reference photo was used as an asset, texture, projection, scan
or geometry source. Textures and eyes are physically lit in the GLB.

| Selected upstream data | Publisher / source | Contribution |
| --- | --- | --- |
| hm08 base, default skeleton and weights, 51 target controls at immutable Git SHA `a8bc2d54ff0ac92e78ff71431b1023eda42bf482` | [MakeHuman graphical data](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md), Data Collection AB, Joel Palmius, Jonas Hauquier and contributors (CC0 1.0) | Anatomical topology and deformation sources. F01M02-specific asymmetric sculpt coefficients are authored here. No MakeHuman program code runs in the exporter. |
| `female_casualsuit01`, `shoes04`, `braid01`, opaque surface of fitted high-poly eye proxy | [MakeHuman system graphical assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html), CC0 1.0 | Fitted casual shirt/trousers and shoes, reshaped original braid tail, convex ocular geometry. Stock top logo eliminated by full jersey reweave; upper socks are trimmed/fitted to trouser hem. |
| `onlytheghosts_middle_aged_eurasian_female` diffuse map | [OnlyTheGhosts in skins01](https://static.makehumancommunity.org/assets/assetpacks/skins01.html), CC0 1.0 | Baked exposed skin atlas only. Original procedural modulation adds actual roughness, micro-color, freckles and small lid adjustments. |
| `Aksel_Skin_NRM.png` normal map only | [Mindfront in skins02](https://static.makehumancommunity.org/assets/assetpacks/skins02.html), CC0 1.0 | Shallow visible-skin relief. Aksel face image or identity is not reused. |
| `mindfront_eyebrows_09`, `mindfront_eyelashes_03` geometry | [Mindfront's eyebrows01](https://static.makehumancommunity.org/assets/assetpacks/eyebrows01.html), [eyelashes01](https://static.makehumancommunity.org/assets/assetpacks/eyelashes01.html), CC0 1.0 | Reduced, individually fitted fibers and head rig weights. |

`producer/inputs.lock.json` pins the literal archives and each selected member.
The tooling imports only listed graphics and reads them directly; full source
archives, raw upstream materials and private pictures are never included in the
artifact. Original work includes the bespoke crown's ray-fitted concentric
topology and fiber field, hand/fitting corrections, UV repacking, procedural
irises, material bake, chosen morphology, silhouette and walking animation.
The production candidate guard remains independent of this art review.

MIT Meshoptimizer and Apache-2.0 Khronos glTF Validator are build/development
tools only. No video or third-party runtime mesh decoder is bundled.

