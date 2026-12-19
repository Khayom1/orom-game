# Ёзғанд, №123: хонаи омӯзгор, механик ва ду хонанда

Дар хонаи №123 қаблан рӯйи се кӯрпа ба мисли боми сафолӣ ва фарши утоқҳои хоб мисли сангҳои хеле калон менамуд. Ҳоло кӯрпаҳо нақши бофта доранд ва тахтаҳои фарш дар остонаи утоқҳо ба анҷом мерасанд. Мизи омӯзгор дафтари санҷидашаванда дорад. Дафтарҳои ду хонанда аз ҳам фарқ мекунанд: барои 16-сола расми геометрӣ ва барои 11-сола машқи ҳисоб. Ин ҷузъиёти бадеии оилаи бозӣ аст; реҷаи ҳаракати NPC ё шахсияти воқеиро ифода намекунад.

![Аз чап нусхаи пешин, аз рост ҳамин ҷой пас аз тағйир](comparison.jpg)

Кадрҳо аз **«Танҳо бозӣ кардан»** дар худи OROM мебошанд. Камераи санҷишӣ дар нусхаи пеш ва баъд дар як ҷой аст; шахс ва тугмаҳои экран танҳо барои акс пинҳонанд. Саҳнаи ҷудогонаи модел нест. Godot 4.6.3, Linux, OpenGL-и нармафзор; ин санҷиши телефони воқеӣ ё тасдиқи 90/100 нест.

| Барои ҳамин хона | Пеш | Баъд |
|---|---:|---:|
| Модел ва ду текстураи воридшуда бо се файли нишондиҳанда, байт | 952 589 | 635 429 |
| Секунҷаҳои манбаъ | 15 763 | 15 765 |
| Қисмҳои кашидашаванда / маводи модел | 5 / 3 | 5 / 3 |
| Шаклҳои бархӯрд | 132 | 132 |
| Нуқтаҳои роҳ: аз утоқи волидон, ба ҳар ду утоқи хонандагон ва бозгашт | 19/19 | 19/19 |
| Масофаи тайшуда, метр; қадамҳои физикӣ бо пой бар замин | 28,39; 1 023/1 023 | 28,39; 1 023/1 023 |

**Reproduction.** Baseline is the resource closure from the signed arm64 0.5.8 preview, SHA-256 `37d7b5af4965854cc349744b8ac8c8bd9ee62176d6d029688e09a1b884291f60` (source `09b1ced4`). Candidate replaces H03's imported scene, textures and remaps in that pack; engine hash is `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. `qa/yozgand_h123_rooms.gd` enters through the Solo button. For fresh-profile captures set `H123_OUT` to an existing directory and pass `-- --android-safe-profile`; add `--route-only` for the stock-avatar walk. The rendered game view is 1280×720, quality 1, scale 0.78, directional sun 0.91 with shadows. Identical placement and camera matrices are used for each A/B pair.

**Scope.** The floor support is the same 67.31 m² rectangle: one additional cut separates the bedrooms from the hall/kitchen finish (+2 coplanar triangles, no new material). The ordered position and normal of every other render triangle are unchanged. The collider digest is `3dce825a51b35ff97ce9671f10d936bb8d671f7b838dbe29c4c6fcd234e17b77` in both runs. Furniture, walls and the mechanic's separate service yard keep their original layout. Docs/QA and this artwork builder are outside the Android export.

**Model data.** The retained mipmapped 768² colour atlas occupies one runtime texture as before. A former plain tile now holds linen, the three separate workbook designs, a bedspread and the boarded finish. The same atlas is exposed at the previously generated name `house_0.jpg` (not duplicated in the GLB); a source-controlled import preset stores it as high-quality lossy WebP with mipmaps. This is disk compression, not a GPU memory or frame-time claim. The 317 160-byte saving refers to the six imported resources above, not a rebuilt APK. A separate Godot Android export-pack selecting only the H03 GLB automatically included all six resources and each matched the candidate replay byte-for-byte. To reproduce the source art with NumPy and Pillow, run `python tools/build_h123_family_finish.py ORIGINAL_H03.glb /separate/output/house.glb` with the untouched 0.5.8 GLB. Copy the committed JPEG import settings alongside the resulting GLB and JPEG. No other home's files are needed or changed by the builder.
