extends RefCounted
## Detached SI-unit chassis calibration. See SOURCES.md for exact trim/evidence scope.

const IDS := [
	"opel_astra_g", "toyota_corolla_s_2012", "mercedes_s_class_1999", "lada_niva_4x4", "toyota_prado_120",
	"vaz_2107", "vaz_2110", "vaz_2106", "daewoo_nexia", "bmw_m5_cs", "porsche_911_gt3_rs", "mercedes_c_class_w202", "mercedes_sprinter", "uaz_452", "izh_2715",
]

# dry grip / wet grip / dry rolling resistance / wet rolling resistance.
# Wetness 0..1 linearly selects between the two endpoints; these are game calibration.
const SURFACES := {
	"dry_asphalt": Vector4(0.98, 0.61, 0.012, 0.016),
	"packed_dirt": Vector4(0.73, 0.45, 0.026, 0.038),
	"gravel": Vector4(0.65, 0.48, 0.038, 0.051),
	"grass": Vector4(0.57, 0.35, 0.043, 0.066),
	"mud": Vector4(0.47, 0.25, 0.065, 0.105),
}

# axis order front/rear, FL/FR/RL/RR in chassis API.
# dims x/y/z = width/height/length. Never substitute these for visual mesh sockets.
# freq/damp = suspension Hz and damping ratios; travel y is rear.
# axle front static mass split, CG height, spring, corner & tire values are calibrated
# estimates unless explicitly enumerated in SOURCES.md.
const ROWS := {
	# Porsche official MY2022 EU anchor values, actual staggered loaded mesh tire radii.
	# Suspension/grip/CG/axle mass split are explicit game calibration estimates.
	"porsche_911_gt3_rs": {
		"trim_id":"porsche_992_1_gt3_rs_2023_pdk7","trim":"2023 992.1 Porsche 911 GT3 RS 7PDK","drive":"rwd",
		"mass":1450.0,"dims":Vector3(1.900,1.322,4.572),"wb":2.457,
		"track":Vector2(1.630,1.582),"radius":0.353,"axle_radii_m":Vector2(.339,.353),"clearance":.099,
		"front_overhang":1.0845,"front_share":.39,"cg":.475,
		"freq":Vector2(2.0,2.12),"damp":Vector2(.52,.49),
		"droop":Vector2(.065,.072),"bump":Vector2(.058,.066),
		"antiroll":Vector2(12000.,15700.),"steer_deg":31.5,"steer_rate":2.65,
		"max_service_brake":8200.,"front_brake_share":.60,"max_handbrake":2650.,
		"mu_factor":1.23,"loose_bonus":0.,"corner_front":74000.,"corner_rear":92500.,
		"slip_stiffness":54800.,"wheel_inertia":1.95,"cda":.862,"rolling_factor":1.06,"yaw_factor":.78,
	},

	# BMW Group M5 CS factory anchors; suspension/damping/contact estimates.
	"bmw_m5_cs": {
		"trim_id":"bmw_m5_cs_f90_2021_8at","trim":"2021 F90 BMW M5 CS M xDrive 8AT","drive":"awd",
		"mass":1825.0,"dims":Vector3(1.903,1.469,5.001),"wb":2.982,
		"track":Vector2(1.625,1.594),"radius":0.351507,"clearance":0.120,
		"front_overhang":0.985,"front_share":0.53,"cg":0.535,
		"freq":Vector2(1.79,1.86),"damp":Vector2(.49,.48),
		"droop":Vector2(.085,.090),"bump":Vector2(.080,.085),
		"antiroll":Vector2(15500.,12000.),"steer_deg":33.,"steer_rate":2.35,
		"max_service_brake":9100.,"front_brake_share":.65,"max_handbrake":2850.,
		"mu_factor":1.15,"loose_bonus":0.,"corner_front":76500.,"corner_rear":81200.,
		"slip_stiffness":57500.,"wheel_inertia":2.20,"cda":.80,"rolling_factor":1.05,"yaw_factor":.84,
	},

	# Corolla S factory-review asset e617446: axles are authored at z=±1.3005.
	# Hull and wheel geometry measured in the GLB; dynamics are game calibration.
	"toyota_corolla_s_2012": {
		"trim_id":"corolla_s_2012_us_18_mt5","trim":"2012 US Corolla S sedan 1.8 5MT","drive":"fwd",
		"mass":1260.0,"dims":Vector3(1.763,1.466,4.554),"wb":2.601,
		"track":Vector2(1.51638,1.52146),"radius":0.31595,"clearance":0.147,
		"front_overhang":0.9175,"front_share":0.60,"cg":0.535,
		"freq":Vector2(1.52,1.60),"damp":Vector2(0.38,0.40),
		"droop":Vector2(0.085,0.092),"bump":Vector2(0.090,0.100),
		"antiroll":Vector2(8300.0,4700.0),"steer_deg":34.0,"steer_rate":2.45,
		"max_service_brake":5150.0,"front_brake_share":0.68,"max_handbrake":2050.0,
		"mu_factor":1.0,"loose_bonus":0.0,"corner_front":36700.0,
		"corner_rear":31500.0,"slip_stiffness":29900.0,"wheel_inertia":1.15,
		"cda":0.65,"rolling_factor":1.0,"yaw_factor":0.84,
	},
	"opel_astra_g": {
		"trim_id": "astra_g_classic2_2007_pl_z16xep_mt5",
		"trim": "2007 PL Astra G Classic II five-door Z16XEP 1.6 Twinport 5MT", "drive": "fwd",
		"mass": 1070.0, "dims": Vector3(1.709, 1.425, 4.110), "wb": 2.606,
		"track": Vector2(1.484, 1.460), "radius": 0.300, "clearance": 0.145,
		"front_overhang": 0.815, "front_share": 0.61, "cg": 0.535,
		"freq": Vector2(1.58, 1.65), "damp": Vector2(0.37, 0.38),
		"droop": Vector2(0.082, 0.090), "bump": Vector2(0.088, 0.098),
		"antiroll": Vector2(8100.0, 4400.0), "steer_deg": 34.5, "steer_rate": 2.5,
		"max_service_brake": 4600.0, "front_brake_share": 0.68, "max_handbrake": 1900.0,
		"mu_factor": 1.00, "loose_bonus": 0.00, "corner_front": 34400.0,
		"corner_rear": 30000.0, "slip_stiffness": 28500.0, "wheel_inertia": 1.08,
		"cda": 0.68, "rolling_factor": 1.00, "yaw_factor": 0.83,
	},
	"mercedes_s_class_1999": {
		"trim_id": "s320_w220_065_1999_de_m112_at5",
		"trim": "1999 Europe S320 short wheelbase W220.065 3.2 5AT", "drive": "rwd",
		"mass": 1695.0, "dims": Vector3(1.855, 1.444, 5.038), "wb": 2.965,
		"track": Vector2(1.574, 1.574), "radius": 0.327, "clearance": 0.150,
		"front_overhang": 0.885, "front_share": 0.53, "cg": 0.565,
		"freq": Vector2(1.32, 1.39), "damp": Vector2(0.42, 0.45),
		"droop": Vector2(0.100, 0.100), "bump": Vector2(0.105, 0.110),
		"antiroll": Vector2(11100.0, 7700.0), "steer_deg": 35.0, "steer_rate": 2.15,
		"max_service_brake": 6800.0, "front_brake_share": 0.64, "max_handbrake": 2400.0,
		"mu_factor": 1.03, "loose_bonus": -0.025, "corner_front": 48500.0,
		"corner_rear": 44800.0, "slip_stiffness": 39000.0, "wheel_inertia": 1.50,
		"cda": 0.69, "rolling_factor": 1.02, "yaw_factor": 0.84,
	},
	"lada_niva_4x4": {
		"trim_id": "niva_21214_2019_ru_mt5_h4",
		"trim": "2019 Lada 4x4 21214 three-door 1.7 5MT permanent AWD", "drive": "awd",
		"mass": 1210.0, "dims": Vector3(1.680, 1.640, 3.740), "wb": 2.200,
		"track": Vector2(1.440, 1.420), "radius": 0.335, "clearance": 0.200,
		"front_overhang": 0.705, "front_share": 0.56, "cg": 0.675,
		"freq": Vector2(1.42, 1.48), "damp": Vector2(0.34, 0.36),
		"droop": Vector2(0.122, 0.132), "bump": Vector2(0.123, 0.135),
		"antiroll": Vector2(4700.0, 2200.0), "steer_deg": 37.0, "steer_rate": 2.0,
		"max_service_brake": 5050.0, "front_brake_share": 0.69, "max_handbrake": 2200.0,
		"mu_factor": 0.91, "loose_bonus": 0.10, "corner_front": 29000.0,
		"corner_rear": 26600.0, "slip_stiffness": 29000.0, "wheel_inertia": 1.44,
		"cda": 0.99, "rolling_factor": 1.12, "yaw_factor": 0.87,
	},
	"toyota_prado_120": {
		"trim_id": "prado120_lc5_2006_uk_1grfe_at5_h4",
		"trim": "2006 UK Euro IV Land Cruiser 120 LC5 5dr 4.0 petrol 5AT permanent AWD", "drive": "awd",
		"mass": 2050.0, "dims": Vector3(1.875, 1.895, 4.850), "wb": 2.790,
		"track": Vector2(1.575, 1.575), "radius": 0.377, "clearance": 0.222,
		"front_overhang": 0.855, "front_share": 0.54, "cg": 0.745,
		"freq": Vector2(1.42, 1.44), "damp": Vector2(0.44, 0.44),
		"droop": Vector2(0.135, 0.150), "bump": Vector2(0.143, 0.156),
		"antiroll": Vector2(9800.0, 6500.0), "steer_deg": 34.0, "steer_rate": 1.95,
		"max_service_brake": 8700.0, "front_brake_share": 0.66, "max_handbrake": 3100.0,
		"mu_factor": 0.98, "loose_bonus": 0.08, "corner_front": 48100.0,
		"corner_rear": 44000.0, "slip_stiffness": 44800.0, "wheel_inertia": 2.48,
		"cda": 1.07, "rolling_factor": 1.08, "yaw_factor": 0.88,
	},
	"vaz_2107": {
		"trim_id": "vaz21074_30_2010_ru_21067_20_mt5",
		"trim": "2010 RU Lada 2107 21074-30 1.6 injection 5MT", "drive": "rwd",
		"mass": 1060.0, "dims": Vector3(1.620, 1.435, 4.145), "wb": 2.424,
		"track": Vector2(1.365, 1.321), "radius": 0.281, "clearance": 0.150,
		"front_overhang": 0.795, "front_share": 0.54, "cg": 0.562,
		"freq": Vector2(1.43, 1.54), "damp": Vector2(0.32, 0.34),
		"droop": Vector2(0.100, 0.112), "bump": Vector2(0.103, 0.112),
		"antiroll": Vector2(4700.0, 0.0), "steer_deg": 36.2, "steer_rate": 1.9,
		"max_service_brake": 3890.0, "front_brake_share": 0.69, "max_handbrake": 1640.0,
		"mu_factor": 0.88, "loose_bonus": 0.012, "corner_front": 26900.0,
		"corner_rear": 25900.0, "slip_stiffness": 23500.0, "wheel_inertia": 0.96,
		"cda": 0.83, "rolling_factor": 1.10, "yaw_factor": 0.88,
	},
	"vaz_2110": {
		"trim_id": "vaz21103_2004_ru_2112_mt5",
		"trim": "2004 RU VAZ-21103 sedan 1.5i 16V 5MT", "drive": "fwd",
		"mass": 1035.0, "dims": Vector3(1.680, 1.420, 4.265), "wb": 2.492,
		"track": Vector2(1.410, 1.380), "radius": 0.285, "clearance": 0.160,
		"front_overhang": 0.828, "front_share": 0.60, "cg": 0.528,
		"freq": Vector2(1.53, 1.58), "damp": Vector2(0.35, 0.35),
		"droop": Vector2(0.087, 0.098), "bump": Vector2(0.092, 0.105),
		"antiroll": Vector2(6500.0, 3500.0), "steer_deg": 35.2, "steer_rate": 2.1,
		"max_service_brake": 4100.0, "front_brake_share": 0.70, "max_handbrake": 1580.0,
		"mu_factor": 0.91, "loose_bonus": 0.0, "corner_front": 29500.0,
		"corner_rear": 26800.0, "slip_stiffness": 25300.0, "wheel_inertia": 0.99,
		"cda": 0.65, "rolling_factor": 1.04, "yaw_factor": 0.84,
	},
	"vaz_2106": {
		"trim_id": "vaz2106_1985_su_2106_mt4",
		"trim": "circa-1985 Soviet VAZ-2106 1.57 carbureted 4MT", "drive": "rwd",
		"mass": 1045.0, "dims": Vector3(1.611, 1.440, 4.166), "wb": 2.424,
		"track": Vector2(1.365, 1.321), "radius": 0.282, "clearance": 0.170,
		"front_overhang": 0.796, "front_share": 0.55, "cg": 0.568,
		"freq": Vector2(1.39, 1.48), "damp": Vector2(0.30, 0.33),
		"droop": Vector2(0.102, 0.113), "bump": Vector2(0.105, 0.118),
		"antiroll": Vector2(4400.0, 0.0), "steer_deg": 35.5, "steer_rate": 1.75,
		"max_service_brake": 3740.0, "front_brake_share": 0.70, "max_handbrake": 1500.0,
		"mu_factor": 0.86, "loose_bonus": 0.015, "corner_front": 25300.0,
		"corner_rear": 24500.0, "slip_stiffness": 22200.0, "wheel_inertia": 0.94,
		"cda": 0.85, "rolling_factor": 1.12, "yaw_factor": 0.89,
	},
	"daewoo_nexia": {
		"trim_id": "nexia_n100_1996_eu_g15mf_mt5",
		"trim": "1996 Europe Nexia N100/KLETN four-door 1.5 SOHC G15MF 5MT", "drive": "fwd",
		"mass": 1010.0, "dims": Vector3(1.662, 1.393, 4.482), "wb": 2.520,
		"track": Vector2(1.400, 1.406), "radius": 0.289, "clearance": 0.154,
		"front_overhang": 0.911, "front_share": 0.61, "cg": 0.524,
		"freq": Vector2(1.46, 1.62), "damp": Vector2(0.35, 0.36),
		"droop": Vector2(0.090, 0.100), "bump": Vector2(0.094, 0.105),
		"antiroll": Vector2(6000.0, 2900.0), "steer_deg": 34.2, "steer_rate": 2.15,
		"max_service_brake": 4030.0, "front_brake_share": 0.69, "max_handbrake": 1510.0,
		"mu_factor": 0.92, "loose_bonus": 0.0, "corner_front": 28600.0,
		"corner_rear": 25800.0, "slip_stiffness": 24800.0, "wheel_inertia": 0.98,
		"cda": 0.67, "rolling_factor": 1.04, "yaw_factor": 0.83,
	},
	# Measured original game shells; masses, suspension, brakes, tyres and CG
	# are bounded in-game estimates, explicitly not certified factory dynamics.
	"mercedes_c_class_w202": {"trim_id":"w202_c180_game_5mt","trim":"W202 C180-inspired Solo calibration","drive":"rwd","mass":1360.,"dims":Vector3(1.97,1.427,4.605338),"wb":2.690,"track":Vector2(1.499,1.464),"radius":.307,"clearance":.1785,"front_overhang":.876544,"front_share":.53,"cg":.55,"freq":Vector2(1.43,1.53),"damp":Vector2(.39,.42),"droop":Vector2(.095,.10),"bump":Vector2(.10,.105),"antiroll":Vector2(8900.,5600.),"steer_deg":35.,"steer_rate":2.2,"max_service_brake":5900.,"front_brake_share":.65,"max_handbrake":2190.,"mu_factor":1.0,"loose_bonus":.015,"corner_front":43500.,"corner_rear":41800.,"slip_stiffness":39000.,"wheel_inertia":1.45,"cda":.66,"rolling_factor":1.02,"yaw_factor":.87},
	"mercedes_sprinter": {"trim_id":"sprinter_312d_game_5mt","trim":"Sprinter 3.5t-family Solo calibration","drive":"rwd","mass":2380.,"dims":Vector3(2.426767,2.539085,5.91),"wb":3.656467,"track":Vector2(1.714714,1.714714),"radius":.364311,"clearance":.220574,"front_overhang":1.012868,"front_share":.54,"cg":.95,"freq":Vector2(1.37,1.55),"damp":Vector2(.45,.45),"droop":Vector2(.13,.14),"bump":Vector2(.135,.14),"antiroll":Vector2(14500.,9200.),"steer_deg":32.,"steer_rate":1.7,"max_service_brake":9300.,"front_brake_share":.62,"max_handbrake":3250.,"mu_factor":.91,"loose_bonus":.01,"corner_front":56500.,"corner_rear":60000.,"slip_stiffness":52500.,"wheel_inertia":2.9,"cda":1.55,"rolling_factor":1.12,"yaw_factor":.93},
	"uaz_452": {"trim_id":"uaz_sgr_game_5mt","trim":"UAZ SGR-inspired high-range 4WD Solo calibration","drive":"awd","mass":1920.,"dims":Vector3(1.8179,2.02,4.2),"wb":2.24681,"track":Vector2(1.129814,1.129814),"radius":.306,"clearance":.270325,"front_overhang":.88938,"front_share":.53,"cg":.77,"freq":Vector2(1.40,1.55),"damp":Vector2(.4,.4),"droop":Vector2(.13,.15),"bump":Vector2(.14,.155),"antiroll":Vector2(6500.,4200.),"steer_deg":33.,"steer_rate":1.7,"max_service_brake":7000.,"front_brake_share":.64,"max_handbrake":2600.,"mu_factor":.91,"loose_bonus":.09,"corner_front":37500.,"corner_rear":36000.,"slip_stiffness":36500.,"wheel_inertia":1.8,"cda":1.35,"rolling_factor":1.18,"yaw_factor":.90},
	"izh_2715": {"trim_id":"izh_2715_game_4mt","trim":"IZH-2715-inspired cargo Solo calibration","drive":"rwd","mass":1100.,"dims":Vector3(1.823,1.8164,4.089),"wb":2.3617055,"track":Vector2(1.189405,1.137904),"radius":.306,"clearance":.14,"front_overhang":.7263955,"front_share":.54,"cg":.61,"freq":Vector2(1.48,1.65),"damp":Vector2(.34,.36),"droop":Vector2(.10,.12),"bump":Vector2(.10,.13),"antiroll":Vector2(4300.,2000.),"steer_deg":34.,"steer_rate":1.85,"max_service_brake":4000.,"front_brake_share":.67,"max_handbrake":1700.,"mu_factor":.87,"loose_bonus":.025,"corner_front":26500.,"corner_rear":25000.,"slip_stiffness":24500.,"wheel_inertia":1.13,"cda":1.04,"rolling_factor":1.10,"yaw_factor":.90},
}

