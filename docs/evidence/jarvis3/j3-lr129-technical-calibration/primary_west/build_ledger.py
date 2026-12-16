#!/usr/bin/env python3
"""Rebuild the hand-transcribed western-trim evidence without networking."""
from __future__ import annotations

import json

SOURCES = {}
ROWS = []


def source(key, klass, publisher, title, url, date, market, fmt, digest=None):
    SOURCES[key] = dict(source_class=klass, publisher=publisher, title=title, url=url,
                        document_date=date, market=market, format=fmt, sha256=digest)


def row(model, trim, market, year, engine, transmission, body, note):
    out = dict(model_key=model, trim_id=trim, market=market, trim_year=year, engine=engine,
               transmission=transmission, body=body, applicability_note=note, claims=[])
    ROWS.append(out)
    return out


def block(row_data, s, status, section, items, *, pdf=None, printed=None, note=None, protocol=None):
    for metric, value, unit, *extra in items:
        row_data["claims"].append(dict(metric=metric, value=value, unit=unit, status=status,
            source_id=s, locator=dict(section=section, pdf_page=pdf, printed_page=printed,
                                      field=extra[0] if extra else metric),
            note=note, protocol=protocol))


def hold(r, metric, unit, reason):
    r["claims"].append(dict(metric=metric, value=None, unit=unit, status="unknown", source_id=None,
                            locator=None, note=reason, protocol=None))


A = ("oem_service", "Adam Opel/Vauxhall", "Astra G workshop")
AP = "https://workshop-manuals.com/vauxhall/astra-g/k__clutch_and_transmission/manual_transmission_front_wheel_drive/manual_transmission_f_16/f_18/f_20/f_25/f35/specifications/"
source("opel_pl_2007", "oem_brochure", "General Motors Poland", "Astra Classic II Dane techniczne, PL_Astra_Classic_2007_tech.xls", "https://dixi-car.pl/doc/opel-astra-classic-dane.pdf", "2007-02-01", "PL", "pdf", "7fb1d61e03ea8d4a4f74f8bbe507f33a55bdb7885e5ec253a716c157238040d9")
source("opel_pairing", *A, AP+"manual_transmission_and_differential_(f13/f13plus/f17/f17plus/f18/f23/f35)/", None, "Astra G service family", "html")
source("opel_ratios", *A, AP+"transmission_ratios_(f13/f13plus/f17/f17plus/f18/f23/f35)/", None, "Astra G service family", "html")
source("opel_hr_f69", "homologation", "Centar za vozila Hrvatske", "A.0499.00260.01 Classic II 1.6 Twinport", "https://jomologia.hr/Detalji?id=3710&redniBroj=1", None, "HR", "html")
source("opel_older_manual_pl", "oem_manual", "Adam Opel", "Instrukcja Obsługi – Opel Astra II", "https://www.scribd.com/document/249084663/Instrukcja-Obs%C5%82ugi-Opel-Astra-II", None, "PL, prior G-family", "html")
source("opel_uokik", "government_record", "UOKiK, notification by General Motors Poland", "Samochody Opel astra G i H z silnikiem Z16XEP", "https://archiwum.uokik.gov.pl/powiadomienia.php?news_id=817", None, "PL older affected builds only", "html")

o = row("opel_astra_g", "astra_g_classic2_2007_pl_z16xep_mt5", "PL", 2007, "Z16XEP", "F17 CR 5MT, FWD", "T98 five-door hatch",
        "The same Polish booklet gives market/body geometry and market/engine performance in separate tables, not a CoC for each combination. F17 CR is selected; F13+ CR is a documented alternative.")
block(o,"opel_pl_2007","exact","Ogólna specyfikacja; five-door body, not sedan or estate",[
    ("length",4110,"mm"),("width",1709,"mm"),("height",1425,"mm"),("wheelbase",2606,"mm"),
    ("track_front",1484,"mm"),("track_rear",1460,"mm")],pdf=2)
block(o,"opel_pl_2007","qualified","Masy; five-door body column, no engine-by-engine mass table",[
    ("running_order_mass",1145,"kg","Masa własna z kierowcą"),("max_authorized_mass",1610,"kg","Dopuszczalna masa całkowita"),
    ("payload_stated",465,"kg","Ładowność"),("front_axle_limit",835,"kg"),("rear_axle_limit",820,"kg")],pdf=2,
    note="Running order includes driver under 70/156/EU; axle ratings must not be summed to GVW.")
block(o,"opel_pl_2007","exact","Silniki benzynowe; 1.6 Twinport ECOTEC manual column",[
    ("displacement",1598,"cm3"),("cylinders",4,"count"),("power",76,"kW"),("power_rpm",6000,"rpm"),
    ("peak_torque",147,"N*m"),("peak_torque_rpm",3600,"rpm"),("fuel_type","petrol","text"),
    ("transmission_gears",5,"count")],pdf=3)
