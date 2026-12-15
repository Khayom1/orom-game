# LR022: ченкунии сабаби FPS дар source16

Ин нозири алоҳида ба source `1cefb799ad4b6519b02ead0aded31d546c5cdf31`
тааллуқ дорад. Файлҳои бозӣ тағйир дода нашудаанд. Гузориши соҳиб — тақрибан
10–20 FPS дар деҳа ва туман — сабаби ин ташхис аст; танзимот ва шароити дақиқи
он ченкунии дастгоҳ ҳоло маълум нестанд.

## Ду саволи ҷудогона

`static-open` ва `static-village` баъди омодагии воқеии terrain/decor ҳамаи
коркарди саҳнаро бозмедоранд. Чор блоки OFF/ON/ON/OFF танҳо
`Environment.fog_enabled`-ро иваз мекунанд. Камера, моделҳо, нури офтоб,
зичии муқарраршуда, mist-и shader-и осмон/об ва ҳолати ҳаво якхела мемонанд.
Ин ченкунии **қисмати depth fog** аст; натиҷаи CPU-и бозии фаъол ё тамоми
обу ҳаво нест. Shader TIME метавонад идома ёбад.

Омодасозии пеш аз ченкунӣ render loop-ро муваққатан хомӯш мекунад ва танҳо
builder-ҳои terrain/decor-ро пеш мебарад. Баъд ҳолати оддии саҳна барқарор
мешавад ва пеш аз ҳар блок24draw-и воқеӣ гарм мешавад. Ин вақти омодасозӣ
ба cold-start ё FPS дохил намешавад. Ин роҳи render-isolation ҳанӯз receipt-и
муваффақ надорад; сабаби онро аз натиҷаи CPU-и бозии фаъол ҷудо нигоҳ доред.

`walk-village` ва `drive-stream` саҳнаи оддии бозиро истифода мебаранд:
`inspection=false`, садо, AI, физика, streaming ва autosave фаъоланд. Танҳо
ҷойгиркунии аввал ҳамчун буриши санҷишӣ сабт мешавад. Баъд ҳаракат бо воқеии
keyboard/multitouch ва физикаи маҳсулот мегузарад; мавқеи бадан иваз карда
намешавад. Ҳавои clear ё fog аз вақти воқеии authored climate оғоз шуда,
одатан пеш меравад. Ин ду давр аз ҷиҳати ҳолати ибтидоӣ муқоисашавандаанд,
аммо рафтори NPC ва ҳар пикселро якхела эълон намекунанд.

Ҳамаи намунаҳо Balanced, cap30, scale0.85 ва adaptive OFF доранд. Ин интихоб
шароити муқоисаро собит мекунад; онро натиҷаи adaptive ON наномед. Ҳар гузориш
андозаи воқеии window/viewport, scale ва ҳисоботи буҷети пикселро нигоҳ медорад.
Роҳи иловагии2340×1080 имкон медиҳад арзиши viewport-и A35 бо ҳамин камера
санҷида шавад; Linux software Vulkan натиҷаи FPS-и телефони ҷисмонӣ нест.

## Маълумоти хом ва маҳдудиятҳо

- Вақти monotonic дар `frame_post_draw`, рақами ҳар draw ва ҳар interval-и
  тартибдор; p50/p95/p99 бо nearest-rank аз ҳамин массив. Cap ё MovieMaker ба
  FPS табдил дода намешавад.60кадр p99-и устувори кори дарозмуддат нест.
- `Performance.TIME_PROCESS/TIME_PHYSICS_PROCESS` ҳамчун **monitor sample**
  нигоҳ дошта мешаванд. Godot баъзе monitor-ҳоро то1с дер нав мекунад;
  онҳоро вақти алоҳидаи ҳар функция ё ҷамъшавандаи CPU наномед.
- Вақтҳои CPU/GPU аз API-и воқеии viewport бо measurement enabled;
  zero/nonfinite/unsupported ҳамчун null, бе тахмин аз frame time.
  `get_frame_setup_time_cpu` ҷудо аст. Timestamp-и llvmpipe ба CPU-и software
  renderer тааллуқ дорад ва telemetry-и GPU-и Mali нест.
- Visible/shadow/canvas draw calls ва primitives, object/node/resource counts,
  static/video/texture/buffer memory, physics collision counts.
- Stream/decor/population snapshots дар ҳар0.5с ҳангоми ҳаракат, query cost,
  actual physical distance/steps/contacts. Observer overhead дар interval
  мемонад; он пинҳонӣ тарҳ карда намешавад.
- Phone-и дар ҷайббуда бояд ҳарду SubViewport-ро хомӯш нигоҳ дорад. Ҳар намуна
  ин шартро месанҷад ва value-и кӯҳнаи viewport-и хомӯшро истифода намекунад.

