"""Locally transcribed, source-located LR-129 Eastern vehicle evidence (data, not tuning)."""
from pathlib import Path
import json
import sys

OWNER="2fe6f01aeb0547c88a7c6fa5addbfb45d123aa56"
PIN={
 "integration-manifest.json":"239d16c2e1e03c890e0a5c39f6bcac40f32c679fe396004bdb7d1f1d021593c5",
 "runtime/chassis/chassis_catalog.gd":"fad2e30c558a4c5ba9c8f93bba2b97f21b463feeb156c097504b8db7db79644b",
 "runtime/powertrain/powertrain_specs.json":"9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f",
 "generated/manifest.json":"221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1",
}
N="lada_niva_4x4"; C="vaz_2107"; D="vaz_2110"; S="vaz_2106"
def source(title,url,author,year,market,cl,scope,note="",canon=None):
 return {"title":title,"url":url,"canonical_url":canon,"author":author,"publication_year":year,
         "market":market,"class":cl,"models":scope,"source_sha256":None,"access_note":note}
R={
 "niva19":source("LADA 4×4 owner's manual; 04 June 2019 edition; July 2019 imprint",
 "https://device.report/m/70ca35f7e28c48ea7c54dad72160fc23ee3d332f0a225aabec4510b7bb6019d5.pdf",
 "AO AVTOVAZ",2019,"RU","manufacturer_document",[N],
 "Full mirrored factory document read; imprint confirms exact edition and RUS designation. Host PDF path not assumed to be a digest.",
 "https://static.lada.ru/files/manuals/lada_4x4_re_04_06_2019.pdf"),
 "niva18":source("LADA 4×4 owner's manual; 30 May 2018 edition",
 "https://www.niva-faq.msk.ru/tehnika/obsch/lada_4x4_re_30_05_2018.pdf",
 "AO AVTOVAZ",2018,"RU","manufacturer_document",[N],"Factory manual mirror; earlier point-specific clearance protocol and figure 55."),
 "niva16":source("Original EAEU/Rosstandart type approval TC RU E-RU.MT02.00271.P2",
 "https://ruscoc.ru/ru/home/lada-2121-2131-sertifikat-tc-ru-e-ru-mt02-00271/TC%20RU%20E-RU.MT02.00271.P2-original.pdf",
 "SATR-FOND / Rosstandart; applicant AVTOVAZ",2016,"RU","original_regulatory_document",[N],
 "Signed original scanned; issue 25 July 2016 to expiry 31 October 2018. Applies to 212140 column when not a common engine row."),
 "niva19reg":source("EAEU type approval TC RU E-RU.MT02.00271.R9 (public catalogue transcription)",
 "https://bazaotts.ru/otts/ts-ru-e-ru-mt02-00271-r9","SATR-FOND; applicant AVTOVAZ",2019,"RU",
 "regulatory_index",[N],"December 2019 index only; another destination also listed, no authorization to sign in, buy, or infer unretrieved annex numerics."),
 "classic10idx":source("Index to AVTOVAZ manual; 24 June 2010 edition, September imprint",
 "https://cardir.ru/istochnik/270/","OAO AVTOVAZ; data transcribed by CarDir",2010,"RU",
 "manufacturer_index",[C],"Original URL unavailable during audit; numerics are page-addressable index entries, not directly consulted factory pages.",
 "http://lada.vaz.ru/files/exp_manual/re_lada_2105_24-06-10.pdf"),
 "classic07":source("LADA 2105/2107 owner's manual (17 October 2007; earlier 21074-20 row)",
 "https://expertvaz.ru/wp-content/uploads/lib/VAZ_2105.pdf","OAO AVTOVAZ",2007,"RU",
 "manufacturer_document",[C],"Earlier released variant, not an alternate source of exact -30 tuning."),
 "classic10parts":source("LADA 2107 parts catalog (2010); factory applicability table",
 "https://ru.scribd.com/document/1000240803/%D0%9A%D0%B0%D1%82%D0%B0%D0%BB%D0%BE%D0%B3-%D0%B4%D0%B5%D1%82%D0%B0%D0%BB%D0%B5%D0%B9-LADA-2107-2010",
 "OAO AVTOVAZ",2010,"RU","manufacturer_document",[C],"Indexed factory document reproduction, exact model/engine row; parts list is not a performance specification."),
 "classic11reg":source("Type-approval ROSS RU.MT02.E05553.P1 (catalogue transcription)",
 "https://hpt.su/documents/otts/%D1%80%D0%BE%D1%81%D1%81-ru.%D0%BC%D1%8202.%D0%B505553.%D0%BF1.html",
 "SATR-FOND; applicant AVTOVAZ",2011,"RU","regulatory_index",[C],
 "Family 210740/21067, 2011 entry; full annex not read. Do not promote to -30-specific chassis hardware."),
 "classiclate":source("VAZ-2107 family specifications table, 21074/-20, digital service handbook",
 "https://www.vazbook.ru/07/2107/main/service/tehnicheskie-harakteristiki-vaz-2107",
 "VazBook publishing service",None,"RU","secondary_reference",[C],
 "Earlier 21074/21074-20 material with 5MT figures; not proof of 2010 engine suffix, final drive or specific fitment."),
 "classicother":source("Trim-index example -30-013 quoted with 21067-10, not -20",
 "https://www.drom.ru/catalog/lada/2107/68963/","Drom catalogue",None,"RU","secondary_reference",
 [C],"Conflicting suffix mapping; preserve as counterexample and never equate option suffix automatically."),
 "album98":source("Illustrated album LADA 110/111/112, original Russian edition actually dated 1998",
 "https://www.ladaklub.com/manualy/obrazova101112/VAZ2110_2111_2112.pdf",
 "AO AVTOVAZ, Tolyatti",1998,"RU","manufacturer_document",[D],
 "Visible original imprint is 1998; third-party conversion's claimed 2001 date is not adopted. Exact model code, earlier year."),
 "service99":source("Workshop manual by Ignatov et al.; VAZ-2110, 2111 and 2112",
 "https://djvu.online/file/9CZSZj0SzK67H","Ignatov et al.; archive OCR of printed manual",1999,"RU",
 "period_technical_reference",[D],"Original printed comparison, including explicit 21103 column. Not a verified 2004 regulatory homologation."),
 "zr04":source("Za Rulem, March 2004, Desyatyi Val; exact 21103 on test, manufacturer data table",
 "https://www.zr.ru/archive/zr/2004/03/diesiatyi-val","A. Budkin and V. Kryuchkov / Za Rulem",2004,"RU",
 "contemporary_press_quoted_manufacturer",[D],"Cross-check period specification; OCR is uneven so ambiguous figures are not asserted as measured."),
 "vazbook2110":source("Factory-attributed VAZ-2110 service technical tables, 2112 vs 21124",
 "https://www.vazbook.ru/10/2110/main/service/tehnicheskie-harakteristiki-avtomobiley-po-dannym-izgotovitelya",
 "VazBook publishing service",None,"RU","secondary_reference",[D],
 "Table headings include both engine revisions; 21124 is not a replacement for 2112. Transcribed scope and measurement load not pinned."),
 "niiat85":source("NIИAT Short Automotive Handbook, tenth edition 1985",
 "https://djvu.online/file/E7JLHe1SqQfoa","RSFSR Ministry of Motor Transport / NIИAT; A. Ponizovkin (ed.)",
 1985,"USSR","government_historical_reference",[S],
 "Preface explicitly says manufacturer material as of 1982; printed p28–29. Good period reference but not a 1985-specific VIN/variant homologation."),
 "classic6manual":source("VAZ-2106/21061/21063 repair manual scan, section I",
 "https://djvu.online/file/hIkezOpUWFBAj","VAZ repair manual published scan; imprint/year not established in audit",
 None,"USSR","period_technical_reference",[S],
 "Section I row, continuation and footnotes; mixed variants and GOST/DIN separate. No guess of publication year."),
 "classic6later":source("VAZ-2106 owner technical table, date/variant not established",
 "https://autoinstruction.ru/AvtoVAZ/Zhiguli/2106/owner/manual/195894","AutoInstruction source transcription",
 None,"RU","secondary_reference",[S],
 "Useful for family alternatives only: late RON92, alternative axles/wheels, and fifth-gear cycle not applicable to exact 4MT."),
 "fia6":source("FIA historic homologation No. 1680, VAZ 21011/2106 Group 2",
 "https://historicdb.fia.com/sites/default/files/car_attachment/1600927801/homologation_form_number_1680_group_2.pdf",
 "FIA / Swedish ASN",1976,"SE","competition_homologation",[S],
 "Consultation-only competition homologation (1976–1982). Geometry corroboration only where actually identified, not 1985 USSR road authority."),
}
T={
 N:("niva_21214_2019_ru_mt5_h4",2019,"RU","21214 / 212140 standard metal-bumper three-door, 1690 cm³ MPI, 5MT, permanent 4WD high range"),
 C:("vaz21074_30_2010_ru_21067_20_mt5",2010,"RU","21074-30 sedan, exact parts catalogue engine 21067-20, 1568 cm³ MPI, RWD 5MT"),
 D:("vaz21103_2004_ru_2112_mt5",2004,"RU","21103 four-door sedan, exact 2112 1499 cm³ 16-valve MPI, FWD 5MT; not 1.6 21124/21104"),
 S:("vaz2106_1985_su_2106_mt4",1985,"USSR","Circa-1985 standard USSR-market 2106 1568 cm³ carbureted 4MT; not 21061/63/65"),
}
measurements={}
def add(m,key,src,page,scope,value,unit,kind,condition):
 measurements.setdefault(m,{}).setdefault(key,[]).append({"source":src,"locator":page,"applicability":scope,
  "value":value,"unit":unit,"condition_kind":kind,"condition":condition})
