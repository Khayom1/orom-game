# Барқароркунии маҳаллии муҳит ва далелҳои source16

Ин ҳуҷҷат воситаҳои амалан истифодашудаи барқароркунии 15 декабри 2026-ро
нигоҳ медорад. Он натиҷаи профили ҳанӯз иҷронашударо эълон намекунад ва
далели гумшудаи 0.4-ро ҳамчун далели нав пешниҳод намекунад.

Манбаи бозӣ ҳамон `1cefb799ad4b6519b02ead0aded31d546c5cdf31` аст.
Артефактҳо ба иҷрои аслии `49544759209`, attempt1 тааллуқ доранд.
Барқароркунандаи маҳаллӣ APK, gameplay ё soak-и ивазкунанда намесозад.
Қабули ниҳоии маҳсулот аз натиҷаи иҷрои аслӣ, журналҳои пурраи он ва
санҷиши мустақили артефактҳои ҳамон манбаъ вобаста мемонад.

## Се воситаи амалкунанда

| Файл | Вазифа |
|---|---|
| `tools/recovery_artifact_ref.py` | Гирифтан ва санҷидани як ZIP аз file reference-и иҷозатдодашуда; URL танҳо дар хотира мемонад. |
| `tools/recovery_artifact_stdin.py` | Қабули як сатри JSON дар PTY-и худ бо echo хомӯш ва интиқоли он ба stdin-и PIPE-и collector. |
| `tools/recovery_owned_display.py` | Xorg-и алоҳидаи дорои authentication барои фармони дақиқи child; timeout ва поксозии process group дар `finally`. |

Ҳар се файл аз воситаҳои воқеан истифодашуда **байт ба байт** нусхабардорӣ
шуданд. Дар `tests/test_recovery_artifact_ref.py` танҳо сатри `SCRIPT` ба
ҷойи нави collector мутобиқ карда шуд; ҳамаи 14 санҷиши аслӣ нигоҳ дошта шуданд.
SHA-256 ва далели нусхабардорӣ дар `evidence/source16-recovery/` мавҷуданд.

## Гирифтани артефакт бе нигоҳ доштани URL-и имзошуда

Collector аз GitHub API metadata-и ҳамон артефактро бо ID, source commit,
run ID, repository ID, ҳаҷм ва digest мегирад. File reference-и муваққатӣ
танҳо суроғаи гирифтани байтҳо аст. Он ҷойи ин metadata ё digest-ро намегирад.
Collector helper-и ҳамсояи `tools/recovery_delivery.py`-ро бо SHA-256-и дақиқи
`370bf55b43df6f2450a73dc5205d6f7515bf8487626bda34ac5ca3d6ad696fea`
месанҷад. Агар helper дигар шавад, collector онро худкор қабул намекунад.

Фармон барои launcher-и дорои PTY:

```bash
python3 tools/recovery_artifact_stdin.py \
  python3 tools/recovery_artifact_ref.py \
  --destination /workspace/scratch/e1c0a20134c1/recovery/source16-original-ci \
  --name orom-prepared-assets
```

Пас аз паёми `READY: echo disabled; collector input will be a pipe`, caller
як сатри JSON-и bounded-ро тавассути stdin мефиристад. Онро ба command line,
shell history, файли payload ё журнали чопшаванда намегузорад. Шакли маълумот
`{"artifact": <actual API row>, "download_url": <actual file reference>}` аст;
дар ин ҳуҷҷат ягон URL-и имзошуда ё token вуҷуд надорад.

**Фарқи PTY ва PIPE:** танҳо launcher PTY-ро истифода мебарад, зеро command
runner-и ин муҳит stdin-и non-TTY-ро мебандад. Launcher `ECHO`, `ECHONL` ва
`ICANON`-ро муваққатан хомӯш мекунад. Collector тавассути
`subprocess.run(..., input=...)` як **PIPE-и non-TTY** мегирад. Ҳолати аслии
terminal дар `finally` барқарор мешавад. Ин тағйири daemon, дастрасӣ ё TLS нест.

