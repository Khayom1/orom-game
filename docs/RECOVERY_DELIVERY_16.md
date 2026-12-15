# Барқарорсозии далелҳои source16 бе сохтмони такрорӣ

Ин collector барои як манбаи дақиқ маҳдуд аст:

- Repository: `Khayom1/orom-game`, ID `1496545339`.
- Source: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
- Run: `49544759209`, attempt `1`, workflow `453799921`.
- Job-и build: `152542974979`; job-и soak: `152542975432`.
- Коммити controller ва run-и барқарорсозӣ алоҳида сабт мешаванд. Онҳо SOURCE_COMMIT-и APK-ро иваз намекунанд.

Дар checkpoint-и аввал ин се файл дар муҳити cloud навишта шудаанд. Executor offline буд; **санҷишҳои нав ҳанӯз иҷро нашудаанд**. Натиҷаи runner ва санҷиши воқеии archive баъдтар далели иҷро мешаванд. Навиштани тест ё commit далели PASS нест.

## Панҷ artifact-и таҳвил

Collector танҳо ин панҷ номро мегирад:

1. `orom-android-arm64`
2. `orom-build-evidence`
3. `orom-android-evidence`
4. `orom-native-product-evidence`
5. `orom-offline-soak`

Workflow artifact-и шашуми `orom-prepared-assets` низ месозад. Он ба таҳвили панҷгона дохил намешавад. Режими алоҳидаи `--prepared-only` танҳо ҳамин archive-ро барои барқарор кардани воридоти profiling мегирад.

Run бояд воқеан `completed/success` бошад. Collector ҳамон attempt ва ду job-и аслиро месанҷад. Агар run ҳанӯз идома дошта бошад, job ноком бошад, artifact гум шуда бошад ё digest набошад, қабул қатъ мешавад. Натиҷаи run-и дигар ё APK-и кӯҳна ҷойгузин намешавад.

## Иҷро

Талабот: Python 3.12, Git, Java 17, FFmpeg/ffprobe ва Pillow 11.3.0. Godot, эмулятор ва Android build tools барои ин collector лозим нестанд. JAR-и расмии `com.android.tools.build:apksig:8.6.1`-ро workflow-и caller мегирад; collector онро бо SHA-256-и собит дар assembler-и source16 месанҷад:

`c070ed1394629d74641aa0906f60b2ffa1ee77e6366a1f93437f59717b1aeb89`

Манбаи расмии JAR:
https://dl.google.com/dl/android/maven2/com/android/tools/build/apksig/8.6.1/apksig-8.6.1.jar

Checkout бояд объектҳои Git-и source16-ро дошта бошад: `fetch-depth: 0` ё fetch-и возеҳи ҳамин commit. Controller бояд аз checkout-и committed-и recovery иҷро шавад; байтҳои файли иҷрошаванда бо blob-и он муқоиса мешаванд. Source16 assembler мустақиман аз `git show 1cefb799:tools/assemble_delivery.py` бор мешавад.

```bash
python -m unittest discover -s tests -p 'test_recovery_delivery.py' -v

python tools/recovery_delivery.py \
  --repo "$GITHUB_WORKSPACE" \
  --output "$RUNNER_TEMP/orom-source16-recovery" \
  --apksig-jar "$RUNNER_TEMP/apksig-8.6.1.jar"
```

`GH_TOKEN` ё `GITHUB_TOKEN` танҳо ба дархости аввалини API дода мешавад. Барои job-и technical verification `contents: read` ва `actions: read` кофӣ мебошанд. Collector худ Git-ро push намекунад ва ҳуқуқи навиштан талаб надорад. Барои насохтани APK/soak-и такрорӣ ба recovery branch PR-и нав накушоед: workflow-и мавҷуда `pull_request` trigger дорад.

Барои таҳвили пурра, пас аз санҷиши technical, метавонед `--assemble-output "$RUNNER_TEMP/orom-source16-delivery"` илова кунед. Ин танҳо файлҳои мавҷударо бо assembler-и source16 ҷамъ мекунад; build ё test-и нав иҷро намешавад.

Барқарор кардани танҳо ассетҳо:

```bash
python tools/recovery_delivery.py \
  --repo "$GITHUB_WORKSPACE" \
  --output "$RUNNER_TEMP/orom-source16-prepared" \
  --prepared-only
```

Дар ин режим JAR лозим нест. Он `verified-run.json`, таҳвил, натиҷаи profiling ё визуалии қабулшударо эҷод намекунад. `ci/provider-run.json` ва `ci/provider-run-after.json` байтҳои аслии API мебошанд. `PREPARED_RESULT.json` равшан мегӯяд, ки profiling ва technical delivery иҷро нашудаанд.

## Файлҳо ва ҳифзи асл

Дар `output/ci/` archive-и аслии ҳар artifact, extraction-и алоҳида, `*-receipt.json` ва `*-members.json` боқӣ мемонанд. JSON-и хоми provider барои run, саҳифаҳои artifact ва job нигоҳ дошта мешавад. `artifact-provider-index.json` ҷамъбасти саҳифаҳо аст; онро ҳамчун JSON-и хоми як response муаррифӣ намекунем.

Receipt provider row-ро бо ин далелҳои ҳисобшуда пур мекунад: source commit, ҳаҷм ва SHA-256-и ZIP-и гирифташуда, шумораи файлҳо, CRC, ҳаҷми extraction ва hash-и inventory. Ҳар файли extraction дубора бо байтҳои ҳамон ZIP санҷида мешавад. Директорияи мавҷуда overwrite намешавад.