def gap(m,key,unit,kind,reason):
 add(m,key,None,None,"unknown",None,unit,kind,reason)
def n(key,num,unit,kind,note,p):
 add(N,key,"niva19",p,"exact_trim_year",num,unit,kind,note)
n("empty_mass",1210,"kg","driverless_empty_vehicle","Standard short 3-door; separate from in-running approval mass.","printed p71 / PDF 73")
n("rated_gross_mass",1610,"kg","rated_gross_vehicle","Standard short 3-door RMM; this is not test mass for unspecified dynamics.","printed p71 / PDF 73")
n("laden_clearance",200,"mm","laden_minimum_clearance","At 1,610 kg RMM on 185/75R16 with static radius 315 mm; no specific obstacle or ground collision box.","printed p71 / PDF 73")
n("static_laden_tire_radius",315,"mm","laden_static_tire_radius","185/75R16 tire at RMM; not dynamic/effective rolling radius.","printed p71 / PDF 73")
n("factory_tire","185/75R16 93T","fitment","manufacturer_fitment","All manual variants, ET 58/40 and 5J/5.5J/6J as table; 0.21/0.19 MPa front/rear.","printed p56 Table 2 / PDF 58")
n("turn_radius",5.5,"m","outside_front_tread_center","Smallest outer-front wheel-track axis radius; not curb-to-curb diameter.","printed p71 / PDF 73")
n("engine_power",61,"kW","net_rated_power","GOST 14846 net at 5000 rpm; not wheel power or full torque map.","printed p76 / PDF 78")
n("engine_power_rpm",5000,"rpm","net_rated_power_speed","GOST 14846 net rated-power crank speed.","printed p76 / PDF 78")
n("idle_range",[800,880],"rpm","idle_crank_speed_range","840 ± 40 rpm published minimum engine speed; not simulator stall/limiter.","printed p76 / PDF 78")
n("top_speed",142,"km/h","manufacturer_special_method_speed","3-door 21214, OEM special procedure; exact payload, wind and test surface not printed.","printed p76 / PDF 78")
n("zero_to_100",17,"s","manufacturer_special_method_0_100","3-door 21214, OEM special procedure, not fully reproducible from manual.","printed p76 / PDF 78")
n("fuel_combined",9.9,"L/100km","regulatory_lab_combined","EEC 93/116 and 99/100 on rollers, comparison only; not field consumption or hard fuel-sim target.","printed p76 / PDF 78")
n("fuel_type","Unleaded RON 95","fuel","manufacturer_fuel_grade","Exact owner manual Fuel section; no ethanol or regional cost inference.","printed p82 / PDF 84")
n("fuel_tank",42,"L","nominal_fill_with_reserve","3-door includes reserve; bracketed 65 L is 5-door only.","printed p78 / PDF 80")
n("drive_topology","permanent 4WD, 5MT, selectable high/low, center differential lock","architecture","gearbox_transfer_topology","Distinct stage high case only; labels and gear pattern but not a gear ratio table.","printed pp32–33 / PDF 34–35")
for k,v,unit,kind,detail in [
 ("engine_torque",129,"Nm","net_peak_torque","UNECE R85 engine declaration, peak at 4000 rpm"),
 ("engine_torque_rpm",4000,"rpm","net_peak_torque_speed","UNECE R85 engine declaration"),
 ("running_order_mass",1285,"kg","approval_running_order_mass","1,285 running order is not 1,210 driverless empty; 75 kg difference"),
 ("front_axle_cap",800,"kg","individual_axle_cap","Front cap, never add to rear cap as actual loaded mass"),
 ("rear_axle_cap",870,"kg","individual_axle_cap","Rear cap, never add to front cap as actual loaded mass"),
 ("gear_ratios",[3.667,2.100,1.361,1.000,.818],"ratio","manual_forward_gears","Original five individual mechanical ratios"),
 ("reverse_ratio",3.526,"ratio","manual_reverse_ratio","Reverse only"),
 ("final_drive",3.910,"ratio","axle_final_drive","Axle final reduction; exclude transfer"),
 ("transfer_high",1.2,"ratio","high_transfer_reduction","Separate transfer reduction, not 1.0 direct"),
 ("transfer_low",2.135,"ratio","low_transfer_reduction","Different range, not exposed by released high-only profile"),
 ("wheelbase",2200,"mm","wheelbase","Short 212140 only; 213100 has 2700 mm"),
 ("track_range",[[1440,1476],[1420,1456]],"mm","approval_axle_track_range","Front/rear approval range changes with wheel fitment"),
 ("chassis_brakes","front independent wishbones, rear live axle; hydro dual circuit, vacuum assist, front discs/rear drums","architecture","chassis_brake_topology","No related deceleration curve or brake torque supplied"),
]:
 add(N,k,"niva16","Annex 1, PDF pp3–4","adjacent_same_model",v,unit,kind,detail+"; signed P2 expired 2018, unverified under exact 2019 R7/R8/R9.")