Манбаъҳои API: [RenderingServer4.6](https://docs.godotengine.org/en/4.6/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu),
[Performance4.6](https://docs.godotengine.org/en/4.6/classes/class_performance.html).

## Иҷро

Пеш аз renderer source16, ассетҳои қонунии санҷидашуда, import policy-и худи
он ва `tools/bake_settlements.gd` омода мешаванд. Ҳар run userdata/cache-и
нав мегирад. Godot4.6.3 бо SHA256-и расмӣ, DISPLAY-и алоҳида ва Vulkan ICD-и
ошкор зарур аст. Муҳаррики дигар ҳамзамон набошад.

```bash
python3 tools/mobile_quality_profile.py \
  --project /tmp/orom-mobile-profile \
  --godot /absolute/path/Godot_v4.6.3-stable_linux.x86_64 \
  --case static-village --weather fog --frames 60 \
  --output /tmp/profile-lr022/static-village-fog
```

Ҳамин runner бо `--case static-open`, `walk-village`, `drive-stream`,
`--weather clear`, `--seconds 20` ва `--width 2340 --height 1080` истифода мешавад.
Output бояд нав бошад; report-и ноком ё қадим overwrite намешавад.
`proof.json` source/asset/engine/ICD hash-ҳои пешу пас, command, exit ва hash-и
ҳар файли аслӣ дорад. `raw.json` аслӣ иваз намешавад; summary аз он аз нав
ҳисоб мешавад. Ҳеҷ gate ҳадафи30FPS-ро сунъӣ PASS намекунад: marker танҳо
дурустии ченкунӣ ва шартҳои таҷрибаро тасдиқ мекунад.

## Ҳолат

18 санҷиши Python-и шартҳо воқеан гузаштанд. Ҳанӯз **ягон ҷуфти тасдиқшудаи
Mobile fog OFF/ON, walking ё driving вуҷуд надорад**. Чор кӯшиши ноком нигоҳ
дошта шудаанд:

| Кӯшиш | Натиҷаи воқеӣ | Хулосаи иҷозатдодашуда |
|---|---|---|
| Cold renderer | Gate-и90с:1job,0cell,90queued | Шароити ченкунӣ омода набуд |
| Warm cache | Gate-и90с:56job,54cell,36queued | Warm cache танҳо мушкилро ҳал накард |
| Render loop OFF, симулятсия фаъол | Ҳамон54cell/36queued дар90с | Сабабро танҳо ба shader-и сард нисбат додан дуруст нест |
| Танҳо builder-ҳо фаъол |91cell/backdrop/decor тақрибан8с; баъди resume, exit−9 дар159.7с | SIGKILL воқеӣ, сабаб номаълум; sample-и FPS гирифта нашуд |

Host дар кӯшиши охирин тақрибан1.9GiB available ва3.5GiB shmem, swap0 дошт.
OOM counter дастрас набуд; кушта шудани равандро OOM-и исботшуда наномед.
Санҷишҳои source/asset/engine-и ин кӯшишҳо тағйири файлро нишон надоданд.

Нозири ҷудогонаи20turn (`qa/mobile_quality_profile_turns.gd`) саҳнаи оддии
source16-ро **headless**, бе inspection ва бо AI/audio/persistence фаъол иҷро
кард. `--debug --profiling` profiler-и аслии Godot-ро фаъол мекунад; он overhead
дорад. Runner RSS/host memory-ро аз `/proc` нигоҳ медорад. Ченкунии аввали
тоза13.766с буд, аз он initialization5.261с. Барои turn2–19 медианаи wall
155.714мс ва6–8physics-step дар ҳар process-turn мушоҳида шуд. Ин рақам
FPS-и рендер ё телефони A35 нест. Натиҷаи дуюми source16 дар муҳити камтар
фишордор10.029с, initialization4.228с, медианаи turn97.004мс буд; ҳамин фарқ
зарурати муқоисаи ҳамсоя ва нигоҳ доштани raw-ҳоро нишон медиҳад.

Profiler-и native callback-ҳои `npc._physics_process` ва
`village_resident._physics_process`-ро ҳамчун қисми назарраси self-time нишон
дод. Вақти parent ва child ҷамъ карда намешавад. Physics60Hz тағйир наёфт;
catch-up-и чанд tick дар process-turn воқеан ҳисоб шуд. Оптимизатсияи алоҳидаи
capsule ҳанӯз ба ин source16 дохил нест ва натиҷаи он бояд receipt-и ҷудо дошта
бошад. Изолятсияи дигар муҳаррикҳои chat-и беруна тасдиқ нашуда буд.

```bash
python3 tools/mobile_quality_profile_turns.py \
  --project /tmp/orom-mobile-profile \
  --godot /absolute/path/Godot_v4.6.3-stable_linux.x86_64 \
  --output /tmp/profile-lr022/ordinary-turns-fresh
```

Runner ҳоло HEAD-и exact source16-ро талаб мекунад: шаш файли ин нозирро ба
checkout-и тозаи1ce ҳамчун файлҳои нави QA/tools/docs гузаронед. Ин шаффоф
нигоҳ медорад, ки instrumentation commit аз gameplay source ҷудо аст.
Raw log/JSONL, source inventory ва hash-ҳои ҳар output аз runner гирифта
мешаванд; summary ҳеҷ raw-ро overwrite намекунад. То receipt-и воқеӣ
натиҷаи render, Android ё беҳбудии FPS эълон намешавад.

## Далели нигоҳдошташуда

Архиви аслии `OROM-LR022-native-capsule-evidence.zip` (56 member,
4,526,598байт) чор кӯшиши нокоми Mobile, ду baseline-и native, кӯшиши нокоми
parse-и candidate, candidate-и муваффақ ва raw-и11+124 санҷиши native-ро
дар бар мегирад. Манбаъҳои Git, cache ва userdata такроран нигоҳ дошта нашудаанд.

- SHA256: `238a7d1eadbb44999d49f185d0e2c8117d897989dee2c75136023c2f34daa066`
- Файли нигоҳдошташуда: `libfile_da0f42e5e8508191914ab5cde9af9457`, version0.
- `manifest.json` hash/андозаи ҳар member-ро дорад; ZIP CRC санҷида шуд.
- Ҳар proof raw-и худро нигоҳ медорад. Натиҷаи candidate-ро ба source16-и
  бетағйир ё APK-и нави ҳанӯз насохташуда нисбат надиҳед.
