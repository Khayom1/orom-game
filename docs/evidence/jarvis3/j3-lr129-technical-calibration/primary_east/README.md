# LR-129 Eastern vehicle source audit

Scope: the four already released workbench cars, not all VAZ variants and not
an order to modify them. Audited 160 observations and 21 public citations; 16
observations are supported by exact-year/applicable original documents, 41
are explicit nulls. Public LR127 chassis, powertrain, art lock and stage
manifest were read and hashed. The native chassis and approved v2 art agree on
all four axle sockets in each model; internal agreement is not proof of
historical trim authenticity. No code, generated art or release was changed.

## Decision-useful distinctions

| Released trim | Best applicable evidence and unresolved differences |
|---|---|
| 2019 RU Niva 21214 three-door | [AVTOVAZ June 2019 manual, p71](https://device.report/m/70ca35f7e28c48ea7c54dad72160fc23ee3d332f0a225aabec4510b7bb6019d5.pdf#page=73): 1210 kg empty, 1610 kg RMM, 200 mm minimum laden clearance on 185/75R16 at **315 mm static loaded radius**. [p76](https://device.report/m/70ca35f7e28c48ea7c54dad72160fc23ee3d332f0a225aabec4510b7bb6019d5.pdf#page=78): 61 kW net at 5000 rpm, manufacturer's special-method 142 km/h/17.0 s and roller combined 9.9 L/100 km; [p78](https://device.report/m/70ca35f7e28c48ea7c54dad72160fc23ee3d332f0a225aabec4510b7bb6019d5.pdf#page=80) 42 L including reserve. [Signed earlier P2 annex](https://ruscoc.ru/ru/home/lada-2121-2131-sertifikat-tc-ru-e-ru-mt02-00271/TC%20RU%20E-RU.MT02.00271.P2-original.pdf#page=3) gives 1285 kg running order, separate 800/870 kg caps, 129 Nm at 4000, .818 fifth, 3.910 final, 1.2/2.135 transfer. This annex expired in 2018; these fields are not independently verified under exact June 2019 OTTS. Model .335 m rolling and .344 m visual radius are not the static .315 m. |
| 2010 RU VAZ-21074-30, 21067-20 five-speed | [Factory parts catalog](https://ru.scribd.com/document/1000240803/%D0%9A%D0%B0%D1%82%D0%B0%D0%BB%D0%BE%D0%B3-%D0%B4%D0%B5%D1%82%D0%B0%D0%BB%D0%B5%D0%B9-LADA-2107-2010) supports strict engine/trim identity; [2010 owner-manual index](https://cardir.ru/istochnik/270/) p55 lists 1060/1460 kg and raised-point laden clearances down to **90 mm under catalyst** on 175/70R13. P58 lists 54.8 kW for exact -20 engine; p59 150 km/h across named sedans incl. -30. Original manual URL was unavailable; all page-indexed values are held below original. The earlier -20 trim's 16 s is not this model. Exact 2010 peak RPM/torque, gearbox pairing, measured unladen clearance and 0–100 remain unresolved. |
| 2004 RU VAZ-21103, 2112 1.5 16V five-speed | [Factory album actually dated 1998, PDF p3](https://www.ladaklub.com/manualy/obrazova101112/VAZ2110_2111_2112.pdf#page=3): 4265×1680×1420 mm, 2492 mm wheelbase, 1400/1370 track, 1035 kg, 185 km/h, 12.5 s full-mass 0–100. [2004 contemporary article](https://www.zr.ru/archive/zr/2004/03/diesiatyi-val) quotes 1050 kg/approximately 67 kW at 5600 and 127.5 Nm at 3700; not a factory original. [Date-range model catalog](https://www.drom.ru/catalog/lada/2110/201269/) corroborates current native/art 1410/1380 but is secondary. Difference from older factory figure is 5 mm each hub, not a release pairing error. Matching 2004 wheel-offset approval is still needed. [1999 workshop data](https://djvu.online/file/9CZSZj0SzK67H) independently lists loaded reference radius 265 mm, GOST 68/128.3 kW/Nm, rated final gear options 3.706 and 3.937, and dry/flat/smooth asphalt loaded 80 km/h stopping limits (38 m service; 85 m single-circuit reserve). Do not infer a matched 2004 ABS test or 2004 road-load validation. |
| Circa-1985 USSR VAZ-2106 1.57 four-speed | [NIИAT 1985 ed., pp28–29](https://djvu.online/file/E7JLHe1SqQfoa) is based on factory material current in 1982. It gives 1045 kg own (560 front/485 rear), 1445 kg full (662/783 kg loading, not individual rated caps), 165SR13, 39 L AI-93, 4MT 3.24/1.98/1.29/1.00, reverse 3.34, **4.10 final**. [Repair manual section I](https://djvu.online/file/hIkezOpUWFBAj) separates GOST 55.5 kW at 5400 and 116 Nm at 3000 from DIN 56.6/118 at same speeds. Released 3.90 and 118 Nm at 3500 are calibration, not a supported period rating. Later 3.90/4.10 family and mixed 4MT/5MT data do not prove a 1985 road configuration. 16 s driver plus passenger ≠ 17.5 s laden. FIA Group 2 omitted as road tuning authority. |

## How to read the data

The JSON keys are model IDs and each contains its exact release trim ID,
year, market and independently bounded observations by field. Every positive
observation has source ID, page/table locator, actual condition, method class,
units and an applicability label. Exact original/mirrored manufacturer
documentation is distinct from page-indexed sources, earlier same-model
approval, contemporaneous press, unpinned technical publications or competition
records. Unknown always means null; no default dimension, axle load or test
threshold is substituted. Source URLs and publication provenance are supplied;
no online file SHA-256 is invented from a URL slug. No copyrighted manual
or image is redistributed.

No comparison here converts either skid-test distance into brake torque,
static tire radius into effective rolling radius, advertised economy into
field fuel use, axle limits into actual loaded distribution, or one road
condition into all-world accuracy. There is no exact CdA/coastdown, fitted
spring/damper/CG or dynamometer curve for any four cars in this lane. There
is no new approved art geometry and no stock/world/device authority.

## Reproduce offline

From the source directory, supply the public LR127 integrated release stage
where the four manifest/source files exist at their relative runtime paths.
All hashes are pinned by this lane before any lookup.
```bash
python -B evidence_data.py | cmp - trim-evidence.json
python -B verify_evidence.py --evidence trim-evidence.json --release /path/to/lr127-public-stage | cmp - native-reconcile-receipt.json
python -B -m unittest -v test_evidence
python -O -B -m unittest -v test_evidence
```
Tests use the same relative workspace LR127 public stage by default and write
only a narrow temporary comparison fixture below this lane. Ordinary and
optimized Python each pass 18 tests; regenerated JSON and receipt are
byte-identical. This is read-only native **input** reconciliation, not a new
native run, road-test certification or gameplay accuracy receipt.