add(N,"body_envelope","niva18","printed p72 Fig.55 / PDF p74","adjacent_same_model",
 [3740,1680,1640],"mm","length_width_height","Standard metal-bumper short car, not Urban/Bronto/2131. Mirror is May 2018 release; figures and orientation are reference provenance, not measured new vehicle.")
add(N,"overhangs","niva18","printed p72 Fig.55 / PDF p74","adjacent_same_model",
 [705,835],"mm","front_rear_overhang","Standard short three-door only; newer manual preserves Figure 55 heading, independent numerical image not recaptured.")
add(N,"track_nominal","niva18","printed p72 Fig.55 / PDF p74","adjacent_same_model",
 [1440,1420],"mm","nominal_front_rear_track","Measurement depends on wheel; standard track only.")
add(N,"older_clearance_points","niva18","printed p71 / PDF p73","adjacent_same_model",
 {"front_crossmember":221,"rear_axle_beam":213},"mm","laden_named_clearance_points","2018 May basis at 314 mm static radius, not later 200 mm minimum.")
add(N,"late_brake_abs","niva19reg","December 2019 R9, public working-brake entry","same_year_approval_index",
 "Dual hydraulic diagonal split, servo, ABS, front discs/rear drums", "architecture","chassis_brake_topology",
 "Same calendar year late filing index, too narrow to generalize to every 2019 build. No annex performance math.")
