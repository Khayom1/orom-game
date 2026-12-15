# LR022 — source16 ва capsule: муқоисаи ҷуфт

Ин controller-и алоҳида ду checkout-и мустақилро талаб мекунад:

- baseline: exact `1cefb799ad4b6519b02ead0aded31d546c5cdf31`;
- candidate: exact `b351629552a24459efcce7f8f8c5fee30aa2dad7`;
- шаш файли instrumentation: bytes-и exact commit
  `6fa9d81104d49b51a40d0ff0fb73b8f3399a9980`, дар ҳарду якхела.
  Ин revision snapshot-ҳои live/teardown-и schema-v2 ва counter-ҳои bounded
  preparation-ро сабт мекунад; ҳамаи sample/readiness limits-и609 бетағйиранд.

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
барои ҳар native раванд360с ва deadline-и муштараки native навбати интихобшуда≤600с
нигоҳ медорад. Preflight, copy ва hash/receipt cleanup вақти иловагӣ мегиранд;
600с маҳдудияти тамоми controller нест. Барои slot-и маҳдуд wrapper-и берунӣ
бояд тамоми child-ро, масалан бо660с ва margin-и ошкор, маҳдуд кунад.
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

56 санҷиши pair/cache-и Python воқеан PASS: source/controller-и нодуруст, observer-и
тағйирёфта, фарқи viewport/scale/weather/physics/backend ва ҷуфти нопурра рад
мешаванд. Revision-и аввал бо observer609 source16-ро дар gate-и90с рад кард.
Candidate-и standalone чор block гирифт, вале metadata-и audio shutdown
дар validator рад шуд; ин таърих дар PERFORMANCE_LR022_16.md нигоҳ дошта
шудааст. Controller-и ҳозира observer-и ислоҳшудаи schema-v2-ро pin мекунад;
он ҳанӯз дар муҳаррик иҷро нашудааст.39 санҷиши observer ва56 санҷиши pair/cache
воқеан PASS мебошанд; онҳо натиҷаи Mobile-и ҳанӯз иҷронашуда нестанд.

## Режими алоҳидаи observed-warm

Default `--cache-policy fresh` ҳамоно cache/userdata-и холиро талаб мекунад
ва ҳар cache-seed argument-ро рад мекунад. Run-и нави `observed-warm` номи
дигари run-и cold нест ва омодагӣ ё FPS-и қаблиро иваз намекунад.

Seed танҳо аз standalone observation-и аслии candidate гирифта мешавад.
Origin-и он native exit0 дошт, вале technical receipt-и он **refused** мемонад.
Controller archive-и durable-и аслиро бо SHA-и собит, CRC, native log/raw/
source/engine/backend receipt ва тамоми159 cache file hash санҷида мегирад.
Actual payload8,732,098bytes аст; archive танҳо inventory-ро нигоҳ медорад,
бинобар ин агар payload гум шавад, controller онро сохта ё тахмин намекунад.

Allowlist танҳо ин ду оиларо иҷозат медиҳад:

- `cache/mesa_shader_cache_db/{index,marker,partN/mesa_cache.db,partN/mesa_cache.idx}`;
- `user-data/godot/app_userdata/ОРОМ/shader_cache/ShaderName/64hex/40hex.vulkan.cache`.

Файлҳои save/settings/profile, symlink, hardlink-и consumer ба seed, роҳи
берун аз allowlist, inode-и муштараки ду consumer ва hash-и номувофиқ рад
мешаванд. Ҳар consumer≤2048file/128MiB ва ҳар file≤32MiB маҳдуд аст. Ду
нусхаи мустақил **пеш аз оғози ҳарду муҳаррик** омода мешаванд ва inventory-и
пеш аз онҳо айнан якхела бояд бошад. Хатои copy receipt-и `ready:false`
мегузорад; engine оғоз намешавад. Seed-и аслӣ пешу пас ва дар анҷоми тамоми
навбат аз нав санҷида мешавад. Godot/Mesa метавонад нусхаи consumer-и худро
нав кунад; ин кафолати cache hit ё набудани compilation нест.

Аввал manifest-и explicit, бе engine, дар ҷои нав:

```bash
python3 tools/mobile_quality_profile_pair.py prepare-cache \
  --source-case /tmp/orom-lr022-candidate01/observation \
  --evidence-zip /tmp/orom-lr022-mobile-preserved/OROM-LR022-Mobile-cold-diagnostic.zip \
  --output /tmp/orom-lr022-warm-seed/manifest.json \
  --controller-project /absolute/path/exact-controller-git \
  --controller-commit EXACT_PUBLISHED_CONTROLLER_COMMIT
```

Баъд танҳо дар slot-и иҷозатдодашуда бо **ду input-view-и нави exactsource**,
ҳамон Godot/ICD, ҳамон observer, ҳамон window/scale/physics ва output-и нав:

```bash
python3 tools/mobile_quality_profile_pair.py \
  --baseline /tmp/orom-lr022-source16-v2-view \
  --candidate /tmp/orom-lr022-capsule-v2-view \
  --godot /absolute/path/Godot_v4.6.3-stable_linux.x86_64 \
  --controller-commit EXACT_PUBLISHED_CONTROLLER_COMMIT \
  --output /tmp/orom-lr022-observed-warm-pair \
  --cases static-village --weather fog --wall-budget 600 \
  --cache-policy observed-warm \
  --cache-seed-root /tmp/orom-lr022-candidate01/observation \
  --cache-seed-manifest /tmp/orom-lr022-warm-seed/manifest.json \
  --cache-evidence-zip /tmp/orom-lr022-mobile-preserved/OROM-LR022-Mobile-cold-diagnostic.zip
```

Static pair-и аввал барои қарор пешбинӣ шудааст. Walk/drive ё resolution-и
баланд run-и алоҳида бо ҳамон limits ва иҷозати slot талаб мекунанд.
Ҳеҷ иҷрои observed-warm ҳоло эълон намешавад:95 Python checks actualPASS,
native parse/readiness/render-и revision-и нав ҳанӯз pending аст.