Input ҳадди аксар 128 KiB ва як сатри JSON аст; гирифтани input 60 сония,
амалиёти collector 240 сония ва child-и bridge 250 сония маҳдуд аст.
Collector redirect-ҳоро аз нав бо allowlist-и HTTPS месанҷад; credential ё
cookie намефиристад. TLS аз CA-и платформа дар `SSL_CERT_FILE` ё
`REQUESTS_CA_BUNDLE` истифода мебарад. `verify=False`, `--insecure` ё TLS bypass
истифода нашуд.

Пеш аз нашри receipt digest/ҳаҷми ZIP, CRC, номҳои аъзои archive, symlink ва
special-file exclusions, collisions ва ҳар файли навишташуда санҷида мешаванд.
ZIP ва receipt-и мавҷуда иваз намешаванд. Чор натиҷа — ZIP-и аслӣ, directory,
member inventory ва receipt — танҳо баъди санҷиш нашр мешаванд.

### Артефакти prepared, ки воқеан барқарор шуд

| Майдон | Қимати сабтшуда |
|---|---|
| Artifact ID | `16884718147` |
| Ном | `orom-prepared-assets` |
| Байти ZIP | `93,677,679` |
| SHA-256-и ZIP | `0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79` |
| Файлҳои воқеӣ | `448` |
| Байти expanded | `130,388,726` |
| CRC | `true` дар receipt-и ҷамъоварии воқеӣ |
| SHA-256-и member inventory | `84d0974c29eecd1f657d1121f73279cf3287a3348451a808b1b12a7c46b5962a` |

Receipt-и аслӣ дар ин evidence нигоҳ дошта шудааст. `file_reference_url_retained`
`false` аст. Ин исботи байтҳо ва extraction мебошад; худи он қабули ниҳоии
APK, натиҷаи Android ё муваффақияти тамоми workflow нест. Он ZIP-и source16
аст; ба ZIP-и пешинаи 937 ё receipt-и гумшудаи 0.4 нисбат дода намешавад.

## Муҳаррик, Vulkan ва санҷандаи имзо

Муҳаррики пешнасбшуда 4.7.2 буд ва иваз нашуд. Official Godot4.6.3 дар
directory-и алоҳидаи `toolchain-restored` гирифта шуд. Танҳо `--version`
иҷро шуд; дар ин марҳилаи барқароркунӣ scene/import/profile оғоз нашуд.

| Воридот | SHA-256 / натиҷа |
|---|---|
| Official Godot4.6.3 ZIP, 71,806,687B | `d0bc2113065e481c9c2c2b2c37daa4e8be3fe9e27f0ab9ab0b6096e9a37907f3` |
| Extracted binary, 138,981,968B | `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3` |
| Actual `--version`, exit0 | `4.6.3.stable.official.7d41c59c4` |
| apksig8.6.1 JAR, 506,969B | `c070ed1394629d74641aa0906f60b2ffa1ee77e6366a1f93437f59717b1aeb89` |
| Debian Mesa25.0.7-2+deb13u1 package | `caf2f7d296b7522efe74e40a74bce762a3ce84c33b53b5e54e1248ac2e0a13a5` |
| Debian LLVM19.1.7-3+b1 package | `db0d614d61345ca710fb73e75105f1ec6e38898fa7b3aa99fa7eb7d8b0a11d57` |
| Extracted lavapipe library | `0004262f4dc95585492d55925face67a79a7c869ad8760b42ae01bd0bdb807a2` |
| Extracted LLVM library | `3523f50f635d2a1ea47518a392451f2854b92823ceaf1345fb806099dd1a3b8a` |

Ҳар ду Debian package аз repository-и расмии Debian13 гирифта шуданд. Се
имзои `InRelease` бо keyring-и насбшудаи Debian тасдиқ шуданд. SHA-256-и
`Packages.xz` ба `InRelease`, ва SHA-256/ҳаҷми package-ҳо ба он index мувофиқанд.
Package-ҳо танҳо дар directory-и хусусӣ extract шуданд; насби системавӣ нашуд.
`ldd` ҳамаи 31 library-ро ҳал кард ва `ctypes.CDLL`-и воқеии lavapipe exit0 дод.
Receipt ҳамаи library hashes ва ICD-и аслӣ/самарабахшро нигоҳ медорад.

Java21, ffmpeg7.1.6, Pillow13, Xorg, xauth ва dummy driver мавҷуд буданд.
Xvfb/xvfb-run ва ICD-и системавӣ мавҷуд набуданд. Аз ҳамин сабаб wrapper
Xorg-и дорои dummy driver ва ICD-и хусусии воқеиро истифода мебарад.
Ин хусусияти муҳити маҳаллӣ аст, на натиҷаи GalaxyA35.

