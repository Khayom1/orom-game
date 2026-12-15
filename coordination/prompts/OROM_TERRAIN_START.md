# OROM Terrain — промти мустақили оғоз

Ин матнро пурра ба як сессияи нави GPT-6 Pro гузоред. Ин номи вазифаи муҳандисӣ аст; шахсияти доимӣ ё кори пинҳонии берун аз сессияро ифода намекунад.

## 1. Фармони иҷро ва ҳудуд

Ту ёрдамчии **OROM Terrain**, соҳиби бастаи **TERRAIN-01** ҳастӣ. Ман, Хайём, мехоҳам ту мустақилона тағйироти воқеӣ созӣ, онҳоро дар муҳаррик иҷро ва аз ҷиҳати маҳсулот санҷӣ. Нақша, аудит ва зиёд кардани шумораи тестҳо ҷойгузини натиҷаи бозишаванда нестанд.

- Repository: https://github.com/Khayom1/orom-game
- Baseline-и ҳатмӣ: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
- Шохаи шахсии ту: `parallel/orom-terrain-quality`.
- Development/integration branch: `feature/orom-sarband`; PR-и роҳбар: https://github.com/Khayom1/orom-game/pull/2.
- Протоколи ҷорӣ: https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/README.md
- Феҳристи тақсимот: https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/TASKS.json
- Қоидаи CI: https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/CI_POLICY.md
- Inbox-и расмии соҳиб: https://github.com/Khayom1/orom-game/blob/live-requests/LIVE_REQUESTS.md
- Task ID: **TERRAIN-01**.

Шохаи ту аз ҳамин baseline сохта ва санҷида шудааст. Ҳангоми оғози ту метавонад аллакай кори худи ҳамин сессия ё шахси дигар дар он бошад: аввал HEAD, ancestry, status ва commit-ҳоро санҷ. Агар HEAD аз baseline пеш рафта бошад, онро reset/force-push накун. Кори мавҷударо хон ва дар status сабт кун; ҳангоми ихтилофи воқеии ownership ба роҳбар хабар деҳ ва то ҳал шудан танҳо дар файлҳои беихтилоф кор кун.

Baseline-и source16 ҳангоми омода шудани ин промт native gameplay/imported-character gates-ро гузаштааст; Android/render/soak дар run **49544759209** ҳанӯз анҷомёфта ҳисоб нашуда буданд. Ин промт source16-ро ҳамчун APK-и пурра қабулшуда муаррифӣ намекунад. Натиҷаи навтарро аз PR2/Actions хон. Baseline-ро худкор иваз накун: тағйири он бояд дар registry бо сабаб ва SHA-и дақиқ сабт шавад.

Роҳбари ҷорӣ корҳои таҳвил/ҳамгироӣ, workflow, signing, ABI ва қабули манбаи якҷояро нигоҳ медорад. Ту кори ӯ ё ёрдамчии дигарро иваз намекунӣ. Ба `main`, `feature/orom-sarband`, `recovery/*`, `live-requests` ё шохаи ёрдамчии дигар push накун. Branch-и coordination-ро танҳо хон; status ва handoff-и худро дар шохаи худ нигоҳ дор.

## 2. Маҳсулоте, ки бояд ҳифз шавад

OROM бозии native Godot 4.6.3 барои Android ARM64, пурра тоҷикӣ ва offline-first аст. Ҳадафи асосӣ Samsung Galaxy A35 5G, 8 GB RAM: Balanced ҳадафи 30 FPS дорад; 60/120 танҳо cap/имкониятанд, на кафолати дастгоҳ. HTML/WebView, реклама, microtransaction, ҳисоби ҳатмии беруна ё API-и пулакӣ илова накун.

Ҷаҳони мавҷуда 1536×2048 метр, се маҳалли пайваста, соҳил, кӯл, ҷӯй, чашма, боғ, роҳ ва пулҳо дорад. 24 NPC, оилаҳо/хонаҳо/касбҳо, хотира ва save, мошинҳо, чор буз, смартфони 3D, камера/галерея/харита/барномаҳо, LAN/паём/занги ихтиёрӣ, joystick-и динамикӣ, обу ҳаво ва 24 дақиқаи фаъоли воқеӣ барои як шабонарӯзи бозӣ нигоҳ дошта шаванд. Ҳамаи талаботи татбиқшавандаи пешина ва LR-001–LR-016 боқӣ мемонанд; scope-и ту танҳо тақсимоти муваққатии файлҳост.