block(o,"opel_pl_2007","qualified","Silniki benzynowe; 1.6 Twinport ECOTEC manual column",[
    ("speed_max",188,"km/h"),("acceleration_0_100",11.5,"s")],pdf=3,
    note="Published for the PL engine/gearbox column; test setup and individual body are not stated.")
block(o,"opel_pl_2007","qualified","Silniki benzynowe; 1.6 Twinport ECOTEC manual column",[
    ("fuel_urban",8.6,"L/100km"),("fuel_extra_urban",5.4,"L/100km"),("fuel_combined",6.6,"L/100km"),
    ("co2_combined",158,"g/km")],pdf=3,protocol="1999/100/EC; brochure labels 1999/100/EU")
block(o,"opel_pairing","qualified","Petrol engine survey; Z 16 XEP / F17 CR (F13+ CR is separate)",[
    ("drive","FWD","text"),("final_drive",3.74,"ratio")],note="OEM service table supports the selected gearbox, not a trim-specific Polish build record.")
block(o,"opel_ratios","qualified","F17/F17+ CR column, 1st to 5th and reverse",[
    ("forward_ratios",[3.727,2.136,1.414,1.121,0.89],"ratio"),("reverse_ratio_magnitude",3.308,"ratio")])
block(o,"opel_hr_f69","corroborated","CVH A.0499.00260.01; four-door Croatian sedan of same engine/gearbox",[
    ("tank_capacity",52,"L"),("tire_nominal","195/60 R15 H","text")],
    note="Different body and national market. Do not elevate to PL 5-door OEM requirement.")

source("mb_public_archive", "oem_archive", "Mercedes-Benz AG", "220 series S-Class Saloons, 1998–2002", "https://mercedes-benz-publicarchive.com/marsClassic/en/instance/ko/220-series-S-Class-Saloons-1998---2002.xhtml?oid=453360", None, "DE and Europe", "html")
source("mb_fedro_1mc638", "homologation", "Swiss Federal Roads Office", "TAS 1MC638, DE record, e1*70/156-97/27*0099", "https://opendata.astra.admin.ch/ivzod/4000-Typengenehmigungen_TAS/4100-json-Files/MV_1MC638.json", "1998-10-14; edition 2000-06-17", "CH, joint 220065/220165", "json", "73ae84060a5eb0cf150a4b11f9d6551c85df13ff948068a8a31a8c3b1dbdfd08")
source("mb_secondary_test", "secondary", "automobile-catalog.com", "1999 Europe Mercedes-Benz S 320 (aut. 5)", "https://www.automobile-catalog.com/performance/1999/1533725/mercedes-benz_s_320.html", None, "1999 Europe", "html")
source("mb_secondary_box", "secondary", "MercedesMan", "W220 Automatic transmission general description", "https://www.mercedesman.ru/en/S-Class/W220/transmission/automatic/obschee-opisanie-avtomaticheskoy-transmissii", None, "W220, period not individually identified", "html")
source("mb_secondary_specs", "secondary", "MercedesMan", "W220 Vehicle specifications and dimensions", "https://www.mercedesman.ru/en/S-Class/W220/main/manual/specifikacii-i-razmery-avtomobilya", None, "W220 multiyear, includes facelift variants", "html")
source("mb_boe", "government_record", "Boletín Oficial del Estado", "Orden EHA/3334/2010", "https://www.boe.es/boe/dias/2010/12/27/pdfs/BOE-A-2010-19848.pdf", "2010-12-27", "ES fiscal type table", "pdf", "60ad8001aedbe8000019aa57515d9dd924ef123536b904a9b7bed94836bfcbc3")

m = row("mercedes_s_class_1999","s320_w220_065_1999_de_m112_at5","DE",1999,"M112.944","722.618 / W5A330 automatic 5AT, RWD","W220.065 short 4-door saloon",
        "Official Swiss homologation includes .065 and .165 in one certificate; common 5AT running specifications are distinguished from joint mass/dimension intervals. Do not import W140, diesel, later facelift or long-body values.")
block(m,"mb_public_archive","exact","Opening timeline and early gasoline powertrain",[
    ("generation_public_intro","1998-09","ISO8601-precision"),
    ("generation_uk_europe_sales_start","1998-10-24","ISO8601-precision")],
    note="European generation launch, not a different 1999 model year or a 1999 worldwide launch.")
block(m,"mb_public_archive","qualified","AIRmatic, 5-speed automatic and wheels narrative",[
    ("chassis_system","AIRmatic/ADS; ESP and BAS standard for initial W220","text"),("tire_nominal","225/60 R16","text")])