## Display-и bounded барои фармони дақиқ

Wrapper `CONFIG`-и literal-ро аз `tools/local_render.py` бо AST мехонад;
он файли Python-ро import ё execute намекунад. Xorg authentication-и
`MIT-MAGIC-COOKIE-1` дорад; cookie пас аз қатъшавӣ ҳазф мешавад. `xdpyinfo`
дастрасии authenticated ва андозаи воқеии 1280×720-ро месанҷад.

```bash
LD_LIBRARY_PATH=/workspace/scratch/e1c0a20134c1/toolchain-restored/mesa-root/usr/lib/x86_64-linux-gnu \
VK_ICD_FILENAMES=/workspace/scratch/e1c0a20134c1/toolchain-restored/lvp-private.json \
python3 tools/recovery_owned_display.py \
  --config-source tools/local_render.py \
  --output /workspace/scratch/e1c0a20134c1/recovery/display-source16-fresh \
  --timeout 1800 \
  -- python3 tools/recovery_profile.py <explicit-profile-arguments>
```

Output бояд нав бошад. Wrapper child-ро бе shell оғоз мекунад ва exit code-и
воқеии онро нигоҳ медорад. Timeout, SIGTERM, SIGINT ва хатои оддӣ ба `finally`
мерасанд: process group-и child ва Xorg аввал TERM, баъди ҳадди интизорӣ KILL
мегиранд. PID-и group leader reap мешавад ва authentication file ҳазф мешавад.
SIGKILL-и худи wrapper ё нокомии тамоми host, мисли ҳар раванди дигар, Python
`finally`-ро иҷро карда наметавонад; дар ин ҳолат receipt-и муваффақ сохта намешавад.

Санҷишҳои воқеии non-engine:

- Child-и оддӣ exit0 дод; ҳар ду leader reap шуданд, TCP port баста ва cookie ҳазф шуд.
- Child-и дидаю дониста SIGTERM-ро нодидагиранда ба timeout расид; wrapper exit124
  дод, SIGKILL воқеан истифода шуд, ҳар ду leader reap шуданд, port баста ва cookie ҳазф шуд.

`display-wrapper-checks.json` ва ду receipt-и воқеӣ ин ҳолатҳоро нигоҳ медоранд.
Калимаи `FAILED` дар timeout receipt натиҷаи интизории negative case аст;
он муваффақияти ягон benchmark нест.

## Identity-и профили маҳаллӣ ва қабул

Муқоисаи нав CLI-и `--local-invocation-id local-source16-coast-20261215-01`-ро
истифода мебарад, **бе `--recovery-run`**. `execution_kind=local` ва
`recovery_workflow_run_id=null` мемонанд. Ин label танҳо invocation-и маҳаллиро
ҷудо мекунад; ID-и GitHub-ро тақлид намекунад. Талаби мувофиқати ҳамаи се
файли controller бо commit-и воқеии он нигоҳ дошта шудааст, бинобар ин тағйироти
нашрнашуда бояд пеш аз иҷро commit шаванд.

Ҳамаи маҳдудиятҳои [RECOVERY_PROFILE_16.md](RECOVERY_PROFILE_16.md), аз ҷумла
манбаи дақиқ,18 warmup/60 timed draws, commonfar240m-и беруна, backend hashes,
own-source imports/bake ва қайди contemporary resources амал мекунанд.
Далели нав ба `--baseline-dir` ё `--local-profile-dir`-и historical assembler
ҳамчун receipt-и кӯҳна дода намешавад.

Test discovery-и воқеии ҳамаи `test_recovery*.py` **116/116 PASS** дод
(37 collector +13 publisher +52 profile +14 artifact-ref); exit0 ва журналаш
дар evidence сабт шудаанд. Ҳар 14 санҷиши аслии artifact-ref нигоҳ дошта шуд.
Ин санҷишҳои Python қабули native profiling, Android, имзои APK ё санҷиши
визуалии ниҳоиро иваз намекунанд. Дар ин checkpoint ягон чунин муваффақияти
нав аз мавҷудияти controller ё toolchain хулоса карда намешавад.
