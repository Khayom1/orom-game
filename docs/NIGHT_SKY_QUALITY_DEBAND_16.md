# Ҳалқаҳои ранги осмони шаб: номзади маҳдуди LEAD-NIGHT-02

## Ҳолат ва далели қаблӣ

Ислоҳи ситораҳо дар commit-и ҷудогонаи
`97e6a8d45e1b158a74c1a3f31739caa68dc847d5` нигоҳ дошта шудааст. Он 42 санҷиши
воқеии Mobile, 12 санҷиши Python ва баррасии мустақими ҳамаи 10 PNG-ро
гузашт. Ин кори пайдарпай он далелро бознависӣ намекунад. Файли
`qa/night_sky_quality_stars_only.gdshaderinc` байт ба байт ҳамон шейдери
қабулшуда аст, SHA256:

`1756a035b5ec122578e7ca1a5506cd6f3f2358252c90761f36ee3219ac138ddc`

**Иҷрои аввалини debanding дар Mobile аз хатои воқеии компилятсияи
shader ноком шуд ва қабул нашуд. Ислоҳи маҳдуди caller омода аст;
рендери такрории он ҳанӯз интизор мебошад.** Ҳеҷ натиҷаи визуалии
debanding, APK ё беҳбудии суръат барои он даъво намешавад. Далели
нокомӣ ва сабаби ислоҳ дар охири ҳамин ҳуҷҷат нигоҳ дошта шудаанд.

## Сабаби мушаххас

Дар тасвирҳои воқеии пешу паси ислоҳи ситораҳо ҳалқаҳои калон дар градиенти
торики осмон ва гирди моҳ дида мешаванд. Онҳо пеш аз ислоҳи ситораҳо низ
мавҷуд буданд. Канали моҳ ва абри shader байни он ду марҳила айнан
якхела буд.

Манбаи дақиқи Godot 4.6.3 роҳи мувофиқро нишон медиҳад:

| Қисм | Далел аз манбаи расмӣ |
| --- | --- |
| Буфери Mobile | [`render_forward_mobile.cpp`](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/forward_mobile/render_forward_mobile.cpp) `_render_buffers_get_preferred_color_format` формати `A2B10G10R10_UNORM_PACK32`-ро интихоб мекунад. |
| Миқёси қиматҳо | [`render_scene_buffers_rd.cpp`](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/storage_rd/render_scene_buffers_rd.cpp) дар роҳи маъмулии Mobile бе HDR2D multiplier-и 2-ро бармегардонад. |
| Навиштани осмон | [`environment/sky.glsl`](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/shaders/environment/sky.glsl) RGB-и осмонро пеш аз навиштан бо 0.5 миқёс мекунад. |
| Табдили охирин | [`effects/tonemap.glsl`](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/shaders/effects/tonemap.glsl) multiplier, exposure, Filmic ва sRGB-ро татбиқ мекунад. |
| Built-in-и қонунӣ | [`environment/sky.cpp`](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/renderer_rd/environment/sky.cpp) `FRAGCOORD`-ро ба координати воқеии fragment ва `use_debanding`-ро ба macro-и дахлдор мепайвандад. |

Дар саҳнаи воқеӣ exposure=1.04, white=1 ва mapper=Filmic сабт шудаанд.
Сатҳҳои пайдарпайи 10-bit, пас аз multiplier=2 ва ҳамин curve, ба
RGB-кодҳои `0, 8, 15, 21, 26, 30, 34, 37, 40, 43, 46, 49, 52…` табдил
меёбанд. Аз 960 ҷузъи RGB-и 320 пиксели қатори торики акси аслии AFTER,
954-то маҳз ба ҳамин сатҳҳо рост меоянд; 6-тои дигар қиматҳои мобайнӣ
ҳастанд, ки ба bilinear scaling-и 0.85 мувофиқанд. Сатр y=360, x=340…519 ва 760…899 аст. Ин хондани
PNG-и аслӣ мебошад, на тасвири аз нав сохташуда. Мувофиқати манбаъ ва
рақамҳо сабаби квантонӣ шудани ранги хаттиро дастгирӣ мекунад.

## Ҳудуди тағйир

Танҳо `lit_sky` як offset-и хурди пеш аз квантонӣ мегирад. Қимат аз
координати бутуни воқеии fragment ва омехтаи устувори uint32 ҳисоб мешавад.
Он вақт, texture-и нав, sine, derivative ё маълумоти камераро ҳамчун тухми
тасодуфӣ истифода намебарад. Ҳисоби худи ситораҳо бетағйир мемонад.

Ҳадди offset дар ранги хаттии саҳна ±1/1023 аст. Баъди multiplier=0.5-и
Mobile ин ба ним қадами буфери 10-bit баробар мешавад. Offset ба ҳамаи
каналҳо якхела дода мешавад, то grain-и рангаи ҷудогона илова нашавад.
Миёнаи намунаи 512×288 пиксел `6.0688199e-7` ва variance-и он
`3.1865820e-7` аст; variance-и uniform-и пешбинишуда `3.1851323e-7` мебошад.
Ин санҷиши статикӣ аст ва ба ҷойи дидани рендер намеистад.