block(m,"mb_fedro_1mc638","qualified","array index 0 (languageCode=de), common unless explicitly ranges",[
    ("drive","RWD","text","driveType (H)"),("fuel_type","petrol","text","chFuelType (B)"),("displacement",3199,"cm3","engineCapacity"),
    ("cylinders",6,"count","numberOfCylinders"),("power",165,"kW","maximumNetPower"),("power_rpm",5600,"rpm","engineSpeedMaximumNetPower"),
    ("peak_torque",315,"N*m","maximumTorque"),("peak_torque_rpm",3000,"rpm","engineSpeedMaximumTorque"),
    ("speed_max",240,"km/h","maximumSpeedAutomaticGearboxFrom"),("transmission_gears",5,"count","gearboxEmissions1.chGearboxType=a5"),
    ("final_drive",3.07,"ratio","gearboxEmissions1.chFinalDriveRatio '3,07'"),("width",1855,"mm","widthMinimum"),
    ("length_range",[5038,5158],"mm","lengthMinimum / lengthMaximum"),("height_range",[1444,1470],"mm","heightMinimum / heightMaximum"),
    ("wheelbase_range",[2965,3085],"mm","axleSpacingMinimum12 / axleSpacingMaximum12"),
    ("track_front_range",[1564,1578],"mm","axleTrackMinimum1 / axleTrackMaximum1"),
    ("track_rear_range",[1564,1578],"mm","axleTrackMinimum2 / axleTrackMaximum2"),
    ("running_order_mass_range",[1770,1800],"kg","chMassOfTheVehicleInRunningOrderMinimum/Maximum"),
    ("max_authorized_mass_range",[2300,2330],"kg","technicallyPermissibleMaximumLadenMassMinimum/Maximum"),
    ("front_axle_limit_range",[1045,1060],"kg","chTechnicallyPermMassFrontAxleMin/Max"),
    ("rear_axle_limit_range",[1310,1325],"kg","chTechnicallyPermMassRearAxleMin/Max"),
    ("brake_construction","front/rear discs, BAS/ABS per homologation","text","mainBrakeType"),
    ("steering","mechanical with hydraulic assist","text","steering"),
    ("tire_homologation","225/60 R16 98V","text","chTyreRims, first line; other rims listed")],
    note="Primary CH/EC common 1998–2000 certificate, not independent DE SWB individual CoC. Do not assume all minimums correlate.")
block(m,"mb_fedro_1mc638","qualified","array index 0, gearboxEmissions1, a5",[
    ("fuel_combined",11.5,"L/100km","primaryFuelConsumption"),("co2_combined",276,"g/km","primaryEmissionCo2")],
    protocol="e1*93/116*1712*00, 93/116/EC")
block(m,"mb_secondary_box","corroborated","Designation and published gear-ratio image, S320 petrol row",[
    ("transmission_code","722.618/W5A330","text")], note="Mirror-derived service narrative without exact OEM edition custody.")
block(m,"mb_secondary_test","corroborated","1999 Europe S 320 (aut.5) acceleration; stated factory 0–100, not their simulation",[
    ("acceleration_0_100",8.2,"s")], note="Corroboration only; period original exact 0–100 not located.")
block(m,"mb_secondary_specs","corroborated","Fuel tank variants and 93/116/EC petrol S320, multi-year source",[
    ("tank_capacity",88,"L","without ski bag"),("tank_capacity_ski_bag",78,"L","with ski bag")],
    note="Approximate by variant; no matching 1999 original to close tank gate.")