gap(N,"curb_clearance","mm","curb_named_clearance_points","No exact unladen measurement in official 2019 owner source.")
gap(N,"effective_rolling_radius","mm","effective_rolling_tire_radius","315 mm is STATIC laden, not dynamic rolling radius; no approved effective number.")
R["2110catalog04"]=source("Drom period catalogue, VAZ-21103/2112 through September 2004",
 "https://www.drom.ru/catalog/lada/2110/201269/","Drom catalogue",None,"RU","secondary_reference",[D],
 "Dates/engine reported for matching 2004 body family; track and fitment secondary only, no vehicle-specific approval plate.")
R["classicengspec"]=source("Later manufacturer-family technical comparison; 2107 model archive",
 "https://www.ladaonline.ru/catalog/index.php?ELEMENT_ID=12587&SECTION_ID=358","LADAONLINE",None,
 "RU","secondary_reference",[C],"Broad family geometry only; hood/catalyst/height conventions not specific to 2010 -30.")
R["classic06geometry"]=source("Period technical album for VAZ-2103/06",
 "https://s1.avtoclassika.com/uploads/docs/car/26/docs/album-vaz-2103-06-doc.pdf",
 "Technical album presented in LR127; primary imprint not recovered in LR129",None,"USSR","unverified_reference",[S],
 "Geometry lead only, prior release citation; unreachable during this audit. Do not call exact 1985 factory proof.")

# Classic -30, do not substitute carb 21074/-20 or Drom -10 for parts-catalogue -20.
for k,v,unit,kind,detail,p in [
 ("running_order_mass",1060,"kg","manual_curb_convention_unstated","Family 2105/2107 curb from table, exact conditions not translated by index","55"),
 ("rated_gross_mass",1460,"kg","rated_gross_vehicle","Family 2105/2107 RMM, not older carb 1430","55"),
 ("factory_tire","175/70R13","fitment","manufacturer_clearance_fitment","Used for full-load clearance measurement, not all factory fitments","55"),
 ("laden_clearance_points",{"front_crossmember":159,"oil_pan":164,"auxiliary_muffler":120,"catalyst":90,"rear_beam":154},"mm","laden_named_clearance_points","RMM on 175/70R13; do not collapse 90 mm catalyst into whole parked hull offset","55"),
 ("engine_power",54.8,"kW","net_rated_power","21067-20 exact engine column, not 21067 without suffix 52.5; peak RPM missing in index","58"),
 ("top_speed",150,"km/h","manufacturer_specified_speed","Explicit 21074-30 passenger sedan row among exact group; procedure/payload not available","59"),
 ("fuel_tank",39,"L","nominal_fill_family_value","Parenthetical 42 retained as family option in manual; distinguish published 39 L reference from actual fill","60"),
]:
 add(C,k,"classic10idx","indexed printed p"+p,"same_year_indexed",v,unit,kind,detail)
add(C,"engine_id","classic10parts","applicability table, 21074-30 standard row","exact_trim_year",
 "VAZ-21067-20, 1568 cm³ MPI Euro-3","identity","released_engine_identity","Exact factory configuration table; 21074 carb, -20 engine 21067, and 210740 certifications separate.")
add(C,"alternative_engine_code","classicother","21074-30-013 example, engine field","conflicting_variant",
 "VAZ-21067-10","identity","different_trim_conflict","Secondary catalogue not sufficient to replace factory parts mapping for released -30/-20 engine combination.")
for k,v,unit,kind,detail in [
 ("body_envelope",[4145,1620,1435],"mm","length_width_height","Classic shape. Height varies by publication and loaded condition; 1,435 stage hull and 1,446 art are not proven exact factory."),
 ("wheelbase",2424,"mm","wheelbase","Classic 2107/21074 shell, not separate trim homologation"),
 ("track_nominal",[1365,1321],"mm","nominal_front_rear_track","Classic 2107/21074 shell track; exact 2010 rim convention unknown"),
]:
 add(C,k,"classicengspec","general geometry table","family_secondary",v,unit,kind,detail)
for k,v,unit,kind,detail in [
 ("gear_ratios",[3.67,2.10,1.36,1.0,.82],"ratio","manual_forward_gears","Earlier Classic five-speed family values, not exact 2010 suffix approval"),
 ("reverse_ratio",3.53,"ratio","manual_reverse_ratio","Rounded service family table"),
 ("final_drive",[3.9,4.1],"ratio","available_final_drive_options","Period/model-family optional axle pairs; no exact 2010 -30 proof for one"),
]:
 add(C,k,"classiclate","Transmission comparison table","family_secondary",v,unit,kind,detail)
