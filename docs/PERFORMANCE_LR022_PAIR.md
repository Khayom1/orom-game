# LR022 — source16 ва capsule: муқоисаи ҷуфт

Ин controller-и алоҳида ду checkout-и мустақилро талаб мекунад:

- baseline: exact `1cefb799ad4b6519b02ead0aded31d546c5cdf31`;
- candidate: exact `b351629552a24459efcce7f8f8c5fee30aa2dad7`;
- шаш файли instrumentation: bytes-и exact commit
  `54513b04ab2e93916d91df67e1c8e4b888dc5c68`, дар ҳарду якхела.
  Ин revision танҳо snapshot-ҳои live/teardown-и schema-v2-ро ҷудо мекунад;
  қадамҳои measurement ва ҳамаи муҳлатҳои observer-и609 бетағйиранд.

Controller runner-и source16-only-ро overwrite ё constant-и онро monkeypatch
намекунад. Validator/inventory-и нашршударо мехонад ва **ҳамон observer-и Godot**
бо ҳамон аргументҳо иҷро мекунад. Diff-и candidate бояд маҳз се runtime ва ду
QA/doc-и пешакӣ эълоншуда бошад. Ҳар tracked blob бояд бо HEAD-и худ мувофиқ
бошад. Assets/imported inputs пешу пас hash мешаванд ва байни ҷуфт якхелаанд.
Ба donor, shader cache-и кӯҳна ё source-и дигар чизе навишта намешавад.

## Шароити собит

Default:1280×720, Balanced30, scale0.85, adaptiveOFF,physics60Hz,time_scale1,
authored fog аз соати14.4. Static-village аввал depth-fogOFF/ON/ON/OFF-ро бо
24warm draw ва60 interval-и воқеӣ мегузаронад. Барои static camera/basis/far,
fog density, sun shadows ва shadow distance бояд байни ҳарду source айнан
якхела бошанд. Static run саҳнаро баъди омодагӣ freeze мекунад; он CPU-и
бозии фаъолро чен намекунад.

Walk-village ва drive-stream бо саҳнаи оддӣ, AI/audio/persistence фаъол,
як initial staging ва input-и аслии keyboard/touch кор мекунанд. Камаш60draw
ва20wall seconds сабт мешаванд. Trajectory/NPC/ҳавои фаъол метавонанд баъди
оғози якхела фарқ кунанд; ҳамаи raw-ҳо нигоҳ дошта мешаванд ва онҳоро
pixel-equivalent ё сабаби ягонаи фарқи FPS наномед.

Муҳлатҳои аслии readiness90с ва sample120с **иваз нашудаанд**. Controller
барои ҳар раванд360с ва барои тамоми навбати интихобшуда≤600с нигоҳ медорад.
Агар case рад шавад ё budget тамом шавад, далел нигоҳ дошта шуда, навбат
меистад. Нокомиро ба PASS табдил додан ё deadline-ро пинҳонӣ дароз кардан
иҷозат нест. Натиҷаи тамоми навбат то анҷоми ҳамаи ҷуфтҳо қабул намешавад.

## Фармон

Танҳо баъди додани native/GPU slot-и холӣ, дар display-и owned ва бо ICD-и
санҷидашуда:

```bash
python3 tools/mobile_quality_profile_pair.py \
  --baseline /tmp/orom-lr022-source16-view \
  --candidate /tmp/orom-lr022-capsule-view \
  --godot /absolute/path/Godot_v4.6.3-stable_linux.x86_64 \
  --controller-commit EXACT_PUBLISHED_CONTROLLER_COMMIT \
  --output /tmp/orom-lr022-pair-fresh \
  --cases static-village walk-village drive-stream \
  --weather fog --wall-budget 600
```

`--cases static-village` ҷуфти аввали маҳдудро ҷудо иҷро мекунад. Clear/open
ё2340×1080 ҳамчун run-и нави шаффоф бо output-и нав иҷро мешаванд; онҳо
baseline-и қаблиро overwrite намекунанд.2340×1080 инчунин aspect ratio-ро
тағйир медиҳад, бинобар ин фарқро танҳо ба pixel count нисбат надиҳед.

Output-и ҳар source/case rawJSON, log, monotonic intervals, native viewport
CPU/GPU availability, process/physics monitors, per-pass draw/primitives,
memory/stream data, originalPNG ва source/engine/ICD proofs дорад.
`process-memory.jsonl` RSS ва host-memory pressure-ро нигоҳ медорад.
`proof.json`-и ҷуфт ба ҳар receipt бо hash ишора мекунад. Fixed-fps истифода
намешавад. Software Vulkan/Linux натиҷаи Samsung A35 нест; external workload
isolation то далели мустақил тасдиқшуда эълон намешавад.

26 санҷиши Python воқеан PASS: source/controller-и нодуруст, observer-и
тағйирёфта, фарқи viewport/scale/weather/physics/backend ва ҷуфти нопурра рад
мешаванд. Revision-и аввал бо observer609 source16-ро дар gate-и90с рад кард.
Candidate-и standalone чор block гирифт, вале metadata-и audio shutdown
дар validator рад шуд; ин таърих дар PERFORMANCE_LR022_16.md нигоҳ дошта
шудааст. Controller-и ҳозира observer-и ислоҳшудаи schema-v2-ро pin мекунад;
он ҳанӯз дар муҳаррик иҷро нашудааст.34 санҷиши observer ва26 санҷиши pair
воқеан PASS мебошанд; онҳо натиҷаи Mobile-и ҳанӯз иҷронашуда нестанд.