source("toyota_euro_iv", "oem_press", "Toyota (GB) PLC", "Revised Engines For Toyota Land Cruiser", "https://media.toyota.co.uk/revised-engines-for-toyota-land-cruiser/", "2006-12-22", "UK", "html")
source("toyota_intro", "oem_archive", "Toyota (GB) PLC", "Land Cruiser 120 launch and timeline", "https://media.toyota.co.uk/wp-content/uploads/sites/5/pdf/Land-Cruiser-timeline-to-2023.pdf", None, "UK", "pdf")
source("toyota_invincible", "oem_press", "Toyota (GB) PLC", "Land Cruiser Invincible: Toyota’s New Headline Act", "https://media.toyota.co.uk/land-cruiser-invincible-toyotas-new-headline-act/", "2007-10-22", "UK", "html")
source("toyota_ncf_ratio", "oem_service", "Toyota Motor Corporation", "NCF276E Major Technical Specifications, pp 250–256", "https://toyotamanuals.gitlab.io/PZ471-Z00W0-CA/htmlweb/ncf/ncf276e/m_05_0250.pdf", None, "Europe, GRJ120R-GKAEKW, not separate UK LC5 Euro IV edition", "pdf", "a417c5a136167fde77fa9f390f60cd3c8f874c70ee650a58e04c6b52ad4f491c")
source("toyota_ncf_box", "oem_service", "Toyota Motor Corporation", "NCF276E A750F New Features, pp 193–194", "https://toyotamanuals.gitlab.io/PZ471-Z00W0-CA/htmlweb/ncf/ncf276e/m_05_0193.pdf", None, "Europe, 1GR-FE 120 service gearbox", "pdf", "7117a9679f9a9d188b92adb69b8ea1ba95c271ffc4b6b064fdb2dee864b18274")
source("toyota_factsheet_older", "oem_brochure", "Toyota (GB) PLC", "Land Cruiser: 5 Door fact sheet, 382 Nm/305 g calibration", "https://xr793.com/wp-content/uploads/2022/12/2007-Toyota-Land-Cruiser-5-Door-Specs-UK.pdf", None, "UK, pre-revision figures; mirror filename is not a release date", "pdf")
source("toyota_2006_brochure", "oem_brochure", "Toyota (GB) PLC", "Toyota Land Cruiser 2006 GBNGV-085LC", "https://xr793.com/wp-content/uploads/2022/12/2006-Toyota-Land-Cruiser-UK.pdf", "2006", "UK before Euro IV retail launch", "pdf")

t=row("toyota_prado_120","prado120_lc5_2006_uk_1grfe_at5_h4","UK",2006,"1GR-FE","A750F 5AT permanent AWD/H4","GRJ120R LC5 5-door 8-seat",
    "2006 in the frozen ID is the Euro IV announcement, not 2006 UK retail; on sale 2007-01-01. Use that revision for engine/fuel and period NCF 5AT for separately labeled mechanical configuration.")
block(t,"toyota_euro_iv","exact","Land Cruiser performance data; Euro IV 4.0 VVT-i V6, 5A/T 5dr and LC5 eight-seat price row",[
    ("announcement_date","2006-12-22","ISO8601-precision"),("retail_effective_date","2007-01-01","ISO8601-precision"),
    ("power_din_ps",249,"PS"),("power_imperial_hp",246,"bhp"),("power_rpm",5200,"rpm"),
    ("peak_torque",380,"N*m"),("peak_torque_rpm",3800,"rpm"),("transmission_gears",5,"count"),("fuel_type","petrol","text")])
block(t,"toyota_euro_iv","exact","Land Cruiser performance data; 4.0 petrol five-door automatic column",[
    ("fuel_urban_uk_mpg",16.9,"mpg(UK)"),("fuel_extra_urban_uk_mpg",28.8,"mpg(UK)"),
    ("fuel_combined_uk_mpg",22.8,"mpg(UK)"),("co2_combined",291,"g/km")],
    protocol="manufacturer Euro IV comparative urban / extra-urban / combined rows; not a fuel map")
block(t,"toyota_euro_iv","derived","Fuel rows converted with 4.54609 L/imperial gallon and 1.609344 km/mile",[
    ("fuel_urban",16.71,"L/100km","16.9 mpg UK"),("fuel_extra_urban",9.81,"L/100km","28.8 mpg UK"),("fuel_combined",12.39,"L/100km","22.8 mpg UK"),
    ("power",183,"kW","249 DIN PS and 246 bhp, independently matched by NCF EEC rating")],
    note="1 PS=0.73549875 kW; 1 bhp≈0.74570 kW; rounded to practical precision.",protocol="as published; converted units only")
block(t,"toyota_ncf_ratio","qualified","Major Technical Specifications: Europe GRJ120R-GKAEKW five-door, 8 seats where footnoted; no KDJ diesel",[
    ("length",4850,"mm","tailgate spare, footnote 1"),("width",1875,"mm","over-fender, footnote 4"),
    ("wheelbase",2790,"mm"),("track_front",1575,"mm","265/65 R17, footnote 11"),("track_rear",1575,"mm","265/65 R17, footnote 11"),
    ("curb_mass_range",[1910,2080],"kg","total curb weight, 8-seat footnote 16"),
    ("max_authorized_mass",2850,"kg","gross vehicle weight total, footnotes 15/16"),
    ("front_at_published_gvw",1110,"kg","front GVW row, 8-seat footnote 16"),
    ("rear_at_published_gvw",1740,"kg","rear GVW row, 8-seat footnote 16"),
    ("running_clearance",207,"mm","minimum running ground clearance; load in this row unstated"),
    ("tank_capacity",87,"L"),("speed_max",180,"km/h","Max. Speed 180 (111.9); max cruising separately same"),
    ("displacement",3956,"cm3"),("cylinders",6,"count","1GR-FE V6 identity (engine section)"),
    ("compression_ratio",10,"ratio"),("power_rpm",5200,"rpm"),("power_ncf",183,"kW","EEC"),
    ("peak_torque",380,"N*m"),("peak_torque_rpm",3800,"rpm"),("final_drive",3.727,"ratio","differential gear ratio front/rear 3.727/3.727"),
    ("transfer_high",1,"ratio"),("transfer_low",2.566,"ratio"),("brake_construction","ventilated discs front and rear","text"),
    ("front_suspension","double wishbone","text"),("rear_suspension","4 link with lateral rod","text"),
    ("steering","hydraulically assisted rack and pinion","text"),("steering_overall_ratio",15.6,"ratio")],
    pdf=2,printed=251,note="OEM closest configuration with 183/380 ratings; publication does not mark UK LC5 Euro IV as a separate row. GVW axle component values are not individual legal axle limits.")