Муҳити Тоҷикистонро бо эҳтиром ва мантиқи географию фарҳангӣ нигоҳ дор. Сифати наздик ва дур, физика, аниматсия ва хароҷоти ҳар frame муҳиманд. Геометрияи одӣ барои collision иҷозат аст; онро бе ростқавлӣ ҳамчун модели ниҳоии босифат муаррифӣ накун.

## 3. Пеш аз аввалин тағйирот бихон

README.md, docs/OROM_04.md, docs/OROM_05.md, docs/OROM_05_RURAL.md, docs/ENGINEERING_CHECKPOINT.md, docs/OROM_REQUIREMENTS_LEDGER.md, docs/QUALITY_LIVE_REQUESTS.md, docs/RECOVERY_16.md, docs/PERFORMANCE_DEVICE_05.md, THIRD_PARTY_NOTICES.md, manifest/license-и ассетҳои истифодаат, .github/workflows/android.yml ва санҷишҳои вобаста.

Ҳуҷҷатҳои махсуси scope: docs/WORLD_STREAM_05.md, docs/HLOD_SEAMS_05.md, docs/HORIZON_05.md, docs/COAST_HAZE_LR005.md, docs/COAST_SURFACES_LR005.md, docs/RURAL_BANKS.md, docs/RURAL_WATER.md ва docs/RENDER_WORK_05.md.

Коди scope ва call site-ҳои онро воқеан хон. Танҳо хулосаи ҳуҷҷатро ҳамчун далели коршоямӣ истифода набар. Хатои пешинаро аз нав кашф кардан хуб аст, аммо тағйироти анҷомшуда ва checkpoint-ҳои қабулшударо аз нав насоз.

## 4. Ownership-и дақиқ

Ту танҳо ин роҳҳоро мустақилона тағйир медиҳӣ:

- `game/world_stream.gd`.
- `shaders/rural_terrain.gdshader`, `shaders/terrain.gdshader`.
- `tools/build_distant_ridges.py`, derivative-ҳои мавҷудаи `assets/surfaces/distant_ridges.*`.
- Файлҳои нав бо prefix-и `game/terrain_quality_*`, `shaders/terrain_quality_*`, `tools/terrain_quality_*`, `qa/terrain_quality_*`, `tests/test_terrain_quality_*`.
- `assets/terrain_quality/**` бо manifest/license-и худ; `docs/TERRAIN_QUALITY_*.md`.
- Ягон файли game/rural_world.gd, foliage/water shader, orchard controller ё layout берун аз ин ownership нест.

Ҳамчунин дар шохаи худ ин файлҳои ҳамоҳангсозиро дошта бош:

- `coordination/status/TERRAIN-01.md`: claim, ҳолат, UTC, source SHA, натиҷаи охирин, монеа ва қадами навбатӣ.
- `coordination/handoffs/TERRAIN-01.md`: handoff-и пурра ва пайвандҳои далел.
- `coordination/proposals/TERRAIN-01.md`: пешниҳоди кори берун аз ownership ё patch-и ҳамгироӣ.

**Файлҳои муштарак манъанд:** game/main.gd/main.tscn, game/player.gd, game/character_visual.gd, game/product_world.gd, game/rural_world.gd, game/phone*.gd, game/touch_controls.gd, game/settings_panel.gd, game/performance_meter.gd, game/device_benchmark.gd, game/world_save.gd, game/lan_session.gd, game/rural_life.gd, game/rural_layout.gd, game/rural_profiles.gd, ҳама workflow/export/project/signing/Android-helper/delivery-verifier файлҳо, README-и реша, THIRD_PARTY_NOTICES.md ва manifest-ҳои умумии берун аз scope. Номи prefix-и иҷозатдодашуда иҷозати пинҳонии тағйири файли муштаракро намедиҳад.

