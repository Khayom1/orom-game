# Кори рендер: об ва дарахтони боғ

Ин ислоҳи маҳдуд баъд аз профили воқеии source15,
`5ca979591d8760753b10b6f8de190d0eee429306`, омода шуд. Профили қаблӣ,
тасвирҳо ва натиҷаи сусттари соҳил бояд нигоҳ дошта шаванд. Нусхаи
recovered candidate баъд аз қатъи муҳит аз код ва reference-и GitHub
барқарор шудааст. То иҷрои санҷиши нав **PASS-и муҳаррик ё афзоиши FPS
эълон намешавад**. Панҷ санҷиши матнии Python дар муҳити барқароршуда
гузаштанд; онҳо ҷойи санҷиши воқеии рендерро намегиранд.

## Ду ислоҳи маҳдуд

Дар об ҳисобкунии дуюми пурраи осмон барои уфуқ ҳатто дар масофаи то
95 м иҷро мешуд, дар ҳоле ки вазни он дар натиҷаи пиксел сифр аст.
Ислоҳ танҳо ин кори беасарро мегузаронад. Мавҷ, лаппиш, ранг, масофаи
омезиши уфуқ, абр, офтоб, шаб ва туман ҳифз мешаванд.

`lit_sky_prepared` ҳамон ифодаҳои рӯшноии source15-ро мегирад. UV ва
`dFdx`/`dFdy` барои LOD пеш аз шохаи вобаста ба масофаи пиксел ҳисоб
мешаванд; дохили шоха танҳо `textureLod` ва ҳисобҳои бидуни derivative
мемонанд. `if`-и одӣ атрофи функсияи пешина барои ин кор дуруст набуд.

Боғ 30 дарахт дошт, вале ҳар MultiMesh ҳамаи 30 transform-ро дар ҳар
LOD такрор мекард. Муҳаррик масофаи тамоми MultiMesh-ро аз маркази AABB
мегирад. Наздик будани марказ метавонад ҳамаи дарахтҳоро бо модели гарони
наздик ирсол кунад, ҳатто агар баъзеашон дур бошанд.

`game/orchard_lod.gd` танҳо ҳамин боғи собитро ислоҳ мекунад. Шаш буфери
ранг — пӯсту барг барои се LOD — аз аввал ҷой барои 30 transform доранд.
Дарахтҳо аз рӯйи масофаи консервативӣ то ҳаҷми шоху барг ба ин буферҳо
тақсим мешаванд. Ҳангоми тағйир наёфтани узвият transform аз нав фиристода
намешавад. Санҷиши даврӣ чор маротиба дар сония ва санҷиши сабуки
ҳаракат/ивазшавии камера гузаришро идора мекунанд.

Ҳамаи 30 transform, seed, mesh, material, collision-и тана ва ду batch-и
сабуки соя нигоҳ дошта мешаванд. Буферҳо аз нав калон намешаванд. Ҳангоми
иваз шудани index интерполятсияи transform аз нав оғоз мешавад, то дарахт
аз ҷойи дарахти дигар «напаррад». AABB ҳаракати барг аз шамолро ҳам дар
бар мегирад. Сохтмони зинавии растаниҳои дигари 64-метрӣ ва golden
fixture-и он тағйир дода нашудаанд.

Камераи асосии фаъоли Viewport ва камераи воқеии телефони кушода ба назар
гирифта мешаванд. Viewport-и хомӯши телефон талаботи визуалӣ намедиҳад.
Мавқеи дӯстони LAN барои боркунии ҷаҳон мемонад; он сифати рендери
дарахтони дури экрани ин бозигарро маҷбуран баланд намекунад. Манбаъҳои
камера як бор пас аз `ProductWorld.setup` сабт мешаванд, бе ҷустуҷӯи
дарахти Node-ҳо дар ҳар frame:

```gdscript
rural_world.set_render_camera_sources(get_viewport(), products.phone.camera_viewport)
```

## Reference ва санҷиш

`qa/fixtures/render_work_5ca9795.json` commit, Git blob ва SHA-256-и се
файли дақиқи source15-ро сабт мекунад. Файлҳои аслии shader ва assembly
дар `qa/fixtures/` нигоҳ дошта шудаанд. Барои компилятсияи reference-и
об танҳо суроғаи include ба include-и ҳамон source15 равона мешавад;
байтҳои reference-и сабтшуда тағйир намеёбанд.