block(t,"toyota_ncf_box","qualified","New A750F 4WD specification, 1GR-FE application",[
    ("transmission_code","A750F","text"),("forward_ratios",[3.52,2.042,1.4,1,.716],"ratio"),("reverse_ratio_magnitude",3.224,"ratio")],
    pdf=1,printed=193,note="Internal gear ratios, not final or transfer. Do not use former A340F or diesel final.")
block(t,"toyota_factsheet_older","corroborated","Available engines; 4.0 VVT-i V6 Petrol Automatic, differing CO2/torque",[
    ("speed_max",180,"km/h"),("acceleration_0_100",9.1,"s"),("older_combined_mpg",22.2,"mpg(UK)"),
    ("older_co2_combined",305,"g/km"),("older_peak_torque",382,"N*m")],pdf=2,printed=2,
    note="Earlier calibration values retained only as context; not an exact Euro-IV 0–100 result.")
block(t,"toyota_factsheet_older","corroborated","Weight and dimensions; whole five-door sheet, not LC5 engine-specific",[
    ("five_door_sheet_kerb_max",2180,"kg"),("height",1905,"mm")],pdf=2,printed=2,
    note="2180 is not LC5 petrol curb and exactly coincides with another 8-seat diesel max in NCF; no correction of released body height from this cross-grade overview.")
block(t,"toyota_invincible","exact","LC5 replacement announcement",[
    ("grade_replacement_announced","2007-10-22","ISO8601-precision")],
    note="Official UK grade change; do not compress January revision and October replacement into one model launch.")

source("daewoo_nl_brochure", "oem_brochure", "Daewoo Motor Benelux B.V.", "Nexia brochure; four-door GL technical specifications, 32-page scan", "https://www.autoweek.nl/autobrochures/download/2813/", None, "NL, 1995–97 European release era", "pdf", "7d3f6ab04009431c6eb5e3f5a33f43e42c8a1c834691fd5cbc666f4f9a352a1a")
source("daewoo_nl_prices_1997", "oem_brochure", "Daewoo Motor Benelux B.V.", "Nexia Prijslijst, January 1997", "https://www.autoweek.nl/autobrochures/download/2810/", "1997-01", "NL", "pdf")
source("daewoo_g15mf_parts", "supplier_catalog", "Valeo Service", "Nexia Sedán 1.5 (19), fitment cross-check", "https://www.valeoservice.es/es/techassist/vehicle/P-4573", None, "European part fitment", "html")
source("daewoo_secondary_ratios", "secondary", "A. A. Revin, Za Rulyom", "Daewoo Nexia: construction, operation, maintenance and repair, 2004", "https://ru.djvu.online/file/moyDFgs2vJYLr", "2004", "Russian-market coverage; multiple generations/output configurations", "html")

d = row("daewoo_nexia","nexia_n100_1996_eu_g15mf_mt5","continental EU (NL anchor)",1996,"G15MF","5MT, FWD","N100/KLETN GL four-door 1.5 SOHC 55 kW",
    "Daewoo Motor Benelux brochure is direct importer primary for the representative Dutch EU GL four-door manual. Brochure scan does not print model year; period and engine-code fitment independently corroborate, not all G15MF variants.")
block(d,"daewoo_nl_brochure","qualified","Technische specificaties: 4-deurs GL, manual, and GL SOHC 1.5 engine column",[
    ("length",4482,"mm"),("width",1662,"mm"),("height",1393,"mm"),("wheelbase",2520,"mm"),
    ("track_front",1400,"mm"),("track_rear",1406,"mm"),("unladen_mass",990,"kg","leeggewicht zonder automaat, driver convention unstated"),
    ("max_authorized_mass",1530,"kg","max. toelaatbaar gewicht"),("tank_capacity",50,"L"),
    ("tire_nominal","175/70 R13","text"),("rim_nominal","5.5J x 13","text"),("turning_radius",4.9,"m"),
    ("fuel_type","petrol","text"),("displacement",1498,"cm3"),("cylinders",4,"count"),
    ("compression_ratio",8.6,"ratio"),("power",55,"kW"),("power_rpm",5400,"rpm"),
    ("peak_torque",123,"N*m"),("peak_torque_rpm",3200,"rpm"),
    ("speed_max",163,"km/h"),("acceleration_0_100",12.5,"s","without automatic"),
    ("drive","FWD","text"),("transmission_gears",5,"count"),
    ("front_suspension","independent MacPherson","text"),("rear_suspension","semi-independent coils","text"),
    ("brake_construction","ventilated front discs / rear drums","text"),("steering","assisted rack and pinion","text")],pdf=29,
    note="Importer-published nominal data, year not printed on scan. No engineering calibration is identified as a measurement.")
