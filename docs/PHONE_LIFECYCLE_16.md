# LEAD-LIFECYCLE-02 — телефон ҳангоми pause ва focus

## Доираи номзад

Ин номзади ҷудогона аз source16 `1cefb799ad4b6519b02ead0aded31d546c5cdf31` оғоз шудааст. Ду файли runtime тағйир меёбанд: `game/phone.gd` ва `game/product_world.gd`. Он рафтори телефон ва идоракунии бозиро дар сарҳади рӯйдодҳои барнома ислоҳ мекунад. `main.gd`, AudioManager, LAN, муҳаррики мошин, shader ва ҷаҳони бозӣ дар ин branch тағйир намеёбанд.

**Ҳолати ин checkpoint: source/static candidate; 8/8 санҷиши Python PASS.** Log-и воқеии static дар `build/phone-lifecycle/static.log` аст (SHA256 `04e66096c3ef630bb9415156c554b8fd17b9af8543f4f3b07a9806b045a19dab`); `git diff --check` тоза аст. QA-и native ва рендерӣ навишта шудааст, аммо то озод шудани навбати PERF иҷро намешавад. Ин ҳуҷҷат натиҷаи Android, сабти микрофон, ҳосилнокӣ ё қабули тасвири навро эълон намекунад. Номзади ҷудогонаи NIGHT02 дар branch-и худ боқӣ мемонад.

## Сабаби мушаххас

Source16 барои PAUSED ва FOCUS_OUT як boolean дошт. Ҳар RESUMED ё FOCUS_IN онро тоза мекард. Вале ин ду монеа мустақиланд: барнома метавонад аз pause барояд, аммо то ҳол focus надошта бошад.

| Рӯйдод | Pause | Focus | Ҳолати зарурӣ |
|---|---:|---:|---|
| PAUSED | ҳа | ҳа | ғайрифаъол |
| FOCUS_OUT | ҳа | не | ғайрифаъол |
| RESUMED | не | не | ҳанӯз ғайрифаъол |
| FOCUS_IN | не | ҳа | фаъол |

Тартиби баръакси release ҳам ҳамин шартро дорад. Номзад ду ҳолатро алоҳида нигоҳ медорад; танҳо `not paused and focused` пешнамоиш, даври хизматрасонии телефон ва input-и ProductWorld-ро барқарор мекунад. Рӯйдодҳои такрорӣ save, reset ё оғозро бе зарурат такрор намекунанд. Phone Focus пас аз бозгашт худкор кушода намешавад. Монеаи Settings ва transition-и нишастан ба мошин боқӣ мемонанд.

Микрофони LAN дар source16 аллакай ҳамин ду шарт, иҷозати воқеӣ, хоҳиши возеҳи занг ва accepted call-ро месанҷад. Ин номзад он роҳро дигар намекунад. Ислоҳи AudioManager-и алоҳида ва масъалаи engine/tyre audio-и мошин низ берун аз ин branch ҳастанд.

## Акс ва навор

Акс ду сигнали воқеии `RenderingServer.frame_post_draw`-ро интизор мешавад. Пештар pause, focus loss, screen lock ё баромадан аз Camera boolean-и дархостро бекор намекард; callback метавонист баъдтар texture-и кӯҳнаро захира кунад. Pocket boolean-ро тоза мекард, вале reopen-и фаврӣ онро барои акси нав true мекард: callback-и кӯҳна метавонист дархости навро истеъмол кунад.

Акнун ҳар shutter рақами афзояндаи худро дорад. Баъди **ҳар ду** draw рақам, ҳолати pending, ҷой доштани node дар tree, foreground, кушода будани телефон, равшан будани экран ва Camera-и фаъол аз нав санҷида мешаванд. Callback-и бекоршуда рақам ё boolean-и дархости навро тағйир намедиҳад.

Pause/focus loss, lock, app change, pocket, lens change, camera-mode change ва хориҷ шудани node дархости кӯҳнаро бекор мекунанд. Аксгирии муваффақ ҳамоно ду draw ва ҳамон файли JPEG-и воқеиро истифода мебарад; footage ё screenshot-и сохта вуҷуд надорад.