add(C,"related_variant_zero_to_100","classic07","printed p63, 21074-20 row","related_wrong_trim",16,"s","manufacturer_0_100_other_trim",
 "Actual result for -20/21067 only, not exact -30/21067-20.")
add(C,"chassis_brakes","classic11reg","2011 210740, suspension and working-brake entries","family_approval_index",
 "Front independent wishbones, rear live axle; hydraulic front disc/rear drum with servo, axle-split and mechanical rear parking brake",
 "architecture","chassis_brake_topology","Family chassis description only; no 2010 -30-specific brake stopping metric.")
for k,unit,kind,detail in [
 ("engine_power_rpm","rpm","net_rated_power_speed","Factory 2010 page indexed power but not exact -20 crank speed read."),
 ("engine_torque","Nm","net_peak_torque","116 Nm is common 21067/21067-10 family value; exact 21067-20 source not directly read."),
 ("engine_torque_rpm","rpm","net_peak_torque_speed","3750 rpm from adjacent 21067-10 type should not be treated as exact -20."),
 ("zero_to_100","s","manufacturer_0_100","Factory 16 s references earlier -20; exact 2010 -30 no fully sourced run."),
 ("fuel_combined","L/100km","regulatory_lab_combined","2010 manual index 8.5 is the 2104 engine row, not this trim. No exact comparable consumption."),
 ("fuel_type","fuel","manufacturer_fuel_grade","Indexed original p60 exact under -20 not read for octane."),
 ("curb_clearance","mm","curb_named_clearance_points","Point-specific measurements are with RMM; no exact empty result."),
 ("static_laden_tire_radius","mm","laden_static_tire_radius","175/70R13 does not itself state the loaded deflection."),
 ("effective_rolling_radius","mm","effective_rolling_tire_radius","Healthy native .281m is a simulation assumption, not published rolling radius."),
 ("front_axle_cap","kg","individual_axle_cap","Exact 2010 RMM does not determine axle cap."),
 ("rear_axle_cap","kg","individual_axle_cap","Exact 2010 RMM does not determine axle cap."),
]:
 gap(C,k,unit,kind,detail)

# VAZ-21103. Keep original 1998 technical album, contemporary 2004 reportage,
# publication's own loading conditions, and later catalogue separate.
for k,v,unit,kind,detail in [
 ("body_envelope",[4265,1680,1420],"mm","length_width_height","Actual factory album shared sedan drawing; 2004 period press repeats the envelope."),
 ("wheelbase",2492,"mm","wheelbase","Factory 1998 exact model, older homologation year; no contradicting exact 2004 WB."),
 ("track_nominal",[1400,1370],"mm","nominal_front_rear_track","Direct earlier factory 21103 album. Different 2004 fitment/caliper protocol not ruled out."),
 ("running_order_mass",1035,"kg","manual_curb_convention_unstated","1998 21103 dedicated column; 2004 period press quotes 1050, convention and options unresolved."),
 ("payload",475,"kg","published_useful_mass","Shared useful mass row; can illustrate 1035+475=1510 but not homologation axle/full caps."),
 ("engine_id","VAZ-2112 1.5 16V","identity","released_engine_identity","21103 uses engine model 2112; this is not the VAZ-2112 hatchback."),
 ("top_speed",185,"km/h","manufacturer_specified_speed","Factory dedicated 21103 column; exact payload and conditions not specified for this row."),
 ("zero_to_100",12.5,"s","full_mass_shifted_0_100","Factory full-mass transmission-shift protocol, not a curb stop-watch standard."),
]:
 add(D,k,"album98","PDF p3, 21103 column and common sedan geometry table","adjacent_same_model",v,unit,kind,detail)
for k,v,u,knd,det in [
 ("static_laden_tire_radius",265,"mm","laden_static_tire_radius","Reference radius for geometry drawings at RMM, not effective dynamic rolling"),
 ("braking_service_limit",38,"m","loaded_dry_service_braking_from_80","Full permissible mass, smooth dry level asphalt, service brake limit from 80."),
 ("braking_reserve_limit",85,"m","loaded_dry_reserve_braking_from_80","Separate single-circuit reserve test, not normal stopping distance."),
 ("engine_power",68,"kW","net_rated_power","Exact 2112 engine early GOST 14846 net at 5600."),
 ("engine_power_rpm",5600,"rpm","net_rated_power_speed","Exact 2112 engine early GOST."),
 ("engine_torque",128.3,"Nm","net_peak_torque","Early 2112 GOST 14846 at 3700–3900 range."),
 ("engine_torque_rpm",[3700,3900],"rpm","net_peak_torque_speed_band","3800 native is calibration midpoint, not exact published peak."),
 ("gear_ratios",[3.636,1.95,1.357,.941,.784],"ratio","manual_forward_gears","FWD two-shaft 5MT, shared family application."),
 ("reverse_ratio",3.5,"ratio","manual_reverse_ratio","Five-forward manual family."),
 ("final_drive",[3.706,3.937],"ratio","available_final_drive_options","Manual lists both; actual 2004 exact gearbox not shown."),
 ("chassis_brakes","MacPherson front, twist beam rear; ventilated disc on 16V front, rear drum, diagonally-split hydraulic, servo",
  "architecture","chassis_brake_topology","Architecture combines period article p118 and 1999 Ch1; precise ABS/load-specific brake torque not shown."),
]:
 add(D,k,"service99","section I pp9–11, VAZ-21103 column; braking section for circuit", "adjacent_same_model",v,u,knd,det)