Offset танҳо дар қисми намоёни осмони болои уфуқ, ҳангоми daylight<0.18,
бо fade-и мулоим ва `(1−ridge alpha)` фаъол мешавад. Роҳи reflection,
`lit_sky_prepared`, нимсфераи поён ва рӯз натиҷаи пешинаро бармегардонанд.
Баданаи `lit_sky_filtered`, моҳ, абр, туман, exposure, water ва public
shader signatures тағйир намеёбанд. Дар абри шаб низ grain-и хурди дохили
ҳамин ҳадд интизор аст; ин тағйири cloud density ё contrast нест.

Render mode-и умумии `use_debanding` интихоб нашуд: дар манбаи расмӣ он
ба тамоми баромади sky, аз ҷумла рӯз/cubemap таъсир мекунад ва amplitude-и
пеш аз multiplier-и ±1/255 дорад. Ин аз ҳудуди night-only-и ҳозира васеътар
аст. Танзими умумии project ё main тағйир дода намешавад.

## Санҷиш ва қабули ҳанӯз интизор

21 санҷиши Python, аз ҷумла ҳамаи 12 санҷиши қаблии ситораҳо, гузаштанд.
Онҳо reference-и ситораҳо ва номзади debanding-ро ҷудогона месанҷанд.
Онҳо reference-и дақиқ, ҳифзи helper-ҳои қабулшуда, ҳадди ним-bin,
тақсимоти бе offset-и миёна, wrap-и uint32 бо golden-и мустақили BigInt,
қиматҳои Filmic/sRGB ва fractional-level quantization-ро месанҷанд.

```bash
python3 -m unittest discover -s tests -p 'test_night_sky_quality_*.py' -v
python3 tools/night_sky_quality_deband_probe.py \
  --moon-before build/night-sky-quality-moon-night-before.png \
  --moon-after build/night-sky-quality-moon-night-after.png \
  --output build/night-sky-quality/deband-static-review.json
```

Гейти нав: `qa/night_sky_quality_deband_capture.gd`, marker
`OROM_NIGHT_SKY_DEBAND_RENDER_OK`, report `build/night-sky-deband-render.json`.
Он ҳамон панҷ ҷуфти камера/ҳаво/соат, 24 draw-и ҳадди ақал ва 12 мушоҳидаи
пайдарпайи пикселҳои устуворро талаб мекунад. Ҳаддҳои қаблии рӯз, об ва
resource allocation бетағйиранд. Барои ҳар ҷуфти шаб фарқи маҳаллии
канал ≤9 code value ва фарқи миёнаи ҳар канал/luma ≤1 code value талаб
мешавад; ин ба маънои exact-zero будани шаб нест. Тасвирҳои рӯз ва
944-намунаи об бояд ҳамон ҳадди сахти қаблиро нигоҳ доранд.

Камераи staged дар 24 draw воқеан ±1.25° ҳаракат мекунад. Ҳар framebuffer,
pose ва monotonic interval нигоҳ дошта мешавад; пас аз бозгашт ба pose-и
аввал image бояд exact-identical бошад. Ин ҳаракати камераи fixture аст,
на далели input-и плеер ё FPS. Баъд аз рендер ҳамаи PNG-и аслӣ ва ҳаракат
бояд бевосита дида шаванд: кам шудани ҳалқаҳо набояд бо grain-и намоёни
номатлуб, shimmering, brightening, тағйири моҳ ё гум шудани ситораҳо
иваз гардад. Агар чунин таъсир пайдо шавад, номзад қабул намешавад ва
commit-и 97e6 ҳамоно fallback-и санҷидашуда мемонад.