Логҳои аслии ду job дар `workflow-job.log` ва `workflow-soak-job.log` нигоҳ дошта мешаванд. Collector онҳоро ва логҳои artifact-ҳоро бо `scan_logs`-и **ҳамон source16 assembler** месанҷад. Танҳо баъд аз ин `raw_runtime_logs_accepted=true` сабт мешавад. Marker-и PASS дар аввали лог хатои teardown-и дертарро пинҳон намекунад.

Сипас assembler-и committed воқеан ABI-и ARM64, embedded source/build identity, notice-ҳо, permission-ҳо, signature-и APK, native gates, Android reports, soak, media ва profiler-ро месанҷад. Имзои development бояд ин бошад:

`f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162`

Ин fingerprint-и certificate-и оммавӣ аст. Калиди хусусӣ хонда, сохта ё нашр намешавад.

Дар охир run/index дубора хонда мешаванд. Иваз шудани attempt, source, artifact ID, digest ё ҳаҷм қабулро қатъ мекунад. Archive-и номувофиқ ва натиҷаи қисман гирифташуда барои ташхис нигоҳ дошта мешаванд; онҳоро қабулшуда ҳисоб намекунем.

## Маҳдудиятҳои боргирӣ

- Дархостҳо танҳо HTTPS. API танҳо repository-и муайяншуда.
- Redirect-и archive/log танҳо ба storage-и GitHub/Azure-и allowlist. Authorization ва cookie ба redirect намегузаранд.
- URL-и имзошуда танҳо дар хотира истифода мешавад; дар log, receipt ё failure message сабт намешавад.
- 1 GiB барои як ZIP, 2 GiB ҷамъ барои ZIP-ҳои интихобшуда; 512 MiB барои як member; 2 GiB extraction барои як archive ва 6 GiB ҷамъ.
- 20 000 member, compression-и stored/deflate, ratio-и ҳадди аксар 1000; symlink, special file, duplicate/case collision, path traversal, шифргузорӣ ва private signing/environment files рад мешаванд.
- Socket 30 сония, transfer 240 сония, collection 1200 сония. Workflow-и caller бояд timeout-и умумии худро низ дошта бошад.
- ZIP preflight пеш аз decompression анҷом меёбад. CRC ва ҳамаи байтҳо баъд санҷида мешаванд.

Ин ҳадҳо барои далелҳои мавҷудаанд. Агар ҳад воқеан нокифоя барояд, сабабро аз provider metadata ва archive-и аслӣ муайян кунед; қабулро хомӯш накунед.

## Preview барои бозбинии мустақил

`output/preview/` то **20 MiB**, бо manifest дохил, маҳдуд аст. Он PNG-ҳои аслӣ, чанд report-и аслӣ ва receipt/summary-ҳоро нусха мекунад. Ҳеҷ resize, re-encode, тасвири сохта ё soundtrack нест.

`PREVIEW_MANIFEST.json` дорои source/run-и аслӣ, controller commit/recovery run, `review_status: pending` ва inventory-и ҳамаи файлҳо ғайр аз худи manifest мебошад. Ҳар image/report инчунин artifact ID, hash-и ZIP, member path, byte count ва SHA-256-и аслиро дорад. Файлҳои аз буҷет берун дар `omitted` номбар мешаванд; аслҳо дар `ci/` боқӣ мемонанд.

Collector `visual-inspection.json` намесозад. Набудани он дар assembler натиҷаи дурусти `pending` медиҳад. Publisher-и алоҳида, агар root лозим донад, танҳо inventory-и маҳдудро ба branch-и proof бо expected-head/non-force менависад; он ҳам тасдиқи визуалӣ намесозад.

## Profiling ва далели гумшуда

Pair-и маҳаллии source16/0.4 бо сабаби disconnect-и executor нотамом монд. Collector онро PASS намегӯяд ва аз FPS-и CI барои он pair истифода намекунад. `local_baseline_comparison_available=false` боқӣ мемонад. Ҳар profiling-и барқароршуда run ва packet-и нави худро талаб мекунад; рақамҳои таърихӣ ҷойгузини raw evidence нестанд.

## Санҷишҳои нав

Fixture-ҳо missing/duplicate artifact, wrong source/fork/attempt/job, digest/size mismatch, secret/symlink/path traversal, ZIP expansion/CRC, token forwarding, unknown redirect host, truncation ва resource leak пас аз PASS-ро месанҷанд. Санҷиши raw log аз verifier-и воқеии source16 истифода мекунад. Онҳо ба API-и зинда намераванд.

## Истинодҳои расмӣ

- Artifact REST API: https://docs.github.com/en/rest/actions/artifacts
- Job logs API: https://docs.github.com/en/rest/actions/workflow-jobs#download-job-logs-for-a-workflow-run-job
- Artifact digest validation: https://docs.github.com/en/actions/tutorials/store-and-share-data#validating-artifacts

`download-artifact`-и стандартӣ барои digest mismatch танҳо warning медиҳад. Барои ҳамин collector SHA-256 ва ҳаҷми archive-и аслиро қатъӣ муқоиса мекунад ва ZIP-ро нигоҳ медорад. Action-ҳои source16 бо major tag (`@v6`, `@v5`, `@v4`) ишора шудаанд; онҳоро ҳамчун immutable SHA pin муаррифӣ намекунем.
