# LR022 — capsule-и ростистода: кам кардани transform-и такрорӣ

Candidate аз exact source16 `1cefb799ad4b6519b02ead0aded31d546c5cdf31`
сар мешавад. Танҳо `game/swim_motion.gd`, `game/npc.gd` ва `game/player.gd`
рафтори маҳсулотро тағйир медиҳанд. Ин ислоҳ ҳанӯз натиҷаи Android/A35 ё
ҳалли пурраи гузориши10–20FPS-и соҳиб эълон намешавад.

## Сабаб ва тағйир

Capsule-и ростистода атрофи меҳвари Y симметрӣ аст. Source16 барои ҳар heading
як Basis-и нави Y месохт ва transform-и CollisionShape-ро дар callback-и
физика ва баъди update-и skin боз менавишт. Дар source-и расмии Godot4.6.3,
`Node3D::set_transform()` баробариро пеш аз паҳн кардани transform notification
намесанҷад; `CollisionObject3D::shape_owner_set_transform()` низ transform-ро
ба PhysicsServer мегузаронад. Аз ин рӯ, навишти ҳамон transform ройгон нест.

Candidate танҳо ҳангоми **`pitch == 0.0`** Basis.IDENTITY-ро барои capsule-и
ростистода бармегардонад. Барои ҳамаи pitch-и ғайрисифр, ҳатто1e−8 радиан,
математикаи пешина verbatim мемонад. Чор ҷои assignment дар Player/NPC пеш
аз навишт equality-и дақиқро месанҷанд. `is_equal_approx` ё threshold-и нав
нест; майли хурди воқеӣ партофта намешавад.

Physics60Hz, input, route/AI cadence, move_and_slide, collision masks,
radius/height, floor contact, skin/animation ва swim buoyancy тағйир наёфтанд.
Ҳамаи setter-ҳои воқеан дигаршуда иҷро мешаванд; collision ё AI хомӯш нашуд.