block(d,"daewoo_nl_brochure","qualified","Technische specificaties: GL without automatic",[
    ("fuel_90",5.3,"L/100km"),("fuel_120",6.5,"L/100km"),("fuel_urban",8.8,"L/100km")],pdf=29,
    protocol="period constant 90 km/h, constant 120 km/h and urban; not NEDC combined")
block(d,"daewoo_nl_prices_1997","qualified","Prijslijst, four-door GL manual (adjacent period confirmation)",[
    ("unladen_mass",990,"kg","kentekengewicht"),("tire_homologation","175/70 R13 T","text"),
    ("power",55,"kW")],pdf=2,note="Confirms the same NL marketed trim January 1997, not proof of 1996 homologation date.")
block(d,"daewoo_g15mf_parts","corroborated","Saloon 1.5 (19) fitment 1995-02 to 1997-08",[
    ("engine_code","G15MF","text")],note="Supplier first-party fitment, not original vehicle homologation.")
block(d,"daewoo_secondary_ratios","corroborated","Technical characteristics, transmission table G15MF column",[
    ("forward_ratios",[3.545,1.952,1.276,.892,.707],"ratio"),("reverse_ratio_magnitude",3.333,"ratio"),("final_drive",3.944,"ratio")],
    printed=9,note="Period-family repair publisher, not exact Dutch homologation. 4.176 printed beside A15MF is not used.")

for r in ROWS:
    hold(r,"full_engine_torque_map","N*m@rpm","No independently verified full engine mapping; rated anchors and models between points are distinct.")
    hold(r,"rolling_radius_loaded","m","Nominal wheel/tire size is not a loaded or rolling radius.")
    hold(r,"stopping_distance_100_0","m","No same-trim factory measured distance with test mass/tire/surface and protocol located.")
    hold(r,"laden_ground_clearance","mm","No explicit matching trim, load and measurement point source.")
for metric,unit,why in (("tank_capacity","L","No OEM exact PL 1.6 5-door tank reached; older G manual and HR sedan are not this configuration."),
                        ("tire_nominal","text","No exact PL 1.6 five-door wheel build record; different body and market held."),
                        ("curb_mass","kg","No driverless trim-specific value published. Do not substitute 1070 kg calculation as measured.")):
    hold(o,metric,unit,why)
for metric,unit,why in (("running_order_mass","kg","Swiss shared .065/.165 range is not a unique German short-body trim number."),
                        ("max_authorized_mass","kg","Joint shared range is not a unique German asset rating."),
                        ("acceleration_0_100","s","8.2 s secondary reference only; direct original exact official source not retrieved."),
                        ("forward_ratios","ratio","Exact 722.618 ratios unknown from a confirmed OEM table; generic 722.6 sets are not accepted."),
                        ("reverse_ratio_magnitude","ratio","S/W reverse programs differ; exact ratio not admitted from unidentified generic source."),
                        ("tank_capacity","L","88 L and 78 L are unverified by exact model-year equipment. Hold fuel maximum as original-measurement claim.")):
    hold(m,metric,unit,why)
for metric,unit,why in (("curb_mass","kg","Primary configuration range supports sensitivity only, 2050 kg is calibration."),
                        ("acceleration_0_100","s","Published 9.1 s older UK 5-door spec has 382 Nm/305g, not same Euro IV test."),
                        ("front_axle_limit","kg","Exact UK LC5 label unavailable. Swiss/EC Euro IV configuration separately publishes 1290 kg; NCF front allocation is not a legal limit."),
                        ("rear_axle_limit","kg","Exact UK LC5 label unavailable. Swiss/EC Euro IV configuration separately publishes 1800 kg; NCF rear allocation is not a legal limit."),
                        ("height","mm","Cross-grade 1905mm and grade/rail/suspension dependencies not unique exact Jan-07 LC5."),
                        ("tire_nominal","text","265/65R17 is configured in contemporary source footnotes; no exact Jan-07 LC5 tire specification located.")):
    hold(t,metric,unit,why)