Барои дархости LR022/023 ҷуфти соҳили шаб инчунин дар ҳар марҳила
60 interval-и воқеии monotonic-ро пас аз warm/stable image ва се draw-и
холӣ сабт мекунад. Дар дохили ченкунӣ screenshot readback нест. Counter-и
расмии `viewport_get_measured_render_time_cpu/gpu` ва frame-setup CPU
алоҳида нигоҳ дошта мешаванд; zero/nonfinite ҳамчун unavailable қайд
мешавад. Манбаи API — [RenderingServer 4.6.3](https://github.com/godotengine/godot/blob/4.6.3-stable/doc/classes/RenderingServer.xml).
CPU-и viewport танҳо кори renderer аст, на AI/audio/autosave. Timer-и GPU
дар llvmpipe ченаки GPU-и физикии телефон нест. Frame cap, ҳамаи raw
intervalҳо, draw call, primitives ва camera/lighting metadata сабт мешаванд.
Ин муқоисаи кӯтоҳи пайдарпайи як саҳнаи яхкардашуда аст: аз вақти ҳалқаи
омодагӣ ё ин намунаи маҳдуд беҳбудии суръати маҳсулот хулоса намешавад.


## First native rejection and scoped compiler correction

The first Mobile run of exact commit `4c9a31805cf5c91d54ffed3ece006bac831d797d`
on 2026-12-15 was rejected. It exited with code 1 after 212.676 wall seconds:
56 assertions contained 11 failures, and the raw log contained 11 engine or
shader errors. The compiler rejected `FRAGCOORD` inside the shared `lit_sky`
helper. Calling that helper only for reflections does not exempt its
function declaration from compilation in the spatial water shader.

The failed report, 36 actual PNGs, logs and source/backend receipts are
preserved under `build/night-sky-deband/failed-4c9-first/`: 47 files and
5,519,130 bytes before the preservation manifest. The original hashes are:

- Child log SHA256: `45bcaa2d2325b5bdb76acf75e595cf8d9c805e1993964926d7ca11898b6a1dd2`.
- Native report SHA256: `dcdf4b5ee8bb45d8ca8b74394f994804cd9dddbb5ffbd846efaf9ff72f1d12c4`.

A separate Fauna movie may have overlapped this run. No exclusive-host or
performance conclusion is drawn. The observer could not identify the scoped
process through `/proc`, so RSS and HWM are unavailable, not zero.

The correction retains the actual original **three-argument** helper contract.
Its previously unused `vec3 texel` parameter becomes `screen_pixel`. Exactly
one `panorama.gdshader` caller supplies `vec3(FRAGCOORD.xy, 0.0)` from the legal
`sky()` entry point. The water caller remains byte-identical, passing
`vec3(0.0)` with `reflection=true`; it bypasses dither. Texture fetch count,
derivative placement, noise amplitude and distribution, night/ridge mask and
TIME independence remain unchanged. The filtered/prepared weather and water
functions remain unchanged.

The comparison fixture restores the panorama caller's exact original
`vec3(0.0)`, then requires the complete restored panorama SHA256
`bb735066795321723305d71d3cb85eb342e47c0abbc77a316613858566d074ac`
before substituting the immutable `97e6` include. Static checks accept only
this single explicit pixel-argument change and reject unrelated lighting,
cubemap or coordinate changes. The parameter-name guard permits only the
original or new name, with identical types and arity.

This corrects the compiler contract. Visual acceptance and all original
pixel, resource and mean limits still require a new actual run. No retry was
performed during the reserved external Terrain window, 15:25–15:35 UTC.

## Corrected c670: actual result on 2026-12-15

The preceding rejection and pending descriptions record the earlier checkpoints.
The corrected exact source `c670d0ac1ce588bbc58f3b82781f8aa2d5dd8158` subsequently
ran from 16:23:14.230790 to 16:26:34.602358 UTC. The unchanged 600-second native
bound was retained. It completed in 200.363 seconds with **58/58 assertions,
exit 0 and no engine/shader/leak errors**. The official 4.6.3 engine, private
Mesa backend, all 553 tracked source blobs and all raw/imported inputs matched
their before/after inventories. This was actual Forward Mobile/Vulkan on
llvmpipe, with no fixed-FPS mode; it is not a physical phone result.

Original evidence is in `build/night-sky-deband/corrected-c670-attempt1/`.
The native report SHA256 is
`834dcf97bfa2a97e9f6930efb2170e0d274d7260049c306e67b8732cc8e3d4c9`;
the complete child log SHA256 is
`66988edb10417ab207232b7e54fe7fd50e3e6eb5e9d0e5d21c0ec32b389da6ab`.
The original report remains unmodified; a separate review receipt records
which originals were opened and their visual limitations.

All five paired views met the original limits. Day output is exactly unchanged;
all 944 unobstructed water-ray pixels are exactly unchanged. Maximum night
channel differences are 7 for coast, 8 for moon and 6 for cloud, within the
unchanged limit of 9. The largest signed mean channel difference is
0.664577/255 in the moon view, below 1/255. Draw calls, primitives and measured
resource allocations match within every pair. All 24 staged camera samples
were captured, and the returned camera image is exactly identical to the start.

Direct inspection of the ten paired originals shows fewer broad gradient/halo
bands while the sparse stars, moon, clouds and shoreline remain. **Fine fixed
grain is visible**, especially across the dark blue sky. This is a deliberate
bounded tradeoff, not acceptance of the entire sky as cinematic or physically
accurate. Motion start, return and representative original frames were also
opened; this is not a played-back movie or proof of every possible camera speed.
The numeric motion and exact-return checks remain separate from that inspection.

The short sequential coast samples contain 60 actual intervals per phase:

| Metric | Before | After |
|---|---:|---:|
| Mean FPS from elapsed intervals | 10.567589 | 9.827522 |
| p50 interval, ms | 90.266 | 96.127 |
| p95 interval, ms | 142.761 | 136.772 |
| p99 interval, ms | 178.296 | 167.292 |
| Draw calls / primitives | 52 / 130762 | 52 / 130762 |

These samples do **not** demonstrate a speed improvement: the after median is
higher. They are a limited frozen-scene software-renderer observation, with
inspection-mode audio/autosave/AI exclusions. Cold preparation/settling times
are not benchmark results. Physical A35 performance, sustained shipping cost,
and final integrated weather behaviour remain outside this isolated proof.
