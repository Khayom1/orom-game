extends RefCounted
## Every engine-family and vehicle selection is explicit. These are OROM toy
## tuning estimates: [tank mL, moving mL/km, idle mL/h, rolling wear permyriad].
const TRIMS := {
 "mercedes_c_class_w202/w202_c180_game_5mt":["gasoline","game_calibration",[62000,95,950,10800]],
 "mercedes_sprinter/sprinter_312d_game_5mt":["diesel","game_calibration",[75000,117,1050,11800]],
 "uaz_452/uaz_sgr_game_5mt":["gasoline","game_calibration",[77000,140,1200,11900]],
 "izh_2715/izh_2715_game_4mt":["gasoline","game_calibration",[46000,101,850,11000]],
 "porsche_911_gt3_rs/porsche_992_1_gt3_rs_2023_pdk7":["gasoline","game_calibration",[64000,134,1250,11200]],
 "bmw_m5_cs/bmw_m5_cs_f90_2021_8at":["gasoline","game_calibration",[68000,112,1350,11200]],
 "toyota_corolla_s_2012/corolla_s_2012_us_18_mt5":["gasoline","game_calibration",[50000,74,720,10100]],
 "opel_astra_g/astra_g_classic2_2007_pl_z16xep_mt5":["gasoline","named_fixture",[52000,75,710,10100]],
 "mercedes_s_class_1999/s320_w220_065_1999_de_m112_at5":["gasoline","named_fixture",[88000,115,980,11200]],
 "lada_niva_4x4/niva_21214_2019_ru_mt5_h4":["gasoline","named_fixture",[42000,108,880,11100]],
 "toyota_prado_120/prado120_lc5_2006_uk_1grfe_at5_h4":["gasoline","named_fixture",[87000,139,1060,11600]],
 "vaz_2107/vaz21074_30_2010_ru_21067_20_mt5":["gasoline","named_fixture",[39000,91,780,10500]],
 "vaz_2110/vaz21103_2004_ru_2112_mt5":["gasoline","named_fixture",[43000,77,730,10300]],
 "vaz_2106/vaz2106_1985_su_2106_mt4":["gasoline","named_fixture",[39000,96,900,10700]],
 "daewoo_nexia/nexia_n100_1996_eu_g15mf_mt5":["gasoline","named_fixture",[50000,81,760,10200]],
}

static func has_trim(reference: String) -> bool:
 return TRIMS.has(reference)

static func profile(reference: String) -> Array:
 return TRIMS[reference][2].duplicate() if has_trim(reference) else []

static func labels(reference: String) -> Array:
 return [TRIMS[reference][0],TRIMS[reference][1]] if has_trim(reference) else ["gasoline","unconfigured_fixture"]