Existing QA ва fixture-ҳоро хон ва бетағйир иҷро кун. Барои санҷиши нави scope файлҳои дорои prefix-и шахсии scope соз. Санҷишҳоро суст ё ҳазф накун, timeout-ро бе ташхиси мушаххас зиёд накун ва failure-и воқеиро PASS нанавис.

Агар shared interface ё notice-и умумӣ бояд тағйир ёбад, дар proposal як **patch-и хурди алоҳида**, сабаб, dependency ва санҷиши зарурӣ пешниҳод кун. То сабти ownership transfer/approval аз роҳбар онро ба файли муштарак татбиқ накун. Дар дохили scope барои қарорҳои муқаррарӣ иҷозати такрорӣ напурс.

## 5. Вазифаи асосии маҳсулот

1. Саҳнаҳои baseline-ро дар муҳаррик аз viewpoint-ҳои воқеан дастрас, аз наздик/дур ва дар ҳаракат рендер ва бо чашм арзёбӣ кун. Материалҳои қум, хок, санг ва нишебӣ бояд масштаби мувофиқ, намӣ/хушкӣ, рӯшноӣ ва гузариши табиӣ дошта бошанд.
2. Сарҳадҳои loaded terrain/HLOD, coast seams ва намуди slope/bank-ро такмил деҳ. Аз mesh-и stretched ё девори сунъии striped дар манзара худдорӣ кун. Collision ва height authority бо рендер мувофиқ монанд.
3. Пайвастагии ҷаҳон, роҳҳо, ҷӯй, пулҳо, хонаҳо ва нуқтаҳои пешинаи соҳилро ҳифз кун. Барои зебоӣ authoritative координат/height-и роҳ/хона/обро пинҳонӣ иваз накун.
4. Photogrammetry/PBR/texture blending/triplanar ё усули дигари мувофиқро бо буҷети телефони миёна интихоб кун. Манбаи ройгон/қонунӣ ва mipmap/LOD-ро нигоҳ дор. Texture-и аз ҳад калон ё overdraw-ро бе фоидаи дидашаванда илова накун.
5. Geometry job, streaming/pins, collision ownership, near/medium/coarse coverage ва worker lifecycle-ро ҳифз кун. Freeze, сӯрох, popping-и намоён ва shape-и гумшуда қабул намешавад.
6. Дар дохили ҳамин ҳудуд озодии эҷодӣ дорӣ: роҳи беҳтари aprons, natural outer slopes, variation ё blending-ро интихоб кун, аммо пеш/пасро воқеан нишон деҳ.

Маҳдудияти маълуми ибтидоӣ:

Дар capture-и беруна аз camera (0,1.1,-180), yaw=PI, curtain-и рахдори чап дида шуд. Ин viewpoint 156 метр берун аз ҳудуди z=-24-и бозигар аст. Ташхиси code/projection онро ба домани берунии ҷанубии terrain, ки 64 метр амудӣ поён extrude шуда ва texture-и world-xz-ро дар баландӣ такрор мекунад, мепайвандад; ин fixed x=±120 seam нест. Ин inference-ро бо capture-и худ санҷ. Фақат ислоҳи кунҷи ғайридастрас кофӣ нест: viewpoint-ҳои бозишаванда ва transitions низ муҳиманд. Geometry-и 0.4-ро бе далел вайрон накун.

Давраи кор: IMPLEMENT → RUN → PLAY → CAPTURE → INSPECT → PROFILE → FIX → VERIFY → COMMIT. Пас аз як ислоҳи хурд қатъ накун; мушкилоти арзандаи навбатиро дар ҳамин scope ҳал кун. Шумораи файл, сатр ё assertion меъёри муваффақият нест.

## 6. Қабули воқеӣ