for k,v,u,knd,det in [
 ("body_envelope",[4265,1680,1420],"mm","length_width_height","Exact 2004 comparison quotes manufacturer table; no track."),
 ("running_order_mass",1050,"kg","manual_curb_convention_unstated","2004 table curb reference; option and fuel convention unresolved."),
 ("engine_power",67,"kW","press_rounded_manufacturer_power","Printed rounded 67 kW at 5600; standard not stated."),
 ("engine_power_rpm",5600,"rpm","net_rated_power_speed","Period table engine speed, test not a new torque map."),
 ("engine_torque",127.5,"Nm","press_quoted_manufacturer_torque","Rounded press table and later workshop agree near 127.5; specification standard underdetermined."),
 ("engine_torque_rpm",3700,"rpm","net_peak_torque_speed","Exact period article's quoted peak speed; standard not stated."),
 ("top_speed",185,"km/h","manufacturer_specified_speed","Factory data reproduced by magazine for test comparison, not necessarily magazine measurement."),
 ("factory_tire","185/60R14","fitment","period_reported_tire","2004 comparison tyre fitment only; not sole approved size."),
]:
 add(D,k,"zr04","March 2004 pp118–122; quoted manufacturer data p118","same_year_secondary",v,u,knd,det)
add(D,"track_nominal","2110catalog04","September 1997–September 2004 21103/2112, dimensions","same_model_secondary",
 [1410,1380],"mm","nominal_front_rear_track","Supports existing stage choice as secondary, but conflicts with original 1998 producer; no third-party geometry surface edit authorized/supported.")
add(D,"factory_tire","2110catalog04","same period trim rows, chassis & tyres","same_model_secondary",
 "175/65R14","fitment","catalogue_tire_fitment","Period model-catalogue fitment, not measured 185/60R14 press car.")
add(D,"laden_clearance_points","vazbook2110","body/road clearance table, 2112 sedan engine column","family_secondary",
 {"oil_pan":165,"muffler":140,"catalyst":130},"mm","named_clearance_unknown_load","Different measuring points; curated secondary table does not make them one underbody minimum. Read shadow note page before selecting.")
add(D,"fuel_combined","vazbook2110","engine 2112 table, mixed cycle","family_secondary",7.4,"L/100km","regulatory_lab_combined",
 "Family mixed-cycle reference, not exact 2004 homologation or field result.")
add(D,"fuel_tank","service99","appendix 4, fill capacities","adjacent_same_model",43,"L","nominal_fill_family_value",
 "Early sedan family value; no separately measured exact 2004 tank on test.")
add(D,"fuel_type","service99","appendix 4 fuel footnote","adjacent_same_model","Unleaded RON 95","fuel","manufacturer_fuel_grade",
 "Applicable to early injection model with catalyst; not for carb models.")
for k,u,knd,det in [
 ("rated_gross_mass","kg","rated_gross_vehicle","An arithmetic total from the older album is not a matching 2004 plate value."),
 ("front_axle_cap","kg","individual_axle_cap","No exact trim/year road homologation plate found."),
 ("rear_axle_cap","kg","individual_axle_cap","No exact trim/year road homologation plate found."),
 ("curb_clearance","mm","curb_named_clearance_points","No exact 2004 point-specific unloaded table established."),
 ("effective_rolling_radius","mm","effective_rolling_tire_radius","265 mm earlier static loaded value is not a dynamic wheel-radius substitution."),
]:
 gap(D,k,u,knd,det)