static func ids() -> Array:
	return IDS.duplicate()

static func get_spec(id: String) -> Dictionary:
	if not ROWS.has(id):
		return {}
	var row: Dictionary = ROWS[id].duplicate(true)
	row["id"] = id
	row["mass_kg"] = row["mass"]
	row["dimensions_m"] = row["dims"]
	row["wheelbase_m"] = row["wb"]
	row["track_m"] = row["track"]
	row["tire_radius_m"] = row["radius"]
	row["cg_height_m"] = row["cg"]
	return row

# Keep the detached named-trim catalogue untouched for education and existing
# physics fixtures; only the Solo stage adapts this measured source geometry.
static func get_stage_spec(id: String) -> Dictionary:
	var row := get_spec(id)
	if id=="daewoo_nexia":return preload("res://game/yozgand/district_nexia_player.gd").fit_geometry(row)
	return preload("res://game/yozgand/district_rural_player.gd").fit_geometry(id,row)

static func drive_shares(drive: String) -> PackedFloat64Array:
	match drive:
		"fwd":
			return PackedFloat64Array([0.5, 0.5, 0.0, 0.0])
		"rwd":
			return PackedFloat64Array([0.0, 0.0, 0.5, 0.5])
		"awd":
			return PackedFloat64Array([0.25, 0.25, 0.25, 0.25])
	return PackedFloat64Array()

static func has_surface(surface: String) -> bool:
	return SURFACES.has(surface) or surface == "wet_asphalt" or surface == "asphalt" or surface == "damp_packed_dirt"

static func surface_properties(surface: String, wet: float, row: Dictionary) -> Vector2:
	var key := "dry_asphalt" if surface in ["asphalt", "wet_asphalt"] else surface
	if key == "damp_packed_dirt":key = "packed_dirt"
	if not SURFACES.has(key):
		return Vector2.ZERO
	var blend := 1.0 if surface == "wet_asphalt" else clampf(wet, 0.0, 1.0)
	# An authored damp bed uses the existing moist compacted-earth endpoints,
	# not deep mud or a global rain switch.
	if surface == "damp_packed_dirt":blend = maxf(blend,0.65)
	var pair: Vector4 = SURFACES[key]
	var loose: float = 0.0 if key == "dry_asphalt" else row["loose_bonus"]
	return Vector2(
		lerpf(pair.x, pair.y, blend) * float(row["mu_factor"]) + loose,
		lerpf(pair.z, pair.w, blend) * float(row["rolling_factor"])
	)
