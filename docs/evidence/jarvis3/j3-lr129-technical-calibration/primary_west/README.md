# LR-129 western trim source ledger

Four **released detached** trim IDs are retained exactly. This is research evidence, not runtime tuning, road approval, or a new world/save branch. `ledger.json` records values at the source's level of applicability:

- **exact**: approved identity or published field for the matching model/context.
- **qualified**: genuine OEM, homologation, or original independent-test result with a declared market, configuration, body, date, or protocol limitation. Never silently turn it into an exact acceptance target.
- **derived**: audited units conversion; not a fresh measurement.
- **corroborated**: context or a concrete proxy, not an OEM target.
- **unknown**: explicit hold, with no numerical value. Multiple rows on a metric are intentional and not an ordered choice to accept the first number.

Query `rows[].claims[]` by both stable `model_key` and `trim_id`. Link through `source_id` to the source owner, market, document date, and direct URL in `sources`. `pdf_page` is one-based file page; `printed_page` is the document's annotation or page number, null where not verified. `section` and `field` distinguish columns/rows and machine fields. A null source digest means that the source was inspected live but its bytes were not pinned. No third-party full pages, PDFs or data dumps are bundled.

| Released trim | Best directly actionable findings | Still not proved |
| --- | --- | --- |
| Astra G/T98 Classic II PL five-door Z16XEP 5MT | [GM Poland, Feb 2007](https://dixi-car.pl/doc/opel-astra-classic-dane.pdf#page=2) separates five-door 4110×1709×1425 / WB2606 mm, driver-inclusive 1145 kg / 1610 kg permissible and the 1.6 column on [PDF p3](https://dixi-car.pl/doc/opel-astra-classic-dane.pdf#page=3): 76 kW at 6000, 147 N·m at 3600, 11.5 s/188, 8.6/5.4/6.6 L/100 km. [FEDRO 1OA824](https://opendata.astra.admin.ch/ivzod/4000-Typengenehmigungen_TAS/4100-json-Files/MV_1OA824.json) also confirms 188 and 3.74 in a distinct CH market. | 52 L and 195/60 R15 are useful related data, not exact PL five-door fitted equipment. The 1145 kg is body-level, not the local asset's measured mass. F17 CR is a documented choice; F13+ CR also exists. No Astra H 77/150 swap. |
| 1999 DE S 320 W220.065 M112.944 5AT | [Mercedes-Benz archive](https://mercedes-benz-publicarchive.com/marsClassic/en/instance/ko/220-series-S-Class-Saloons-1998---2002.xhtml?oid=453360) separates Sep 1998 introduction and Oct 24 Europe sales from selected 1999 sample. [FEDRO 1MC638](https://opendata.astra.admin.ch/ivzod/4000-Typengenehmigungen_TAS/4100-json-Files/MV_1MC638.json) confirms 165 kW at 5600, 315 N·m at 3000, 240 km/h, a5, 3.07, 11.5 L/100 under 93/116/EC and joint .065/.165 bounds. [Original NL road test](https://www.autoweek.nl/autotests/artikel/mercedes-benz-s-320-1999/) measured 8.8 s vs its separately quoted 8.2 s factory value. | Exact DE SWB per-axle/maximum unambiguous ratings, original 1999 8.2 s factory document, exact 722.618 S/W internal gear set, tank and equipment variant remain held. Don't use an 8.2 s figure for a later CDI just because it matches numerically. |
| UK LC5 GRJ120R 1GR-FE A750F 5-door H4 | [Toyota GB](https://media.toyota.co.uk/revised-engines-for-toyota-land-cruiser/) released Euro IV specification **22 Dec 2006**, on sale **1 Jan 2007**, 183 kW derived from 249 DIN PS/246 bhp, 380 N·m, 22.8 imperial mpg combined (12.39 L/100 km), 291 g. [FEDRO 1TA363](https://opendata.astra.admin.ch/ivzod/4000-Typengenehmigungen_TAS/4100-json-Files/MV_1TA363.json) confirms matching Euro IV-family 183/380, 12.4/291, **180 km/h** and 2850 kg MAM, CH/EC 1290/1800 kg axle limits. [Toyota NCF](https://toyotamanuals.gitlab.io/PZ471-Z00W0-CA/htmlweb/ncf/ncf276e/m_05_0250.pdf#page=2) independently repeats 180 and gives 3.727 petrol final and distinct H4/L4 ratios in exact 5-door configuration. | Reject 193 km/h as a published target and do not fake a governor. Earlier 9.1 s 0–100 from the 382 Nm/305 g fact sheet is not a verified Euro IV performance target. UK LC5 exact fitted curb, legal axle plaque, linear rolling radius, and laden clearance still held. The Swiss 1TA309 305 g record is before this revision. |
| 1996 European Nexia N100/KLETN GL 4-door G15MF 5MT | [Daewoo Motor Benelux](https://www.autoweek.nl/autobrochures/download/2813/#page=29) OEM source reports 55 kW at 5400, 123 N·m at 3200, 12.5 s/163, 990/1530 kg, 175/70 R13, 50 L. Fuel 5.3/6.5 L/100 km at fixed 90/120 and 8.8 urban in historical modes. January 1997 importer price list independently confirms the regional derivative. | Brochure is undated, not an individual 1996 CoC, and there are multiple 44/52/55-kW G15MF markets. Exact NL gear/final numerics retain an explicit hold; the separately documented 3.944 estimate is not imported from the DOHC certificate. Don't claim combined by averaging the three cycles. |

Nominal tire envelope is not wheel rolling radius. Nominal published GVW and axle maxima cannot always be attained simultaneously. Typical empty mass, running order with a 75 kg driver convention, and dry curb are not interchangeable. No matched 100→0 result with test conditions, per-point wet tire properties, factory torque maps, or axle-corner weighing was claimed. A numeric minimum running clearance with unstated load is not a laden-clearance target. `--frozen-trims` accepts only the exact bytes from the prior stage, SHA256 `9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f`, not a reformat or revision.

## Reproduce

From this directory, Python 3.10+ standard library only:

```sh
python -B build_ledger.py | cmp - ledger.json
python -B verify.py --frozen-trims /path/to/unmodified/released/powertrain_specs.json
python -BO verify.py --frozen-trims /path/to/unmodified/released/powertrain_specs.json
python -B -m unittest -v
python -BO -m unittest -v
# Optional with independently retrieved source bytes; offline comparison only:
python -B verify.py --source-file mb_fedro_1mc638=/path/to/MV_1MC638.json
```

Published trim reference was read from LR-127/128 candidate commit `b6a011458cda6d88faa7b4540b2dc9a8e040f846`, path `prototypes/jarvis3/j3-lr127-rural-fleet/lanes/powertrain/powertrain_specs.json`. Structural verification parses strict JSON, licenses no runtime change, and checks source kind/page/unit, fixed trim join, explicit unknowns, torque/shaft vs gear construction, and units. It does not claim to re-download or reverse-engineer a factory map.