# Soviet 2106: historical construction and year/standards are separate facts.
for k,v,u,knd,detail,p in [
 ("body_envelope",[4166,1611,1440],"mm","length_width_height","2106 row shares width with adjacent 2103; historical family geometry","printed p24 Table 8"),
 ("wheelbase",2424,"mm","wheelbase","Definition common to 2103/2106 in body table; period reference", "printed p24 Table 8"),
 ("track_nominal",[1365,1321],"mm","nominal_front_rear_track","Common body family table, not evidence of exact rim on a 1985 car", "printed p24 Table 8"),
 ("empty_mass",1045,"kg","historical_own_vehicle_mass","Soviet own mass, not modern EU running-order convention; actual 560 front +485 rear", "printed p28"),
 ("empty_axles",[560,485],"kg","historical_empty_axle_distribution","Published axle distribution at own mass; not permitted maxima", "printed p28"),
 ("rated_gross_mass",1445,"kg","historical_full_vehicle_mass","Published full mass for one standard setup, with 662/783 axle distribution", "printed p28"),
 ("gross_axles",[662,783],"kg","historical_laden_axle_distribution","Published distribution at full 1445 kg; not separate axle caps", "printed p28"),
 ("engine_power",58.8,"kW","historical_unspecified_rating","80 PS / 58.8 kW at 5400; book does not name net/gross standard here","printed p28"),
 ("engine_power_rpm",5400,"rpm","historical_published_crank_speed","VAZ-2106 engine 1.57 nominal rpm; standard not identified","printed p28"),
 ("engine_torque",121.6,"Nm","historical_unspecified_rating","12.4 kgf*m / 121.6 Nm, at 3000; not combine with GOST power","printed p28"),
 ("engine_torque_rpm",3000,"rpm","historical_published_crank_speed","Period engine row; do not copy the 2103's 3400 rpm value","printed p28"),
 ("gear_ratios",[3.24,1.98,1.29,1.0],"ratio","manual_forward_gears","Standard 2106 longitudinal 4MT; bracketed repair alternative separate","printed p28"),
 ("reverse_ratio",3.34,"ratio","manual_reverse_ratio","Standard 4MT pairing","printed p28"),
 ("final_drive",4.1,"ratio","axle_final_drive","Standard historical 4MT pairing, not exact 1985 factory plate; release picks 3.9.","printed p28"),
 ("top_speed",154,"km/h","historical_two_occupant_speed","General handbook method pp23–24 uses driver+one passenger for maximum speed; no exact surface.","printed pp23, 28"),
 ("zero_to_100",16,"s","historical_two_occupant_0_100","General handbook protocol driver and one passenger; no same-grade basis for modern simulation targets.","printed pp23, 28"),
 ("braking_service_limit",38,"m","historical_loaded_braking_from_80","General handbook pp23–24 loaded braking distance; p28 80 km/h, does not establish modern pavement/ABS procedure.","printed pp23, 28"),
 ("fuel_steady_at_80",8.5,"L/100km","historic_steady_80","Control consumption at constant 80 km/h, not EU mixed-cycle and not city traffic.","printed p28"),
 ("fuel_tank",39,"L","nominal_fill_family_value","Period published tank, not measured fill.","printed p29"),
 ("fuel_type","AI-93 petrol","fuel","historical_on_market_grade","Soviet AI-93, not later RON92 instruction or current regional availability.","printed p29"),
 ("factory_tire","165SR13","fitment","historical_manufacturer_fitment","Historical radial designation; do not assume aspect ratio of every fitment.","printed p28"),
]:
 add(S,k,"niiat85",p,"period_same_model_earlier_factory_data",v,u,knd,detail)
for k,v,u,knd,detail in [
 ("empty_mass",1035,"kg","manual_curb_convention_unstated","Later section jointly covers standard/variants; not same convention as 1045 historical own mass."),
 ("engine_power",55.5,"kW","net_rated_power","GOST 14846-81 for 2106 at 5400; lower number than unspecified NIИAT value."),
 ("power_din",56.6,"kW","din_power","DIN 70020 at 5400, separate power standard."),
 ("engine_torque",116,"Nm","net_peak_torque","GOST 14846-81 at 3000 per specific engine footnote."),
 ("torque_din",118,"Nm","din_torque","DIN 70020 at 3000 per specific engine footnote. Do not pair DIN torque and GOST power as a factory curve."),
 ("engine_torque_rpm",3000,"rpm","net_peak_torque_speed","Footnote specifies 3000 for 2106; generic heading above includes 3400 for smaller engines."),
 ("final_drive",[4.1,4.3],"ratio","available_final_drive_options","Unbracketed primary ratio then variant; not 3.9 for the explicitly early standard 4MT."),
 ("top_speed",148,"km/h","repair_manual_full_mass_speed","At full mass; comparison with 150 two occupants is not a tune discrepancy."),
 ("top_speed",150,"km/h","repair_manual_two_occupant_speed","With driver and passenger; manual is later/uncertain edition."),
 ("zero_to_100",17.5,"s","repair_manual_full_mass_0_100","Full mass; not the explicit 16s driver+passenger row."),
 ("zero_to_100",16,"s","repair_manual_two_occupant_0_100","With driver and passenger; body standard column."),
 ("factory_tire",["165/80R13","175/70R13"],"fitment","manual_family_fitment","Family manual permitted sizes, chamber/radial; loaded radius not stated."),
 ("chassis_brakes","double wishbone spring front, live axle rear with longitudinal links and Panhard; front disc/rear drum, dual hydraulic and mechanical rear parking",
  "architecture","chassis_brake_topology","Narrow geometry architecture only; no exactly matched contemporary ABS/stopping force."),
]:
 add(S,k,"classic6manual","Section I general technical comparison and footnotes, standard 2106 column","same_model_year_uncertain",v,u,knd,detail)
add(S,"late_final_drive","classic6later","transmission section, VAZ-2106 family","later_family_secondary",
 [3.9,4.1],"ratio","available_final_drive_options","Undated owner table groups 4MT/5MT with alternative axles. It does not show a 1985 4MT assembled with 3.9.")
add(S,"late_fuel_type","classic6later","engine section, VAZ-2106","later_family_secondary","RON 92","fuel","later_fuel_grade",
 "Later frame, not contemporary Soviet refuelling grade.")
