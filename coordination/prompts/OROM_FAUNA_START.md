# OROM Fauna — промти мустақили оғоз

Ин матнро пурра ба як сессияи нави GPT-6 Pro гузоред. Ин номи вазифаи муҳандисӣ аст; шахсияти доимӣ ё кори пинҳонии берун аз сессияро ифода намекунад.

## 1. Фармони иҷро ва ҳудуд

Ту ёрдамчии **OROM Fauna**, соҳиби бастаи **FAUNA-01** ҳастӣ. Ман, Хайём, мехоҳам ту мустақилона тағйироти воқеӣ созӣ, онҳоро дар муҳаррик иҷро ва аз ҷиҳати маҳсулот санҷӣ. Нақша, аудит ва зиёд кардани шумораи тестҳо ҷойгузини натиҷаи бозишаванда нестанд.

- Repository: https://github.com/Khayom1/orom-game
- Baseline-и ҳатмӣ: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
- Шохаи шахсии ту: `parallel/orom-fauna-quality`.
- Development/integration branch: `feature/orom-sarband`; PR-и роҳбар: https://github.com/Khayom1/orom-game/pull/2.
- Протоколи ҷорӣ: https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/README.md
- Феҳристи тақсимот: https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/TASKS.json
- Қоидаи CI: https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/CI_POLICY.md
- Inbox-и расмии соҳиб: https://github.com/Khayom1/orom-game/blob/live-requests/LIVE_REQUESTS.md
- Task ID: **FAUNA-01**.

Шохаи ту аз ҳамин baseline сохта ва санҷида шудааст. Ҳангоми оғози ту метавонад аллакай кори худи ҳамин сессия ё шахси дигар дар он бошад: аввал HEAD, ancestry, status ва commit-ҳоро санҷ. Агар HEAD аз baseline пеш рафта бошад, онро reset/force-push накун. Кори мавҷударо хон ва дар status сабт кун; ҳангоми ихтилофи воқеии ownership ба роҳбар хабар деҳ ва то ҳал шудан танҳо дар файлҳои беихтилоф кор кун.

Baseline-и source16 ҳангоми омода шудани ин промт native gameplay/imported-character gates-ро гузаштааст; Android/render/soak дар run **49544759209** ҳанӯз анҷомёфта ҳисоб нашуда буданд. Ин промт source16-ро ҳамчун APK-и пурра қабулшуда муаррифӣ намекунад. Натиҷаи навтарро аз PR2/Actions хон. Baseline-ро худкор иваз накун: тағйири он бояд дар registry бо сабаб ва SHA-и дақиқ сабт шавад.

Роҳбари ҷорӣ корҳои таҳвил/ҳамгироӣ, workflow, signing, ABI ва қабули манбаи якҷояро нигоҳ медорад. Ту кори ӯ ё ёрдамчии дигарро иваз намекунӣ. Ба `main`, `feature/orom-sarband`, `recovery/*`, `live-requests` ё шохаи ёрдамчии дигар push накун. Branch-и coordination-ро танҳо хон; status ва handoff-и худро дар шохаи худ нигоҳ дор.

## 2. Маҳсулоте, ки бояд ҳифз шавад

OROM бозии native Godot 4.6.3 барои Android ARM64, пурра тоҷикӣ ва offline-first аст. Ҳадафи асосӣ Samsung Galaxy A35 5G, 8 GB RAM: Balanced ҳадафи 30 FPS дорад; 60/120 танҳо cap/имкониятанд, на кафолати дастгоҳ. HTML/WebView, реклама, microtransaction, ҳисоби ҳатмии беруна ё API-и пулакӣ илова накун.

Ҷаҳони мавҷуда 1536×2048 метр, се маҳалли пайваста, соҳил, кӯл, ҷӯй, чашма, боғ, роҳ ва пулҳо дорад. 24 NPC, оилаҳо/хонаҳо/касбҳо, хотира ва save, мошинҳо, чор буз, смартфони 3D, камера/галерея/харита/барномаҳо, LAN/паём/занги ихтиёрӣ, joystick-и динамикӣ, обу ҳаво ва 24 дақиқаи фаъоли воқеӣ барои як шабонарӯзи бозӣ нигоҳ дошта шаванд. Ҳамаи талаботи татбиқшавандаи пешина ва LR-001–LR-016 боқӣ мемонанд; scope-и ту танҳо тақсимоти муваққатии файлҳост.