for metric,unit,why in (("forward_ratios","ratio","Exact European primary 5MT gear set not located; repair-publisher cross-reference only."),
                        ("final_drive","ratio","Exact Dutch primary numerical differential absent; re-published 3.944 not exact OEM anchor."),
                        ("fuel_combined","L/100km","No comparable original combined cycle in selected brochure; never average 90/120/urban."),
                        ("front_axle_limit","kg","Manufacturer 1530 kg MAM does not supply axle limits."),
                        ("rear_axle_limit","kg","Manufacturer 1530 kg MAM does not supply axle limits.")):
    hold(d,metric,unit,why)

# Independent primary corroboration and negative trim controls.
FEDRO = "https://opendata.astra.admin.ch/ivzod/4000-Typengenehmigungen_TAS/4100-json-Files/"
source("opel_fedro_1oa824", "homologation", "Swiss Federal Roads Office", "TAS 1OA824, T98 Z16XEP m5, e1*70/156-98/14*0086",
       FEDRO+"MV_1OA824.json", "2002-12-02; edition 2003-11-19", "CH T98 three/five door, not PL 2007",
       "json", "99cb85acdba4365919c4167391ee71f3d6fa82d2b327babf97958ef7d7bf085d")
block(o,"opel_fedro_1oa824","qualified","DE TAS homologation Z16XEP m5 common CH hatch configuration; do not override Polish case",[
    ("speed_max",188,"km/h","maximumSpeedMechanicGearboxFrom"),
    ("final_drive",3.74,"ratio","gearboxEmissions1.chFinalDriveRatio"),
    ("tire_homologation","195/60 R15 88H","text","chTyreRims, among permitted alternatives"),
    ("running_order_mass_range",[1163,1205],"kg","chMassOfTheVehicleInRunningOrderMinimum/Maximum"),
    ("max_authorized_mass_range",[1630,1670],"kg","technicallyPermissibleMaximumLadenMassMinimum/Maximum"),
    ("front_axle_limit",855,"kg","chTechnicallyPermMassFrontAxleMin"),
    ("rear_axle_limit",820,"kg","chTechnicallyPermMassRearAxleMin")],
    note="Corresponding CH T98 3/5-door supports mechanical configuration. Its mass and types may differ from PL 2007 body-level reference.")

source("mb_nl_road_test","independent_test","AutoWeek Nederland","Mercedes-Benz S 320 (1999) Autotest, Evolutie van de mammoet",
       "https://www.autoweek.nl/autotests/artikel/mercedes-benz-s-320-1999/","2000-06-06","NL, 1999-model short sedan","html")
block(m,"mb_nl_road_test","qualified","Specificaties; 3199 V6 petrol, SWB 2965 mm, five-speed auto/rear drive",[
    ("independent_acceleration_0_100",8.8,"s","publication measured 8.8; 8.2 is quoted separately as factory claim")],
    note="Independent period first-party road test, not an OEM 8.2 s document. Actual test mass/surface/conditions not fully described.")
block(m,"mb_nl_road_test","corroborated","Specificaties; road-test car reference",[
    ("acceleration_0_100",8.2,"s","quoted fabrieksopgave, not direct OEM"),
    ("tank_capacity",88,"L","stated tank size, not measured capacity"),
    ("wheelbase",2965,"mm","stated dimension of short car"),
    ("length",5038,"mm","stated short body overall length"),
    ("height",1444,"mm","stated short body overall height"),
    ("unladen_mass",1770,"kg","Massa leeg, convention not described"),
    ("payload_stated",560,"kg","Laadvermogen")],
    note="Period benchmark metadata in NL road test, not exact DE legal rating or compatible mass basis for subtraction.")

source("toyota_fedro_1ta363","homologation","Swiss Federal Roads Office","TAS 1TA363, GRJ120?-GKAEKW 5-door, e6*70/156-2001/116*0089",
       FEDRO+"MV_1TA363.json","2006-10-05; edition 2011-01-17","CH/EC Euro IV configuration group; not specific UK LC5 kit",
       "json","841524fa2ca585b5f216b3cbf771fe9ae1582634b445a87cf0de1c405669563a")
source("toyota_fedro_1ta309","homologation","Swiss Federal Roads Office","TAS 1TA309, older GRJ120?-GKAEKW five-door, e6*70/156-2001/116*0089",
       FEDRO+"MV_1TA309.json","2004-09-13; certificate validity through 2006-12-31","CH/EC earlier emissions configuration",
       "json","541e88be4b89e6d89d674debe8c3d63e4b742c7c37db780828ad1af962d1202f")