for k,u,knd,det in [
 ("curb_clearance","mm","curb_named_clearance_points","Unloaded data not source-established for exact 1985 4MT. Do not promote stage 170mm collider offset."),
 ("laden_clearance","mm","laden_minimum_clearance","Period figure reports low axle points for family, but explicit base 2106 cell and overall locator/protocol not established."),
 ("static_laden_tire_radius","mm","laden_static_tire_radius","Original tire size alone cannot yield loaded radius."),
 ("effective_rolling_radius","mm","effective_rolling_tire_radius","Native .282m is model geometry/calibration, not a 1985 test result."),
 ("front_axle_cap","kg","individual_axle_cap","662 kg is actual distribution at period full load, not independent front maximum."),
 ("rear_axle_cap","kg","individual_axle_cap","783 kg is actual distribution at period full load, not independent rear maximum."),
 ("fuel_combined","L/100km","regulatory_lab_combined","1985 steady 80 result and later 5th-gear data are not exact 4MT combined cycle."),
]:
 gap(S,k,u,knd,det)

for mm in T:
 gap(mm,"coastdown_coefficients","model","regulated_coastdown","No exact applicable coefficient/road-load curve for this release identity.")
 gap(mm,"manufacturing_cg","m","factory_center_of_gravity","No exact mass-distribution CG height/spring/damper data, no manufacturer fit.")
 gap(mm,"brake_torque_dry_wet","Nm","factory_brake_torque_curve","No exact dynamometer curve for tire/road/weather fitment; do not infer from regulatory distance.")
gap(N,"exact_2019_front_axle_cap","kg","individual_axle_cap","P2 annex 800 is from earlier registry scope, exact June 2019 axle table not verified.")
gap(N,"exact_2019_rear_axle_cap","kg","individual_axle_cap","P2 annex 870 is from earlier registry scope, exact June 2019 axle table not verified.")
gap(N,"exact_2019_ratios","ratio","matching_type_approval_gear_ratios","Same-model P2 numeric uses .818 fifth and 3.910 final; exact 2019 original annex unavailable.")
gap(D,"exact_2004_track","mm","nominal_front_rear_track","Earlier factory 1400/1370 vs matching secondary 1410/1380. Need exact 2004 fitment homologation to resolve; preserve current art/physics registration.")
notes={
 N:["Native 1210 kg and 200 mm calibration coincide with documented distinct empty and loaded values; not proof the modeled unladen hull is true at both loads.",
    "Native effective 335 mm, visual geometric 344 mm, factory laden static 315 mm are three different notions. Do not overwrite one with another.",
    "Signed earlier P2 pairs .818 fifth and 3.910 final versus current native .821 and 3.900; high 1.200 matches; period approval difference remains HOLD for numeric tuning.",
    "Nominal 185/75R16 label geometry computes sidewall/rim radius 341.95 mm, not its working radius."],
 C:["Frozen art dimensions 4145/1620/1446 vs chassis 4145/1620/1435. Broad family support but no exact signed 2010 tolerance; do not redraw by catalog alone.",
    "Current 1060kg matches 2010 factory manual family index. Current 150mm hull is not pointwise loaded, including 90mm catalyst.",
    "3.9 exact vehicle application, 116Nm, 3750 and 5000rpm remain modeled rather than verified matching -20."],
 D:["Original 1998 exact trim factory album 1400/1370 vs current native and approved art 1410/1380 plus contemporary-family catalogue confirmation. Keep both; 5 mm each hub disagreement vs early original is not release-internal mismatch.",
    "1998 1035 kg vs 2004 period press 1050, unknown same mass convention; do not tune aero from this delta.",
    "1999 net 68/128.3@3700–3900 vs 2004 table near 67/127.5@3700; 5600 common. Do not promote standards or rounded torque into an exact whole-map tune."],
 S:["Period 1045kg driverless-style own mass and 560/485 historical split differ from model 55% front assumption; use observed historical split when describing period reference, not caps.",
    "4.10 is the historical standard 4MT pairing (3.24/1.98/1.29/1.0); native 3.9 must stay a calibration HOLD for exact circa-1985 unless later variant is explicitly selected.",
    "GOST 55.5kW@5400 and 116Nm@3000; DIN 56.6/118@3000. Current 118@3500 mixes ratings. No tuning or new visuals granted.",
    "No authority to use FIA modified setup, late 21065/fifth or injected 21067 as this car."],
}
def report():
 models={}
 for m,(t,y,mkt,id_) in T.items():
  models[m]={"model_key":m,"trim_id":t,"year":y,"market":mkt,"identity":id_,"claims":measurements[m],
             "release_reconciliation":notes[m],"real_world_tuning_authorized":False,"visual_change_authorized":False}
 return {"schema":"orom.lr129.east-trim-evidence/1","request_commit":OWNER,
         "release_inputs_sha256":PIN,"sources":R,"models":models,
         "external_source_bytes_attested":False,"artifact_scope":"read_only_source_evidence_and_gaps",
         "not_stock_or_runtime_mutation":True}
def encode(x):
 return (json.dumps(x,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False)+"\n").encode()

if __name__=="__main__":
 sys.stdout.buffer.write(encode(report()))
