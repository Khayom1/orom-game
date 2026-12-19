# Ёзғанд, хонаи боғдор №124: утоқҳои ду хонанда

Дар аксҳои муқоисавӣ чап ҳолати 0.5.8 пеш аз тағйир аст, рост пас аз он. Ин намуди дохили худи ОРОМ аз **«Танҳо бозӣ кардан»** аст. Камераи санҷишӣ дар ду ҳолат дар як нуқта меистад. Godot 4.6.3 дар Linux бо OpenGL-и нармафзор кор кард; ин акс аз телефони воқеӣ нест.

![Утоқи хонандаи 15-сола: назди миз ва намуди баръакс аз назди кат](comparison.jpg)

Пештар фарши ошёнаи боло аз назди миз мисли сатҳи якранг менамуд. Ҳоло тахтаҳо паҳнои муайян ва пайвандҳои нобаробар доранд. Кӯрпачаҳои ду хонанда аз рӯйи андозаи ҳар кат нақши бофта доранд; ранги тахтаи курсӣ ва раф аз фарш фарқ мекунад. Деворҳо, тирезаҳо, зина, гузаргоҳҳо ва вазифаи хона тағйир наёфтаанд. Ин оилаи боғдор тарҳи бозӣ аст, на тасвири хонаи ягон шахси воқеӣ.

| Санҷиш | Пеш | Баъд |
|---|---:|---:|
| Файли манбаи H05 (байт) | 1 577 424 | 1 568 548 |
| Қисми воридшудаи модели H05 ва матнҳои тасвирияш дар баста (байт) | 582 430 | 576 443 |
| Секунҷаҳо, ҳамаи сатҳҳои дурию наздикӣ | 19 846 | 19 846 |
| Шаклҳои бархӯрд | 202 | 202 |
| Расидан аз назди кат ба миз ва бозгашт | 4/4 нуқта | 4/4 нуқта |
| Қадамҳои физикӣ бо пой дар замин | 102/102 | 102/102 |

The baseline replays game resources extracted from the signed 0.5.8 Android preview (source 09b1ced4). The candidate differs only in the imported H05 GLB and its texture dependencies. The destination/position/normal of every oriented triangle in shell, inside, yard and far LOD is identical. Separating the floor and quilt from mixed surfaces costs one additional shell and one interior material surface near the house. The far mesh is unchanged. Identical neutral image data used by four distinct materials now shares one texture. The size delta is for this model's imported resources and their descriptors, not a rebuilt or signed APK or a handset FPS measurement. Separate fresh profiles matched at quality 1, 1280×720 viewport scaled to 0.78, directional light energy 0.91 with shadows. The ground-floor elder-room control PNG was byte-identical before and after (SHA-256 123396489369dde6bb3f3925f2f9eb09b6aad890fdb1eb2b54df24a0b0b1ac47). The Android-exported resources were replayed on Linux; no graphical score is implied.

To repeat the source transformation, pass the original GLB from commit 09b1ced4 and a distinct output file to `tools/build_h124_upper_rooms.py`. For the Solo check, set `H124_OUT` to an existing output directory and run `qa/yozgand_h124_pupil_review.gd` with `-- --android-safe-profile` in a hydrated Godot 4.6.3 checkout. Start with a fresh user-data directory in both render runs. The headless variant accepts `-- --android-safe-profile --route-only`.