block(t,"toyota_fedro_1ta363","qualified","DE TAS 1TA363, J12 GRJ120?-GKAEKW five-door 1GR-FE a5 and Euro level B04",[
    ("speed_max",180,"km/h","maximumSpeedAutomaticGearboxFrom"),
    ("power",183,"kW","maximumNetPower"),("power_rpm",5200,"rpm","engineSpeedMaximumNetPower"),
    ("peak_torque",380,"N*m","maximumTorque"),("peak_torque_rpm",3800,"rpm","engineSpeedMaximumTorque"),
    ("running_order_mass_range",[1945,2155],"kg","chMassOfTheVehicleInRunningOrderMinimum/Maximum"),
    ("max_authorized_mass",2850,"kg","technicallyPermissibleMaximumLadenMassMinimum"),
    ("front_axle_limit",1290,"kg","chTechnicallyPermMassFrontAxleMin"),
    ("rear_axle_limit",1800,"kg","chTechnicallyPermMassRearAxleMin"),
    ("tire_homologation","265/65 R17 110S/112S","text","chTyreRims, second option"),
    ("height_range",[1840,1905],"mm","heightMinimum/heightMaximum")],
    note="Identical Euro IV-family configuration; wide/narrow and grade options grouped. UK technical load label not identified. Actual axle rating is not NCF static axle GVW allocation.")
block(t,"toyota_fedro_1ta363","qualified","DE TAS 1TA363, gearboxEmissions1, a5; B04",[
    ("fuel_combined",12.4,"L/100km","primaryFuelConsumption"),
    ("co2_combined",291,"g/km","primaryEmissionCo2"),("final_drive",3.73,"ratio","chFinalDriveRatio rounded to 2 dp")],
    protocol="e6*2004/3*0371*02-04/07, exhaust approval e6*2003/76B*0403*02-04/07",
    note="Swiss rounded 3.73 corroborates 3.727 NCF; do not silently replace better precision.")
block(t,"toyota_fedro_1ta309","corroborated","DE TAS 1TA309, older pre-revision B03; not a UK Euro IV target",[
    ("speed_max",180,"km/h","maximumSpeedAutomaticGearboxFrom"),
    ("older_co2_combined",305,"g/km","gearboxEmissions1.primaryEmissionCo2")],
    protocol="e6*1999/100*0371*01-01; older CH approval value, not chosen for 2007 UK")
source("daewoo_fedro_wrong_engine","homologation","Swiss Federal Roads Office","TAS 1DA102, KLETN sedan A15MF 66kW (negative control)",
       FEDRO+"MV_1DA102.json","1996-06-06","CH A15MF DOHC 66kW, excluded",
       "json","6fa7159a3c7c029649b86efe9dcbdb33b729cee4031eb7c04b7d0678b004ed67")
# Keep the directly matched DOHC-homologation negative out of selected SOHC claims.

for row_data in ROWS:
    row_data["claims"].sort(key=lambda c: (c["metric"], c["status"], c["source_id"] or ""))

DISPOSITIONS=[
    {"model_key":"opel_astra_g","question":"76 vs 77 kW / 147 vs 150 Nm",
     "resolution":"PL G/T98 Classic II 76/147, not Astra H engine calibration; sedan masses and dimensions not interchangeable with the selected five-door."},
    {"model_key":"mercedes_s_class_1999","question":"1998 generation launch vs 1999 selected W220.065",
     "resolution":"September 1998 debut, 24 October 1998 European sales; a 1999 SWB example belongs to the original 165 kW M112.944 gasoline family, not 1999 CDI or 1999-US W140."},
    {"model_key":"toyota_prado_120","question":"193 versus 180 km/h, and 2006 vs 2007",
     "resolution":"Use 180 km/h as OEM same EU GRJ120R-GKAEKW 5AT published comparison, not proof of an electronic governor. Reject 193 km/h as an OEM claim: not found in matched NCF or Euro IV press; any simulation number is separate. UK year meanings: 22-Dec-2006 announcement, Jan-2007 retail Euro IV, and October-2007 LC5 replacement announcement. 183 kW is supported, not a conversion from a speed."},
    {"model_key":"daewoo_nexia","question":"Which G15MF and cycle",
     "resolution":"Select NL GL 4-door SOHC 55 kW only for continental EU model anchor; G15MF alone is not enough to infer 55 kW, body, market, published speed, tire, or combined consumption. Official Swiss KLETN sedan 1DA102 is A15MF 66 kW, not this selection."},
]

def main():
    print(json.dumps({"schema":"orom.lr129.primary-west-evidence/1","source_review_date":"2026-12-16",
                      "authority":"Evidence only; no production or real-world fit authorization.",
                      "sources":SOURCES,"rows":ROWS,"dispositions":DISPOSITIONS},
                     ensure_ascii=False,indent=2,sort_keys=True,allow_nan=False))


if __name__ == "__main__":
    main()
