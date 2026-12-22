# Ронандаи ҷисмонии деҳот

`game/rural_driver.gd` controller-и host аст: сокини воқеӣ ба мошини худ роҳ меравад, дарро мекушояд, менишинад, бо `set_drive_input` мошинро меронад, тормоз мегирад ва дар ҷои санҷидашуда мефарояд. Дар вақти рондан transform ё velocity-и мошин таъин намешавад. Танҳо бадани нишастаи сокин ба курсии мошини ҳаракаткунанда пайваст аст.

## Пайвасткунӣ

`configure(height, walking_route, ground_ready, pin_ground)` callback-ҳои баландии роҳ, роҳи пиёдагард, омодагии collision ва prefetch-ро мегирад. Барои ҷаҳони деҳот `RuralLayout.walk_height`, `WorldStream.is_area_ready` ва `WorldStream.pin_ground` мувофиқанд. Callback-и walking_route `(actor, door_foot_point)` қабул мекунад. Агар callback нест, танҳо равиши кӯтоҳи мустақими бо capsule санҷидашуда истифода мешавад.

`begin_trip(owner,car,waypoints)` бояд аз scheduler-и host ояд. Owner бояд ҳаққи саворшавӣ дошта, дар 24 m аз мошини истода бошад. Роҳ ҳадди аксар 256 нуқта, 5 km ва сегменти то 350 m дорад; ҳамаи координатҳо дар ҳудуди RuralLayout ва finite мебошанд. Самти ибтидоӣ бояд ба пеши мошин мувофиқ бошад. Роҳҳои каҷи reverse-parking ва ҳаракати умумии traffic татбиқ нашудаанд.

Нуқтаи интизории пиёдагард 2.50 m дар тарафи ронанда аст, берун аз гардиши пурраи дар. API-и одии `board` курсиро пеш аз кушодани дар reserve мекунад; actor.seated баъдтар ҳангоми transition фаъол мешавад. Reconciliation-и LAN бояд metadata-и иҷозатдори seat-ро истифода барад ва ин ду ҳолатро омехта накунад.

| Объект | Ҳолат |
|---|---|
| controller.reserved_driver | actor_id-и ронанда, String |
| vehicle metadata npc_driver_reserved | ҳамон actor_id, String |
| actor metadata npc_driving / npc_driver_reserved / npc_trip_active | true аз оғози равиш то баромади пурра |
| actor metadata npc_vehicle_id | ID-и устувори мошин |
| actor metadata npc_vehicle_seat | −1 пеш аз board, 0 баъди қабул |

`state` марҳилаҳои approach/opening/boarding/closing/drive/parking/exit_opening/exiting ва replica-ро нишон медиҳад. `trip_finished(actor_id,completed,reason)` пас аз барқарор кардани collision, physics, offset-и avatar ва мантиқи пиёдагард фиристода мешавад. `diagnostics()` масофаи роҳравӣ/рондан, дуршавӣ аз роҳ ва сабаби интизориро медиҳад.

## Истодан ва барқароркунӣ

Ронанда бо pure-pursuit-и маҳдуд ҳаракат мекунад; суръати пешфарз 6 m/s, ҳадди танзим 7 m/s аст. Санҷиши obstacle аз capsule-и одам ва collider-и воқеӣ истифода мебарад, ба баландии роҳ мутобиқ аст ва ҳангоми тормозгирӣ ҳадди суръати пайваста дорад. Одамро нест намекунад, аз дохили он намегузарад ва барои пешрафт мавқеи мошинро иваз намекунад. Баъди истодан то тоза шудани роҳ интизор мешавад.

Набудани замини омода, `streaming_blocked`, pause ё гум шудани focus газро сифр ва тормозро пурра мекунад. Owner дар metadata мемонад, то streamer ва scheduler онро пеш аз баромад unload накунанд. `cancel(reason)` дар ҳаракат аввал мошинро бозмедорад ва аз safe-exit истифода мебарад; барои тағйири schedule онро даъват карда, то state=idle мунтазир шавед.