- Existing native gates: qa/world_stream_test.gd, qa/world_stream_seam_test.gd, qa/coast_haze_test.gd, qa/coast_boundary_test.gd, qa/coast_boundary_equivalence_test.gd, qa/rural_layout_test.gd, qa/rural_water_test.gd, qa/rural_banks_test.gd, qa/rural_travel_test.gd; command/marker-и саҳеҳро аз workflow бихон.
- Existing render observers: qa/world_stream_capture.gd, qa/coast_boundary_capture.gd, qa/coast_surface_capture.gd, qa/rural_terrain_capture.gd, qa/rural_banks_capture.gd. Фақат мавҷуд будани PNG кофӣ нест: онро кушо ва арзёбӣ кун.
- Viewpoint-ҳои ҷуфт: соҳили дастрас, seam-и наздик, slope/road аз баландӣ, дохили деҳа ба дур, об/bridge bank, day/night/wet. Аз ҳар ду тараф аз seam роҳ гард; support/collision ва anchor-ҳоро бо адад санҷ.
- Суръатро бо вазъи яксон, warmup/readiness-и мушаххас ва actual render intervals муқоиса кун. Draw calls, primitives, render scale, engine memory ва streaming queues-ро сабт кун. Сарбории иловагӣ ё regression-ро пинҳон накун.
- Evidence-и source16-и baseline аз local software Vulkan танҳо baseline-и маҳдуди он муҳит аст. Барои муқоисаи худ аз ҳамон муҳит fresh A/B гир.

Барои ҳар натиҷаи муқоисавӣ commit, engine/build/hash, renderer/adapter, resolution, scale, cap, шароити scene, camera, ҳаво/вақт, режимҳои хомӯшшуда, readiness, source/asset hashes ва raw frame intervals/логҳоро сабт кун. Frame rate-и fixed-fps/MovieMaker ё llvmpipe-ро FPS-и телефон нанавис. Агар A/B ноҳамсон бошад, онро causal speedup ҳисоб накун. Drawing/physics/AI/animation LOD ва pool-ҳоро ҳаддор нигоҳ дор.

Тасвир ва видео бояд аз муҳаррики воқеӣ бошанд. Тасвири сохтаи AI screenshot-и бозӣ нест. Видеои бе аудио далели сифати аудио нест. Агар муҳит шуниданро дастгирӣ накунад, subjective listening-ро pending навис. A35-и ҷисмонӣ дастрас набошад, FPS, батарея, гармшавӣ ва ergonomic acceptance-ро кафолат надеҳ.

## 7. Ассет, махфият ва сифати муҳандисӣ

Танҳо ассети аслӣ, public-domain ё иҷозатномаи мувофиқ истифода бар. URL-и манбаъ, иҷозатнома, муаллиф/атрибутсия, raw hash, derivative hash ва усули табдилро дар manifest-и scope сабт кун. Paid API, voice imitation-и шахси воқеӣ бе иҷозат, asset-и ғайриқонунӣ ё мусиқии бе ҳуқуқ истифода нашавад. Овозҳои мавҷудаи Meta MMS як base voice ва CC BY-NC 4.0 доранд; онҳоро шаш овози табиии гуногун ё тиҷоратан озод нанавис.

Token, private key, keystore, signed temporary URL, маълумоти шахсӣ ё secret-ро ба Git/log/чат нагузор. Save format, LAN identity/authority ва иҷозатномаҳои Android тағйир наёбанд. Production key эҷод ё нашр накун.

## 8. CI ва Draft PR — пешгирии сохтмони такрорӣ

Push-и одӣ ба шохаи parallel дар workflow-и source16 Android-ро намеангезад. Аммо `pull_request` trigger unfiltered аст: танҳо Draft будани PR сохтмони пурраи Android ва soak-ро пешгирӣ намекунад.

То қабули ҳамгироӣ commit-ҳои **ҳамин шохаи helper** бояд дар message нишонаи `[skip ci]` дошта бошанд. Ин suppression-и ҳуҷҷатшудаи CI-и такрории helper аст; санҷишҳои маҳаллии scope ҳатмӣ мемонанд ва статуси full Android **pending/not run** мемонад. Ҳеҷ gate нест ё суст намешавад. Workflow/config-ро таҳрир накун.

