"""LR129 predeclared, independent calibration comparison policy; not owner spec or safety certification."""
POLICY="orom.lr129.verifier-tolerances/1"
MODELS={
 "opel_astra_g":("astra_g_classic2_2007_pl_z16xep_mt5",2007,"PL","Z16XEP","MT5"),
 "mercedes_s_class_1999":("s320_w220_065_1999_de_m112_at5",1999,"DE","M112","AT5"),
 "lada_niva_4x4":("niva_21214_2019_ru_mt5_h4",2019,"RU","21214","MT5"),
 "toyota_prado_120":("prado120_lc5_2006_uk_1grfe_at5_h4",2006,"UK","1GR-FE","AT5"),
 "vaz_2107":("vaz21074_30_2010_ru_21067_20_mt5",2010,"RU","21067-20","MT5"),
 "vaz_2110":("vaz21103_2004_ru_2112_mt5",2004,"RU","2112","MT5"),
 "vaz_2106":("vaz2106_1985_su_2106_mt4",1985,"SU","2106","MT4"),
 "daewoo_nexia":("nexia_n100_1996_eu_g15mf_mt5",1996,"EU","G15MF","MT5"),
}

# The list declares independent investigative tolerances before any LR129 native
# performance evidence is admitted. Values are not supplied by the owner, not
# a real-world safety envelope, and never a replacement for matched conditions.
# A row passes only after provenance, exact trim, unit and conditions checks.
def rule(group,unit,absolute,relative,minimum,maximum,conditions,reason):
    return dict(group=group,unit=unit,absolute=absolute,relative=relative,
                minimum=minimum,maximum=maximum,condition_keys=conditions,reason=reason)