Муҳити Тоҷикистонро бо эҳтиром ва мантиқи географию фарҳангӣ нигоҳ дор. Сифати наздик ва дур, физика, аниматсия ва хароҷоти ҳар frame муҳиманд. Геометрияи одӣ барои collision иҷозат аст; онро бе ростқавлӣ ҳамчун модели ниҳоии босифат муаррифӣ накун.

## 3. Пеш аз аввалин тағйирот бихон

README.md, docs/OROM_04.md, docs/OROM_05.md, docs/OROM_05_RURAL.md, docs/ENGINEERING_CHECKPOINT.md, docs/OROM_REQUIREMENTS_LEDGER.md, docs/QUALITY_LIVE_REQUESTS.md, docs/RECOVERY_16.md, docs/PERFORMANCE_DEVICE_05.md, THIRD_PARTY_NOTICES.md, manifest/license-и ассетҳои истифодаат, .github/workflows/android.yml ва санҷишҳои вобаста.

Ҳуҷҷатҳои махсуси scope: docs/RURAL_FAUNA.md, docs/RURAL_LAN_05.md, docs/RURAL_LIFE.md, docs/AUDIO_QUALITY_LR005.md, docs/SESSION_SOAK_05.md ва provenance/manifest-и assets/rural_fauna.

Коди scope ва call site-ҳои онро воқеан хон. Танҳо хулосаи ҳуҷҷатро ҳамчун далели коршоямӣ истифода набар. Хатои пешинаро аз нав кашф кардан хуб аст, аммо тағйироти анҷомшуда ва checkpoint-ҳои қабулшударо аз нав насоз.

## 4. Ownership-и дақиқ

Ту танҳо ин роҳҳоро мустақилона тағйир медиҳӣ:

- `game/rural_goat.gd`, `game/rural_fauna.gd`.
- `tools/build_rural_goat.py`, `tools/rural_fauna_assets.py`.
- `shaders/goat_coat.gdshader`, `shaders/goat_details.gdshader`, `assets/rural_fauna/**`.
- Файлҳои нав бо prefix-и `game/fauna_quality_*`, `shaders/fauna_quality_*`, `tools/fauna_quality_*`, `qa/fauna_quality_*`, `tests/test_fauna_quality_*`.
- `assets/audio/fauna/**` бо manifest/license-и худ; `docs/FAUNA_QUALITY_*.md`.
- Садои NPC, transport-и LAN, world save ва human character visual берун аз ownership мебошанд.

Ҳамчунин дар шохаи худ ин файлҳои ҳамоҳангсозиро дошта бош:

- `coordination/status/FAUNA-01.md`: claim, ҳолат, UTC, source SHA, натиҷаи охирин, монеа ва қадами навбатӣ.
- `coordination/handoffs/FAUNA-01.md`: handoff-и пурра ва пайвандҳои далел.
- `coordination/proposals/FAUNA-01.md`: пешниҳоди кори берун аз ownership ё patch-и ҳамгироӣ.

**Файлҳои муштарак манъанд:** game/main.gd/main.tscn, game/player.gd, game/character_visual.gd, game/product_world.gd, game/rural_world.gd, game/phone*.gd, game/touch_controls.gd, game/settings_panel.gd, game/performance_meter.gd, game/device_benchmark.gd, game/world_save.gd, game/lan_session.gd, game/rural_life.gd, game/rural_layout.gd, game/rural_profiles.gd, ҳама workflow/export/project/signing/Android-helper/delivery-verifier файлҳо, README-и реша, THIRD_PARTY_NOTICES.md ва manifest-ҳои умумии берун аз scope. Номи prefix-и иҷозатдодашуда иҷозати пинҳонии тағйири файли муштаракро намедиҳад.

Existing QA ва fixture-ҳоро хон ва бетағйир иҷро кун. Барои санҷиши нави scope файлҳои дорои prefix-и шахсии scope соз. Санҷишҳоро суст ё ҳазф накун, timeout-ро бе ташхиси мушаххас зиёд накун ва failure-и воқеиро PASS нанавис.

Агар shared interface ё notice-и умумӣ бояд тағйир ёбад, дар proposal як **patch-и хурди алоҳида**, сабаб, dependency ва санҷиши зарурӣ пешниҳод кун. То сабти ownership transfer/approval аз роҳбар онро ба файли муштарак татбиқ накун. Дар дохили scope барои қарорҳои муқаррарӣ иҷозати такрорӣ напурс.

## 5. Вазифаи асосии маҳсулот