Ҳангоми гузаштан ба replica, сокини дар курсӣ буда capsule-и хомӯш дорад ва ба мошини қабулшуда пайравӣ мекунад. Бо бозгашти authority controller аввал меистад ва аз роҳи одӣ мефарорад. Агар coordinator ғайричашмдошт нест шавад, metadata-и `npc_recovery_required` ва параметрҳои аслии collision/physics нигоҳ дошта мешаванд; capsule дар дохили мошин фаъол намешавад.

`capture_state()` ID-ҳо, phase, seat ва мавқеи воқеиро барои checkpoint медиҳад. `recover_seated(owner,car)` **танҳо барои host-и trusted** аст: identity, наздикии actor ба мошини нигоҳдошташуда, cursor-и seat ва омодагии замин санҷида мешаванд. Он safе exit-ро иҷро мекунад ва сабаби `restored_interrupted_trip` медиҳад. Сокин ба хона teleport намешавад. Ин API route-и нопурраро бе санҷиши нави муҳит худкор идома намедиҳад.

## Санҷишҳои воқеии маҳаллӣ

- `qa/rural_driver_test.gd`: **31/31 PASS**. Capsule-и owner 4.50 m роҳ рафт; қадами калонтарин 2.34 cm. Pickup бо 450 kg бор 74.41 m аз ду гардиш гузашт; дуршавии калонтарин 1.04 m. Пеш аз одам истод, gap-и марказҳо 5.32 m монд; brake/gas дигар пайдарпай намепарад. Loading-и terrain, focus, authority, restore ва ивазшавии coordinator бо барқароршавии collision санҷида шуданд.
- `qa/rural_driver_route_test.gd`: **7/7 PASS** баъди пайвасткунии пули воқеӣ ва `walk_height`. Роҳи valley аз (−250,848) то (−151,996), тақрибан 180 m, бо 300 kg бор. Чор чарх 100% frame-ҳои ҳаракат такя доштанд; offset-и калонтарин аз маркази роҳ 0.505 m, фарқи баландии support 2.24 cm. Ин fixture аз қисми воридшавии пул мегузарад ва дар наздикии маркази он анҷом меёбад; онро ҳамчун санҷиши тамоми span муаррифӣ накунед.
- `qa/rural_driver_loop_test.gd`: **9/9 PASS** бо Settlement-и воқеии Боғистон, хонаҳо, боғчаҳо, fences ва native streamed terrain. Ҷойи ибтидоии санҷидашуда (−235,840), yaw=0; pickup-и 20 kg бордор 198.06 m давр зада, дар (−235.247,818.591) истод. Дуршавӣ 0.656 m; дари ақиб ва safe-exit бе монеа. Нуқтаи пешинаи (−237,850) ба канори нишебии grade меафтод ва иваз шуд.
- `qa/rural_driver_capture.gd`: чаҳор screenshot-и муҳаррик бо модели skinned-и Азиз — роҳравӣ, рондан, дастҳо ва истодан. Онҳо fixture-и равшан нишондодашудаи QA ҳастанд. Rendering-и маҳаллӣ Compatibility/llvmpipe аст; ин FPS-и Galaxy A35 ё санҷиши ду телефони ҷисмонӣ нест.

```bash
godot --headless --path . --fixed-fps 60 --script res://qa/rural_driver_test.gd
godot --headless --path . --fixed-fps 60 --script res://qa/rural_driver_route_test.gd
godot --headless --path . --fixed-fps 60 --script res://qa/rural_driver_loop_test.gd
OROM_GODOT=/path/to/godot-4.6.3 python3 tools/local_render.py --script res://qa/rural_driver_capture.gd
```

Dispatcher-и боррасонӣ, inventory-и хусусӣ, интихоби вақти кор ва натиҷаи LAN санҷишҳои алоҳида талаб мекунанд. Ин натиҷаҳо онҳоро пешакӣ PASS эълон намекунанд. Аниматсияи воридшавӣ blend-и authored sit бо ҳаракати маҳдуди root аст; motion capture-и махсуси мошини нав ва IK-и ҳамаи ҷузъҳои бадан ҳоло мавҷуд нест.