Манбаи муҳаррик: [Node3D4.6.3](https://github.com/godotengine/godot/blob/4.6.3-stable/scene/3d/node_3d.cpp),
[CollisionObject3D4.6.3](https://github.com/godotengine/godot/blob/4.6.3-stable/scene/3d/physics/collision_object_3d.cpp).

## Санҷиши воқеӣ

Муҳаррики истифодашуда4.6.3.stable.official.7d41c59c4,
SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
Ҳамаи exit-ҳои поён0 буданд, source/engine пешу пас якхела монданд ва log-и
accepted ягон native error, leaked ObjectDB ё resource warning надошт.

| Санҷиш | Натиҷа | Чӣ воқеан санҷида шуд |
|---|---:|---|
| Capsule native |11/11 |128 transform-и tilted айнан якхела;288 overlap pair якхела;864 sweep, фарқи max0; actual NPC transform notifications |
| Movement-и пешина |23/23 |Input/multitouch, jump, slope, камера, lifecycle |
| Swimming-и пешина |35/35 |Ду water elevation, actual skin, entry/turn/tread/exit ва collision alignment |
| NPC swimming-и пешина |27/27 |Swimming-и NPC, native replica alignment ва баргашти dry |
| NPC obstacles-и пешина |31/31 |Actual parked SUV/door/path, passage ва нишастан баъди кушода шудани роҳ |
| Guest crowd-и пешина |8/8 |Се NPC аз гузаргоҳ ба ҳуҷраҳои аслӣ мерасанд |

Дар санҷиши notification-и CollisionShape-и **худи NPC**,64 тағйири heading-и
ростистода0 навишти transform, гузариш ба1e−8rad1 навишт,64 такрори ҳамон
tilt0 навишт ва16 тағйири heading-и tilted16 навишт доданд. Ин санҷиш ба
ҳисоби тахминии statement такя намекунад; notification-и воқеии node сабт шуд.

```bash
godot --headless --path . --script res://qa/mobile_quality_profile_capsule_test.gd
godot --headless --path . --script res://qa/movement_test.gd
godot --headless --fixed-fps 60 --path . --script res://qa/swimming_test.gd
godot --headless --fixed-fps 60 --path . --script res://qa/npc_swimming_test.gd
godot --headless --fixed-fps 60 --path . --script res://qa/npc_obstacles_test.gd
godot --headless --path . --script res://qa/guest_crowd_test.gd
```

`--fixed-fps60` танҳо ҳамон режими fixture-и мавҷудаи CI аст; он ба FPS-и
маҳсулот табдил дода нашудааст. Нозири CPU-и зер fixed-fps истифода накард.

## Як ҷуфти ҳамсояи native CPU

Саҳнаи пурраи оддӣ, inspection=false, аудио/AI/persistence фаъол, cap30,
physics60Hz, headless ва profiler-и аслии Godot. Дар ҳар run20 process-turn
ва raw frame counters нигоҳ дошта шуданд. Ҷуфт дар ҳамин тартиб иҷро шуд:
candidate, сипас source16. Host available memory ҳарду тақрибан5.27GiB буд.

| Метрӣ | Source16, adjacent baseline | Candidate |
|---|---:|---:|
| Вақти тамоми раванд |10.029с |8.995с |
| Initialization |4.228с |4.305с |
| Медианаи wall turn2–19 |97.004мс |34.434мс |
| Physics-step дар ҳамин18turn |97 |62 |
| Медианаи physics monitor |22.422мс |19.797мс |
| Медианаи process monitor |9.515мс |7.464мс |
| Peak child RSS |370,500KiB |370,916KiB |

Ин натиҷа ба камшавии catch-up work мувофиқ аст, вале **як муқоисаи native-и
shared host** мебошад. Debug profiler overhead дорад; monitor-ҳо метавонанд
то1с дер нав шаванд; phase-и streaming ва seed-и рафтори фаъол низ нақш доранд.
Изолятсияи workload-и chat-и дигар тасдиқ нашуд. Аз ин ҷадвал FPS-и GPU,
фаизи speedup-и устувор ё натиҷаи Samsung A35 баровардан мумкин нест.
Baseline-и пештара13.766с дар available-memory-и хеле пасттар буд ва ба
ҷуфти ҳамсоя омехта нашудааст. Ченкунии воқеии Android ва fog/render pair
ҳанӯз зарур аст.

## Нокомии нигоҳдошта ва evidence

Аввалин run-и candidate ба parse-и Player ҳангоми preload дучор шуд ва
debugger баъд signal11/exit−6 дод. Баъд номи post-animation local ҷудо ва
type-и Transform3D explicit шуд; `--check-only` тоза гузашт. Log-и аввал
хатои preload-ро нигоҳ медорад, на ташхиси дақиқи сатри parser. Log-и
ноком нигоҳ дошта шудааст; онро crash-и физика ё натиҷаи candidate наномед.

Ҳамаи raw-ҳои қабулшуда ва ноком дар архиви56member,
`OROM-LR022-native-capsule-evidence.zip` (4,526,598байт) сабт шудаанд:

- SHA256: `238a7d1eadbb44999d49f185d0e2c8117d897989dee2c75136023c2f34daa066`
- Saved file: `libfile_da0f42e5e8508191914ab5cde9af9457`, version0.
- `manifest.json` ҳар файли аслиро бо hash/size мепайвандад; ZIP CRC тоза.
- Runtime SHA256: SwimMotion `2e97d7d8e91b133dd2174824e66fb15fe1c39fb8f0adb25635023e3d4758e3d3`,
  NPC `2c8c98cd7a658ebb1f5d93ef0feca0614b622bafd3d072c8ab24940906dad726`,
  Player `05f7669cb9a63a48a30f951038a6c79ab84917b1c91a407f82b92e686b9c93ac`.

Ассет/skin/лицензия дигар нашуд. No renderer/APK/physical-device pass аз ин
кори native бароварда намешавад. Пас аз lead review, source-bound интегратсия
ва санҷиши дастгоҳ бояд аз commit-и якхела гузаранд.