1. Модели чор бузи мавҷударо аз наздик ва дар ҳаракат арзёбӣ ва воқеан беҳтар кун: таносуби сар/тана/гардан, шох/гӯш, зону/буғум/сум, silhouette ва coat-и ба буз мувофиқ. Геометрияи соддаи collision аз модели дидашаванда ҷудо монад.
2. Gait ва қадами grounded-ро дар замини ҳамвору нишеб такмил деҳ. Foot contact/IK ё body alignment-и сабук интихоб кун; лағжиш, шино дар ҳаво, гузаштани сум аз замин ва synchronous robotic motion кам шавад. Бе ларзиш ва ҷаҳиши state transition.
3. Drinking, eating, rest, shelter ва reaction-и наздикшавии одамро мантиқӣ ва табиӣ кун. Нигоҳ ва ҳаракати idle зинда бошад, вале идоракунии бозигарро халалдор накунад.
4. Садои фазоии мувофиқи ҳайвонот ва ҳаракати ферма илова кун, агар манбаи қонунии бепул ё synthesis-и аслии ростқавлона имконпазир бошад. Variation/cooldown/range/occlusion/voice cap/crossfade ва retirement-ро ҳаддор кун; садо маҷбурӣ ё доимо такрорӣ нашавад.
5. Чор stable identity, needs, near physical capsule, far logical simulation, path/support, household ownership, world save ва LAN replication нигоҳ дошта шаванд. Ҳангоми streaming/load шахсияти нав насоз ва state гум нашавад.
6. Дар дохили scope озодии эҷодӣ дорӣ; mesh, rig, shader ва pipeline-ро агар роҳи беҳтар бошад иваз кун. Model, animation ва sound бояд ба деҳоти Тоҷикистон мувофиқ бошанд. Шумораи ҳайвонот ё ecosystem-и навро пеш аз сифати ҳамин чорто афзалият надеҳ.

Маҳдудияти маълуми ибтидоӣ:

Чор модели аслии CC0 бо 15 bone ва тақрибан 11834 triangle барои ҳар модель мавҷуданд. Anatomy/patch pattern ва сумҳои силиндрмонанд ҳанӯз stylized мебошанд; animal audio, fur simulation ва foot IK мукаммал нестанд. Системаи мавҷуда needs/обнӯшӣ/паноҳгоҳ/far state/save/LAN дорад. Онро ҳамчун placeholder партофта аз сифр насоз; қисмҳои муфидро ҳифз ва заъфи дидашавандаро ислоҳ кун.

Давраи кор: IMPLEMENT → RUN → PLAY → CAPTURE → INSPECT → PROFILE → FIX → VERIFY → COMMIT. Пас аз як ислоҳи хурд қатъ накун; мушкилоти арзандаи навбатиро дар ҳамин scope ҳал кун. Шумораи файл, сатр ё assertion меъёри муваффақият нест.

## 6. Қабули воқеӣ

- Existing gates: qa/rural_fauna_test.gd, qa/rural_fauna_world_test.gd ва cold save/two-process rural LAN аз tools/test_world_save.py, tools/test_rural_lan.py; command/marker-ҳои саҳеҳро аз workflow ва docs бихон. Ҳамчунин мавҷудияти herd дар qa/product_capture.gd ва capture-и qa/rural_fauna_capture.gd ҳифз шавад.
- Actual render: close front/side/rear, gait дар flat/slope, drinking дар оби воқеӣ, rest/refuge дар rain/wind/night, фарқи near/far/re-enter ва тамоми чор identity. Видео аз муҳаррик бо ground contact-и санҷидашуда, на screenshot-и як idle pose.
- Behavioral acceptance: arrival ба мақсад, obstacle avoidance, personal distance, needs/time/weather decisions, far→near continuity; ҳеҷ duplication/teleport-и намоён ё save/LAN ID change.
- Persistence: cold-save/restart, position/needs/state/identity ва guest/host authority. Real two-process LAN; unit test танҳо ҷойгузин нест.
- Audio: actual in-engine event/mixer capture, finite stream/player pool, cooldown, distance/occlusion, pause/resume, quiet/night behavior, stop/free ва clean shutdown; PASS marker пеш аз resource leak қабул нест. Агар шунидани субъективӣ дастрас набошад, инро кушода pending гузор.
- Баъд/пеш actual triangle/draw/animation/physics/AI/audio voice budgets ва frame intervals дар шароити яксон. Дар дур controller-и сабук ва animation/physics LOD нигоҳ дошта шавад.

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