Навор ҳанӯз MJPEG AVI-и маҳдуд ва бе садост. Identity-и recorder, ки пештар ҳам вуҷуд дошт, нигоҳ дошта мешавад; callback инчунин контексти фаъолро месанҷад. Background навори ҷориро қатъ мекунад ва frame-ҳои воқеии то он лаҳза ҷамъшударо бо роҳи пешина захира мекунад. Foreground сабтро худкор аз нав оғоз намекунад.

## Мусиқӣ

`AudioStreamPlayer.finished` метавонад дар сарҳади focus loss ба навбати callback расида бошад. Пештар `music_next` бе санҷиши foreground stream-и навро оғоз мекард. Дар ҳолати blocked ҳам интихоби оҳанг ва ҳам toggle бармегарданд. Мусиқии қаблан боздошташуда танҳо бо амали возеҳи истифодабаранда давом мекунад; ин номзад autoplay-и foreground-и нав намеафзояд.

## Санҷишҳои омодашуда

- `tests/test_phone_lifecycle_static.py`: source-contract checks; assignment-и нодуруст/нопурра рад мешавад, шаш тартиби дурусти acquire/release аз assignment-ҳои воқеии source санҷида мешаванд, token ва cancel boundary-ҳо bound шудаанд. Ин иҷрои Godot нест.
- `qa/phone_lifecycle_test.gd`: main-и воқеӣ, `root.propagate_notification`, keyboard input, ҳар ду тартиби partial release, callback-и signal-и finished дар ҳолати blocked, Settings, дари воқеии мошин, pause-и transition ва баромади supported. Signal replay далели шунидани садо ё natural audio completion нест.
- `qa/phone_lifecycle_capture.gd`: Phone/Player-и воқеӣ дар саҳнаи хурди 3D бо объектҳои ранга. JPEG аз viewport-и воқеӣ, ҳафт cancellation boundary, reopen-и фаврӣ бо ду request-и ҳамзамон ва AVI-и воқеӣ ҳангоми focus loss санҷида мешаванд. Ин санҷиши ownership-и capture аст, на screenshot-и ҷаҳони пурра ё арзёбии ҳунарии даст.

Ҳар gate source inventory-и худро пеш/пас hash мекунад. Навиштаҳои log, файлҳои gallery ва натиҷаҳои ноком бояд ҳифз шаванд; шумораи check-ҳо hardcode нашудааст.

Фармонҳои навбатӣ, танҳо баъди иҷозаи муҳаррик:

```sh
godot --headless --audio-driver Dummy --path . --script res://qa/phone_lifecycle_test.gd
godot --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan --path . --script res://qa/phone_lifecycle_capture.gd
```

Native: marker `OROM_PHONE_LIFECYCLE_OK`, `build/phone-lifecycle-native.json`. Render: marker `OROM_PHONE_LIFECYCLE_RENDER_OK`, `build/phone-lifecycle-render.json`, ду JPEG, ду AVI ва `phone-lifecycle-world.png`. Рендер бо display-и воқеӣ иҷро мешавад; headless ба ҷойи он қабул намешавад. Гузориши охирин бояд engine, renderer, source hashes ва ҳамаи check-ҳоро нигоҳ дорад. Ҳоло натиҷаи ин ду gate **pending** аст.

## Санҷиши latch-и video ва setup-и барвақт

Дар source16 ва ин номзад `stop_recording` ё `start_recording` парчами `_capture_busy`-ро тоза намекунад. Callback-и пешина ягона соҳиби latch мемонад; дархости recorder-и нав то анҷоми он ба await-и дуюми ҳамзамон роҳ намеёбад. Аз ин рӯ барои ин race тағйири тахминии runtime карда нашуд. Fixture-и render пайдарҳамии воқеии stop → restart ҳангоми frame-и pending-ро месанҷад: callback-и кӯҳна пикселҳоро мепартояд, latch-ро озод мекунад ва recorder-и нав баъд frame-и худро мегирад. Дар ин қисми fixture худи `_capture_video_frame` мустақиман даъват мешавад, аммо await ва image-и ҳар frame аз RenderingServer-и воқеӣ мебошанд; frame-и синтетикӣ ворид намешавад.

Fixture-и native инчунин Phone/ProductWorld-и ҳанӯз setup-нашударо notification медиҳад, pause-и такрориро месанҷад ва баъд viewport-и воқеии Phone-ро месозад. Ҳолати focus-и пешина бояд аз setup ҳам гузарад. Ин assertion-ҳо ҳанӯз натиҷаи native надоранд.