MASS="mass definition, trim equipment, and driver/fuel convention must be identical; limited weighing/rounding headroom"
DIM="allows publication rounding and small bumper/profile measurement differences under matching geometry definitions"
EQ="same exact published component label; no approximation is substituted"
SPEED="limited independent speed calibration band; only attained stable level-road speed in matching load/gear/tire conditions"
ACCEL="launch timing and integration tolerance, not acceptance of missing native milestone or different load/launch conventions"
BRAKE="bounded exploratory comparison; only matched load, surface, ABS, start/end speeds and repeat protocol"
FUEL="exploratory cycle allowance, not real-world mileage assertion; exact same named test cycle and body/trim mass"
CURVE="limited repeat/rounding tolerance for the exact engine's documented full-load crank output at identical RPM knots"
GRIP="same tire designation, surface, moisture and load; model friction alone cannot supply the reference"
SUSP="allows small measurement tolerance; require same axle, payload and stroke definitions"
METRICS={
 "curb_mass":rule("mass","kg","12",".015","450","4500",("mass_convention","fuel_fraction","driver_present"),MASS),
 "loaded_mass":rule("mass","kg","10",".012","460","6000",("mass_convention","fuel_fraction","driver_present","payload_kg"),MASS),
 "maximum_authorized_mass":rule("mass","kg","0","0","500","6500",("mass_convention",),"rated gross mass is an exact administrative limit, not synthesized loaded mass"),
 "length":rule("dimensions","mm","14",".002","2200","6800",("dimensions_convention",),DIM),
 "width":rule("dimensions","mm","10",".003","1100","2700",("mirrors_included",),DIM),
 "height":rule("dimensions","mm","14",".006","1000","3000",("ride_height_convention","payload_kg"),DIM),
 "wheelbase":rule("dimensions","mm","4",".0015","1400","4400",("wheelbase_convention",),DIM),
 "front_track":rule("dimensions","mm","6",".003","900","2600",("wheel_tire_code","track_convention"),DIM),
 "rear_track":rule("dimensions","mm","6",".003","900","2600",("wheel_tire_code","track_convention"),DIM),
 "peak_power":rule("engine","kW","2",".035","15","350",("engine_output_convention",),CURVE),
 "peak_power_rpm":rule("engine","rpm","100",".02","1000","9000",("engine_output_convention",),CURVE),
 "peak_torque":rule("engine","Nm","4",".035","30","700",("engine_output_convention",),CURVE),
 "peak_torque_rpm":rule("engine","rpm","100",".02","800","8500",("engine_output_convention",),CURVE),
 "torque_curve":rule("engine","Nm@rpm","4",".04","5","750",("engine_output_convention","curve_load"),CURVE),
 "gear_ratios":rule("driveline","ratio_sequence",".008",".003",".30","8",("transmission_code",),"ratio rounding only; order/count and exact gearbox identity required"),
 "reverse_ratio":rule("driveline","ratio",".008",".003","1.0","9",("transmission_code",),"ratio rounding only; magnitude separate from reverse direction"),
 "final_drive":rule("driveline","ratio",".008",".003","1.5","6.5",("transmission_code","axle_convention"),"ratio rounding only; transfer range not silently included"),
 "transfer_high_ratio":rule("driveline","ratio",".008",".003",".7","2.5",("transmission_code","transfer_range"),"same transfer case and high range required"),
 "drivetrain":rule("driveline","layout","0","0","FWD","AWD",("transfer_range",),EQ),
 "top_speed":rule("performance","km/h","3",".025","60","340",("payload_kg","road_surface","road_grade_pct","tire_code","transmission_mode","speed_method","direction_count"),SPEED),
 "zero_to_100":rule("performance","s",".4",".06","2","65",("payload_kg","road_surface","road_grade_pct","tire_code","transmission_mode","launch_protocol","speed_method"),ACCEL),
 "braking_distance":rule("braking","m","1.5",".08","6","180",("start_kmh","end_kmh","payload_kg","road_surface","road_grade_pct","tire_code","brake_protocol","water_depth_mm","abs_mode"),BRAKE),
 "front_bump_travel":rule("suspension","mm","7",".07","20","350",("suspension_stroke_convention","payload_kg"),SUSP),
 "rear_bump_travel":rule("suspension","mm","7",".07","20","350",("suspension_stroke_convention","payload_kg"),SUSP),
 "front_droop_travel":rule("suspension","mm","7",".07","20","350",("suspension_stroke_convention","payload_kg"),SUSP),
 "rear_droop_travel":rule("suspension","mm","7",".07","20","350",("suspension_stroke_convention","payload_kg"),SUSP),
 "front_tire_size":rule("tires","tire_code","0","0","","",("tire_axle_fitment",),EQ),
 "rear_tire_size":rule("tires","tire_code","0","0","","",("tire_axle_fitment",),EQ),
 "front_loaded_tire_radius":rule("tires","mm","5",".02","150","580",("tire_code","tire_pressure_kpa","vertical_tire_load_n"),"static geometric radius does not establish a loaded rolling radius"),
 "rear_loaded_tire_radius":rule("tires","mm","5",".02","150","580",("tire_code","tire_pressure_kpa","vertical_tire_load_n"),"static geometric radius does not establish a loaded rolling radius"),
 "dry_grip":rule("surface","mu",".045",".07",".12","1.8",("tire_code","road_surface","water_depth_mm","payload_kg","grip_protocol"),GRIP),
 "wet_grip":rule("surface","mu",".045",".07",".07","1.6",("tire_code","road_surface","water_depth_mm","payload_kg","grip_protocol"),GRIP),
 "dirt_grip":rule("surface","mu",".055",".09",".07","1.6",("tire_code","road_surface","water_depth_mm","payload_kg","grip_protocol"),GRIP),
 "fuel_capacity":rule("fuel","L","1",".02","16","150",("fuel_capacity_convention",),"published usable/nominal definitions must not be exchanged"),
 "fuel_urban":rule("fuel","L/100km",".35",".07","2","36",("fuel_cycle","fuel_subcycle","fuel_temp_c","payload_kg","conditioning","fuel_metering"),FUEL),
 "fuel_extraurban":rule("fuel","L/100km",".35",".07","2","36",("fuel_cycle","fuel_subcycle","fuel_temp_c","payload_kg","conditioning","fuel_metering"),FUEL),
 "fuel_combined":rule("fuel","L/100km",".35",".07","2","36",("fuel_cycle","fuel_subcycle","fuel_temp_c","payload_kg","conditioning","fuel_metering"),FUEL),
 "audio_idle_fundamental":rule("audio","Hz","2",".05","4","500",("microphone_point","audio_sample_rate_hz","engine_rpm","audio_gear","audio_load","audio_signal_kind"),"exact same recorded point and RPM; proxy envelope is not PCM"),
 "audio_idle_level":rule("audio","dBA","2.0","0","18","140",("microphone_point","audio_sample_rate_hz","engine_rpm","audio_gear","audio_load","audio_signal_kind","level_weighting"),"same real sound-pressure reference, microphone and weighting; PCM alone is not sound-pressure calibration"),
}

# Factory observation protocol, derivative and source relationships are checked
# separately. These are typed vocabularies, not evidence that a number exists.
REFERENCE_CLASSES={
 "primary_manufacturer":True,"primary_homologation":True,"primary_service_manual":True,
 "secondary_instrumented":True,"secondary_documented":True,
 "estimate":False,"unknown":False,"simulation":False,"retailer_listing":False,
}
MEASUREMENT_CLASSES={"native_measurement":True,"pinned_parameter":True,"native_diagnostic":False,
                     "estimate":False,"unknown":False,"native_signal_proxy":False}
STATUS={"PASS_COMPARABLE","DEVIATION_COMPARABLE","HOLD"}
