extends RefCounted
## Solo conversion of the original credited road Nexia, using the exact
## measured native stage geometry. This is the N100 family calibration,
## not a claim that the 2004 visual and 1996 engine specification are identical.
const MODEL := "daewoo_nexia"
const ROW := {"model_key":MODEL,"trim_id":"nexia_n100_1996_eu_g15mf_mt5","paint":"source_original","paint_rgb_hex":"#747c7e","instance_id":"panj_daewoo_nexia"}
const NEAR_PATH := "res://assets/traffic_fleet/daewoo_nexia_near.scn"
const FAR_PATH := "res://assets/traffic_fleet/daewoo_nexia_far.scn"
# Native 4.6.3 wheel-node measurements. This shifts the original shell's
# geometric origin to the midpoint of the actual front and rear axle centres.
const MID_Z := -.040594
const RADIUS := .2721
const WB := 2.45643
const TRACK := Vector2(1.36591,1.25728)
const DIMS := Vector3(1.9858,1.3523,4.482)
const SEATS := [Vector3(-.410,.463,-.0154)]
# Only the validated driver is admitted; do not invent passenger sockets.
const HANDLE := Vector3(.975,.760,-.10)
const EYE := Vector3(0.,.690,-.12)
const FEET := [Vector3(-.535,.325,-.4274),Vector3(-.282,.325,-.4274)]
const HANDS := [Vector3(-.542,.760,-.3874),Vector3(-.276,.760,-.3874)]
const WHEELS := ["WheelFL","WheelFR","WheelRL","WheelRR"]

static func fit_geometry(row:Dictionary)->Dictionary:
	if row.is_empty():return row
	row.dims=DIMS;row.wb=WB;row.track=TRACK;row.radius=RADIUS
	row.front_overhang=.9722;row.clearance=.1348
	row.dimensions_m=DIMS;row.wheelbase_m=WB;row.track_m=TRACK;row.tire_radius_m=RADIUS
	return row

static func available()->bool:
	return ResourceLoader.exists(NEAR_PATH,"PackedScene") and ResourceLoader.exists(FAR_PATH,"PackedScene")

static func populate(parts:Dictionary,target:Array,is_far:bool)->bool:
	return preload("res://game/yozgand/district_traffic_player_art.gd").populate(parts,target,is_far,NEAR_PATH,FAR_PATH,MID_Z)