Пас аз иловаи ду fixture-и боло ҳамон 8/8 static check боз PASS шуд: `build/phone-lifecycle/static-extended.log`, SHA256 `310c2c26f6f099b94bb87df9434af9b66585bd441220b9d95258a77ec02f4b73`. Runtime аз checkpoint-и аввал дигар нашуд; native ва рендер ҳанӯз pending мебошанд.

## Натиҷаи воқеии exact 8ce — 15 декабри 2026

Қайдҳои `pending`-и боло ҳолати checkpoint-ҳои пешинаро нигоҳ медоранд.
Source-и дақиқи `8ce455bb886110b084519f5175c381d4449a3ed6` акнун ду gate-и
воқеиро гузаштааст; runtime дар байни онҳо тағйир наёфт.

| Gate | Вақти воқеии UTC | Ҳудуд | Натиҷа |
|---|---|---|---|
| Main/native | 15:59:01.993178–15:59:11.873109 | 120 s, fixed 60 | 24/24, exit 0 |
| Mobile/render | 16:28:04.061281–16:28:57.281424 | 300 s, бе fixed FPS | 32/32, exit 0 |

Ҳар ду log бе engine error, ObjectDB leak ё resource-retirement error анҷом
ёфт. Муҳаррики расмии Godot 4.6.3, ҳамаи 547 source blob, asset/import cache
ва backend пеш/пас яксон буданд. Native аз main-и пурра notification ва
input/дар/нишастани воқеиро месанҷад; Mobile сценаи хурди Phone/Player-и
воқеиро бо объектҳои ранга истифода мебарад. Ин далели lifecycle-и Android-и
физикӣ, санҷиши микрофон, сифати тамоми ҷаҳон ё ҳосилнокии дастгоҳ нест.

Фармонҳои CI бо timeout-и берунӣ ва санҷиши қатъии log:

```sh
godot --headless --audio-driver Dummy --fixed-fps 60 --path . \
  --script res://qa/phone_lifecycle_test.gd
godot --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan \
  --resolution 1280x720 --path . --script res://qa/phone_lifecycle_capture.gd
```

Native report SHA256:
`08d25a64177ab428fbc93b1cc99eefc51a2665f2e09a2d5c8a015af3520b7efd`;
native raw log:
`a474a7746f5baef1a8427a101d2ce437ae832d6b46bf01824a39bc572b838a84`.
Render report SHA256:
`f6c52d7ff0ed15e68c381bf692d0e4d08f8ce86df9f3cae9e89a298d3b4ccea6`;
render raw log:
`67c8137e69d0c8e8cf84108382e0c0df0fffe7279648be2c6736432fc8ee2c34`.
Ин original report-ҳо тағйир дода нашудаанд. Receipt-и ҷудогона натиҷаи
кушодани тасвирҳо ва `ffprobe`-и файлҳои аслиро нигоҳ медорад.

Ҳар ду JPEG ва PNG-и viewport бевосита дида шуданд: box-и сурх, sphere-и
кабуд ва фарши сабз аз сценаи 3D воқеан сабт шудаанд. `ffprobe -count_frames`
ду AVI-ро чунин тасдиқ кард:

| Файл | Андоза | Frame-и воқеӣ | Давомнокӣ | Audio |
|---|---:|---:|---:|---|
| `phone-lifecycle-background-stop.avi` | 360×640 MJPEG | 2 | 0.213927 s | вуҷуд надорад |
| `phone-lifecycle-video-restart.avi` | 360×640 MJPEG | 2 | 0.200000 s | вуҷуд надорад |

Давомнокии fixture-и restart аз interval-и возеҳи 0.1 s меояд; он ченаки
суръати воқеии camera нест. Пикселҳо аз rendering-и воқеӣ мебошанд. Ҳамаи
ҳафт роҳи cancel, request-и нав пас аз callback-и кӯҳна, қатъи AVI ҳангоми
focus loss ва recorder-owned latch бе суст кардани assertion гузаштанд.
Main clock, LAN microphone, AudioManager ва vehicle audio ҳанӯз scope-ҳои
алоҳидаанд; ин натиҷа онҳоро ба таври худкор қабул намекунад.
