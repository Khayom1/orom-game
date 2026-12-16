# LR-129 · Exact-trim fuel and engine-audio controls

This detached review keeps three different things separate: **published tank capacity**, **published consumption under its stated protocol**, and **modeled fuel use in the Godot bench**. Only eight exact petrol trims are in scope. No gameplay numeric calibration, stock runtime, save, authority, device or prior package was changed.

## Source findings

Figures here are documentary values, **not results of the bench**. The machine-readable [reference ledger](evidence/references.json) binds each value to its exact trim, market, source, page/table, confidence and remaining unknowns. No entry claims direct comparability with the 72 km/h roller.

| Selected trim | Published capacity | Published consumption (L/100 km unless marked) |
|---|---|---|
| 2007 Poland Astra G Classic II 1.6 Z16XEP five-door 5MT | **52 L** G-family [Opel owner manual, PDF p. 270](https://autotrip.cz/wp-content/uploads/2023/04/Navod-k-obsluze-Opel-Astra-G.pdf#page=270); not separately stated in the exact PL sheet. | **8.6 urban / 5.4 extra-urban / 6.6 combined** in the [GM Poland factory sheet, PDF p. 3](https://dixi-car.pl/doc/opel-astra-classic-dane.pdf#page=3); 1999/100/EC. |
| 1999 S 320 W220.065 short 3.2 M112 5AT petrol | **About 88 L** in a [W220 owner-manual transcription](https://www.mercedesman.ru/en/S-Class/W220/main/manual/specifikacii-i-razmery-avtomobilya); trim-option/usable volume unknown. | **11.5 combined** and 276 g/km in the [Swiss FEDRO linked EC 93/116 homologation](https://opendata.astra.admin.ch/ivzod/4000-Typengenehmigungen_TAS/4100-json-Files/MV_1MC638.json), shared short/long petrol approval, not a separate 1999 German issue. The reproduced family manual says 11.0 combined; conflicting scopes are kept separately, not averaged. Do not use CDI data. |
| 2019 Russia LADA 4x4 21214 three-door 5MT | **42 L including reserve**, [AvtoVAZ manual, printed p. 79](https://static.lada.ru/files/manuals/lada_4x4_re_04_06_2019.pdf#page=80). The 65 L footnote is for the five-door. | **9.9 mixed lab** in the [same manual, printed pp. 76–77](https://static.lada.ru/files/manuals/lada_4x4_re_04_06_2019.pdf#page=78); no transfer as an exact steady consumption benchmark. |
| UK Prado 120 LC5 4.0 1GR-FE petrol five-door 5AT, Euro IV January 2007 | **87 L** in the [Toyota GB five-door fact sheet, PDF p. 2](https://xr793.com/wp-content/uploads/2022/12/2007-Toyota-Land-Cruiser-5-Door-Specs-UK.pdf#page=2). | [Toyota GB release of 22 Dec 2006](https://media.toyota.co.uk/revised-engines-for-toyota-land-cruiser/): **16.9 / 28.8 / 22.8 Imperial mpg**, respectively **16.71 / 9.81 / 12.39** after conversion. The separate fact sheet's **22.2 mpg / 12.7** and 305 g/km are not the revision's 22.8 mpg / 291 g/km. |
| 2010 Russia VAZ-21074-30 21067-20 petrol 5MT | **39 (42) L** in [AvtoVAZ 2010 combined Classic manual, printed p. 60](https://cardir.ru/istochnik/270/), exact variant/footnote association not promoted; retained toy value 39. | Exact manufacturer driving-cycle value **unknown**. The [AM-23-r 8.9 administrative norm](https://files.stroyinf.ru/Data2/1/4293835/4293835172.htm) is contextual for 21074/21067 5MT, not an exact -20 certification or substituted engine row. |
| 2004 Russia VAZ-21103 2112 1.5 16V 5MT | **43 L**, [family service book, Appendix 4](https://ru.djvu.online/file/4QaI11KWsy40S). | Manufacturer data reproduced in the [period 21103 comparison, 2112 last column](https://www.zr.ru/content/articles/6455-volga_gaz-3110_vaz-21103/): **5.5 at 90 km/h / 7.2 at 120 km/h / 8.8 urban**. Early family figures, not a separate 2004 certificate or a combined value. |
| Circa-1985 USSR VAZ-2106 1.57 carb 4MT | **39 L**, [NIИAT period handbook, pp. 28–29](https://djvu.online/file/E7JLHe1SqQfoa). | **8.5 at fixed 80 km/h**, period technical condition check at reference mass, not a cycle or an operating norm. |
| 1996 EU export Daewoo Nexia four-door GL G15MF 1.5 8v 55 kW 5MT | **50 L**, [Daewoo Motor Benelux brochure, PDF p. 29](https://www.autoweek.nl/autobrochures/download/2813/#page=29). | **5.3 at 90 km/h / 6.5 at 120 km/h / 8.8 urban** in the same table. No combined rate inferred. |

For the Toyota calculation, 1 Imperial gallon = 4.54609 L and 1 mile = 1.609344 km. The reference ledger keeps the published Imperial readings and derived metric readings distinct. Urban, fixed speed, extra-urban, older mixed/control methods, national administrative norms and simulator equivalents are not interchangeable. Neither the phase bench nor these sources establish real idle burn, an RPM-by-load consumption map, reserve quantity for missing variants, cold-start or deceleration fuel cut, towing, tyre/traffic/weather effects, or true refuelling on a full vehicle.

## Native controlled equivalent

Godot **4.6.3** runs unmodified source from **sanitized** `b6a011458cda6d88faa7b4540b2dc9a8e040f846`. No roster, duplicate model, inherited identity, legacy save or source cargo is loaded. The selected trim is joined by exact chassis catalog, powertrain and condition calibration key. Two fresh processes matched every byte of [native output](evidence/native.json).

- Neutral idle: four seconds settle, then **60 s** at 60 Hz with zero wheel speed.
- Cruise / higher load: same 72 km/h **virtual** roller speed, driveline radius from each exact catalog; identical warm-up and **60 s / 1.2 km** evaluation windows. Pedal controls 0.25 / 0.64. Manual fourth gear; automatics can select their own gear. Native positive signed wheel work, running state, engine-load feedback and the throttle threshold determine modeled powered duty. This is a held angular-speed boundary, not a physical roller/inertia model or road test. Higher shaft work is observed, not an assigned cargo mass.
- Release and coast: throttle zero at the same boundary after warm drive, **5 s / 100 m** of negative work. The existing toy treats nonpowered running at the idle rate, not ECU deceleration fuel cut. Coolant remains at an explicit 90°C fixture assumption; roughness is zero. Millimetre carry and milli‑litre residual are accounted for. No coefficients were optimized to published consumption.

| Prototype trim | Toy tank L | Modeled idle L/h | Modeled equivalent L/100 km low → high load | Native coast overrun control, mean bp |
|---|---:|---:|---:|---:|
| Astra | 52 | 0.710 | 7.711 → 8.468 | 1484 |
| S 320 | 88 | 0.980 | 11.820 → 13.032 | 1021 |
| Niva | 42 | 0.880 | 10.963 → 12.058 | 2023 |
| Prado | 87 | 1.060 | 14.259 → 15.647 | 818 |
| VAZ-21074-30 | 39 | 0.780 | 9.267 → 10.229 | 2003 |
| VAZ-21103 | 43 | 0.730 | 7.849 → 8.569 | 1648 |
| VAZ-2106 | 39 | 0.900 | 9.763 → 10.801 | 2117 |
| Nexia | 50 | 0.760 | 8.272 → 9.086 | 1749 |

At near-equal Astra RPM (**2672 → 2683**), increasing load shifted the smoothed load control **1174 → 5383 bp** along with measured model wheel output (**4.34 → 19.91 kW**). The bench routes three independent signals: actual crank-derived RPM, smoothed engine-load control and matched negative-work overrun. A nominal four-stroke event cadence (crank RPM × cylinder count / 120) is an engineering parameter, **not** an emitted frequency, waveform, recording, loudness, phase or calibrated realistic sound. On the exact tick each tiny-tank fixture reached zero fuel, all routed controls muted while raw modeled RPM still remained positive. Wrong trim, unconfirmed diesel and non-finite channel triggers also muted. No sample recordings, DSP sound, GPU rendering, real road measurements or mobile tests are claimed.

## Reproduce

From the workspace, with Python 3.11+, local Git objects, and the exact official Linux x86-64 Godot binary:

```sh
T=lr129/fuel_audio/tests
python3 -BO "$T/run.py" --git-dir "$PWD/lr114.git" \
  --godot "$PWD/lr114/target-engine/Godot_v4.6.3-stable_linux.x86_64"
python3 -B "$T/test_evidence.py"
python3 -BO "$T/test_evidence.py"
```

The runner verifies eight sanitized source blobs. It copies only those plus the authored probe into disposable projects, not an actual game tree. Omit `--godot` to check the checked-in receipt and local pins without executing Godot. Two native runs × **184 checks**; 32 modeled windows, eight mute/control checks, and five separate independent conversion/accounting/mutation tests. A brief comparison in a homologation cycle, calibrated per-engine recordings, and any real garage/supplier work remain out of scope.