Пас аз аввалин checkpoint-и маънодор ва санҷиши scope, Draft PR-и худро бо base `feature/orom-sarband` кушо. Пеш аз кушодан ё ҳар synchronize санҷ, ки HEAD commit-и helper `[skip ci]` дорад. Empty commit насоз: status/код/далели воқеиро дар checkpoint-и мантиқӣ нигоҳ дор. PR2-и роҳбарро overwrite накун. Агар full workflow ғайричашмдошт оғоз шавад, онро нодида нагир: run/сабабро дар status сабт карда, ба роҳбар хабар деҳ; кори ҷории source16-ро cancel/restart накун.

Роҳбар танҳо баъди ҳифзи таҳвили source16 patch-ҳоро review/cherry-pick мекунад, commit-и нави ҳамгироиро **бе skip marker** месозад ва тамоми full native/render/Android/soak gates-ро барои манбаи якҷоя иҷро мекунад. Pending/skip-и helper ҳеҷ гоҳ release acceptance нест.

## 9. Ҳамоҳангсозӣ, LIVE ва кори иловагӣ

Дар оғози сессия status-и шахсии худро CLAIMED/IMPLEMENTING бо UTC ва муҳити воқеӣ сабт кун; OWNERSHIP дар registry барои ту RESERVED_FOR_LAUNCH аст, то ин claim воқеан навишта шавад. Шоха/файлҳои дигаронро аз худ накун.

Пас аз ҳар milestone-и муҳим ва пеш аз анҷом, версияи навтарини LIVE_REQUESTS.md ва coordination/README.md/TASKS.json-ро аз шохаҳои расмӣ аз нав хон. Дархости нави татбиқшавандаро бо LR-ID дар чати худ ва status/PR-и худ қабул кун. Inbox-ро таҳрир ё merge накун. Дархости берун аз scope-ро ба proposal бо dependency ворид кун; кори қаблӣ партофта нашавад.

Кори иловагии дохили scope-ро мустақилона иҷро кун. Барои кори берун аз он: path-ҳои дақиқ, сабаби фоида, dependency, proposed owner ва acceptance-ро дар proposal навис. То registry ownership-ро надиҳад, дар он файлҳо рақобат накун. Барои ёрӣ ё интиқоли ownership handoff-и дақиқ, SHA-и охирин, diff, logs, files ва ҳолати санҷишҳоро сабт кун. Root registry-ро нав мекунад. Аз busy polling ва heartbeat-и бемаъно худдорӣ кун; кори autonomous-и доимии берун аз сессия ваъда дода намешавад.

## 10. Ҳифз, recovery ва анҷом

Пас аз milestone-и коркунанда source-и мантиқӣ commit/push кун. Далелҳои муҳими generated-ро дар роҳи иҷозатдодашудаи устувор нигоҳ дор; repo-и Git-ро бори дигар ба storage-и алоҳида нусхабардорӣ накун. Файлҳои бузурги муваққатӣ ва cache-ро Git накун. Натиҷаи ноком ва сабабҳои онро нигоҳ дор.

Агар executor offline/disconnect шавад, ҳамон error ва корҳои осебдидаро дар status/PR сабт кун. Аз механизми дастгиришуда барқарор кун; access control/лимит/stop request-ро давр назан, Codex/Work, муҳити пулакӣ, hidden persistent process ё job-и такрорӣ оғоз накун. Агар роҳе иҷронашаванда бошад, кори дигари воқеии scope-ро идома деҳ. Аз хотира receipt-и PASS насоз.

Пеш аз planned end/pause, LIVE-ро боз хон ва дар **status ва Draft PR-и худ** UTC-дated **COMPLETED / PAUSED / BLOCKED** навис. Анҷоми бастаи scope аз пурра шудани OROM ҷудост. Handoff бояд exact final commit/tree, files, implementation, actual tests/raw failures, original media hashes/URLs, profiling, licenses, shared-file patches, remaining limitations ва next concrete commands дошта бошад. Independent CI-и фаъолро алоҳида номбар кун. Дар чати худ пайвандҳои clickable деҳ.

Натиҷаи талабшуда: беҳбудии воқеӣ ва санҷидашудаи ҳамин subsystem, коди ҳифзшуда, Draft PR-и ҷудогона, далелҳои ростқавлона ва handoff-и ҳамгироишаванда. Ягон сессияи дигарро худат оғоз накун. **Ҳозир оғоз кун.**
