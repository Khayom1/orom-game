# Regional building roof and gable skin (source only)

- **Corrugated Iron**: photographed by Dimitrios Savva, processed by Jenelle van Heerden. [Original](https://polyhaven.com/a/corrugated_iron), [CC0](https://polyhaven.com/license). The publicly released material is 1.12 × 1.12 metres; 1k color, OpenGL normals and roughness are packed at 512². RG = normal XY; B = source luma; A = source roughness. No externally hosted content is fetched at runtime.
- **Japanese Cedar Planks**: Charlotte Baglioni and Rico Cilliers, [original](https://polyhaven.com/a/japanese_cedar_planks), same CC0 license. A 384² grayscale tile derived from the already licensed project source retains grain and seams under local faded paint, rather than pretending Japanese timber is the species in every home.
- Regional form reference, *Energy Efficient Building Methods for Tajikistan*, [Friends of the Earth Norway](https://naturvernforbundet.no/content/uploads/2022/05/MEDIA_FILE_ID_885__REPORT-ENERGY-EFFICIENT-BUILDING-METHODS-FOR-TAJIKISTAN-0309.pdf), roof chapter. Low-valley pitched sheet roofs over timber frames are regionally plausible; specific colors, upper wall infill and household construction are illustrative, not surveyed.
- Only upward pitched existing roof surfaces acquire gravity-aligned sheet courses. Dead-flat trims continue on the prior shader. Fiber-cement keeps a nonmetal response; mineral and painted-metal sheets are different. Gable cladding uses the upper infill tag only. No new node, physics body, change to road/house footprint, material group or shadow pass.
- Each eligible roof fragment replaces the former procedural patina with **one** filtered packed source sample; gables use one filtered grayscale study in place of the multi-sample wall plaster calculation. These counts do not guarantee a phone frame rate. Sheet features smaller than one display pixel fade into the normal field rather than blinking.
- The source files above are assets, not an entire downloaded house. Nothing here changes surveyed silhouettes into a foreign prefab.
- Run `python tools/roof_shell/pack.py DIR assets/yozgand_real/materials/roof_sheet.webp`, using these three source files in DIR:

* `release_diff.jpg` ([source](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/corrugated_iron/corrugated_iron_diff_1k.jpg)) SHA-256: `7f3649dd0d056a55a910146f09b1d5298370696a90f511a255fb4c5715bb4b58`
* `release_nor_gl.jpg` ([source](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/corrugated_iron/corrugated_iron_nor_gl_1k.jpg)) SHA-256: `e98b839ae681ba929eb80f07348c70d0731b48239abe69268effab18420cd271`
* `release_rough.jpg` ([source](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/corrugated_iron/corrugated_iron_rough_1k.jpg)) SHA-256: `1addcfc0210fc101f9f12c8e4dbd7a7d2642a5ef76699a8a485f00b5476af357`

Result hashes:
* `roof_sheet.webp`: `59d4e78f6dda953696c40ebeeb7cddc766fb8ee66ecb16eddfd42056bcac5ab4`, 494406 bytes
* `gable_boards.webp`: `efd1cae1a17308d49edae207a59f27e7104f3207fa1b3e6cde778a81e5aecfc3`, 66652 bytes