| Санҷиш | Чиро месанҷад | Натиҷа / marker |
|---|---|---|
| `tests/test_render_work.py` | Hash-и reference; ҳамон математикаи рӯшноӣ; derivative берун аз шоха; ҳифзи қисми пешинаи об | Натиҷаи Python |
| `qa/orchard_lod_test.gd` | Mesh/material/transform/collision-и воқеӣ; узвияти ягонаи 30 дарахт; bounds; камераи телефон; набудани upload-и такрории беҳаракат | `build/orchard-lod.json`, `OROM_ORCHARD_LOD_OK` |
| `qa/render_work_capture.gd` | A/B-и воқеии Mobile дар як саҳна, баъд аз ором шудани streaming; рӯз/шаб/борон/туман/seam; назди дарахт; primitives ва wall-time-и ABBA | `build/render-work.json`, `OROM_RENDER_WORK_OK` |

Фармонҳо баъд аз омода будани ассетҳо ва import-и муҳаррики расмии
Godot 4.6.3:

```bash
python -m unittest discover -s tests -p test_render_work.py -v
"$OROM_GODOT" --headless --path . --script res://qa/orchard_lod_test.gd
OROM_RENDER_METHOD=mobile OROM_RENDER_TIMEOUT=600 \
  python tools/local_render.py --script res://qa/render_work_capture.gd
```

`OROM_GODOT` бояд ба binary-и тасдиқшудаи расмӣ ишора кунад. Барои муҳити
маҳаллии Mesa, агар лозим бошад, `VK_ICD_FILENAMES` бо ICD-и воқеан
санҷидашуда дода мешавад. `local_render.py` hash-и муҳаррикро пешу пас
аз иҷро месанҷад.

## Маънои ченкунӣ

Қабл аз ҳар марҳилаи A/B ҳамаи jobs-и terrain, unload, бино ва decor-и
ҳамон минтақа анҷом меёбанд. Вақти интизорӣ ва diagnostics ҷудо сабт
мешаванд. Сипас камера ва симулятсия барои муқоисаи якхелаи рендер собит
мемонанд. Ин тарзи ҷудо кардани кори рендер аст; кори пурраи shipping
CPU, садо ва autosave-ро чен намекунад.

ABBA reference→candidate→candidate→reference-ро бо 18 frame гармкунӣ
ва 60 фосилаи воқеии wall-clock барои ҳар гузариш мегирад. Raw intervals,
draw calls, primitives, memory, renderer, adapter, source hashes ва
тасвирҳои ҳар ҷуфт сабт мешаванд. `--fixed-fps` ва MovieMaker истифода
намешаванд. FPS аз шумораи frame-и видеои рамзгузоришуда ҳисоб намешавад.

Кам шудани resource triangles худ аз худ беҳбудии frame time-ро исбот
намекунад: ҷудо шудани LOD метавонад draw call-и рангро аз 2 ба 4 ё 6
расонад. Натиҷаи воқеӣ бояд ҳамин савдои CPU/GPU-ро нишон диҳад. Дар
шароити llvmpipe натиҷа танҳо ба host-и нармафзории ҳамон санҷиш дахл
дорад; барои Galaxy A35, ҳарорат ва батарея далел нест.

Профили таърихии source15 ҳангоми streaming-и фаъол гирифта шуда буд.
Ин A/B-и оромшуда онро иваз намекунад. Қабули ислоҳ ҳам ҳифзи сифати
наздик ва ҳам натиҷаи ченшудаи кори камтарро талаб мекунад.

## Манбаъҳои муҳаррик

- [Godot 4.6: MultiMesh all-or-none culling](https://docs.godotengine.org/en/4.6/tutorials/performance/using_multimesh.html)
- [Godot 4.6: buffers, visible count ва custom AABB](https://docs.godotengine.org/en/4.6/classes/class_multimesh.html)
- [Godot 4.6.3: visibility-range centre ва distance check](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_scene_cull.cpp)
- [Khronos GLSL 4.60, §8.14.1: derivatives ва nonuniform control flow](https://registry.khronos.org/OpenGL/specs/gl/GLSLangSpec.4.60.pdf)
