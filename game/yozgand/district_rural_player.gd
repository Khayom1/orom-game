extends RefCounted
## Exact source geometry from native 4.6.3 traffic scenes; existing named-trim
## dynamics remain the family calibration, not claims of factory measurement.
const PROFILES := {
 "vaz_2107": {"traffic":"vaz_2107","title":"VAZ 2107","trim":"vaz21074_30_2010_ru_21067_20_mt5","id":"panj_vaz_2107","dim":Vector3(1.771705,1.473358,4.145),"radius":.309989,"track":Vector2(1.42738,1.42738),"wb":2.400869,"mid_z":-.2488355,"overhang":.62323,"clearance":.151634,"seat":Vector3(-.3491,.559,.0385355),"handle":Vector3(.88,.83,-.06),"eye":Vector3(0,.72,-.12),"feet":[Vector3(-.525,.410,-.2461645),Vector3(-.345,.425,-.2461645)],"hands":[Vector3(-.488,.875,-.3561645),Vector3(-.210,.875,-.3561645)]},
 "lada_niva_4x4": {"traffic":"lada_niva","title":"Lada Niva 1600","trim":"niva_21214_2019_ru_mt5_h4","id":"panj_lada_niva","dim":Vector3(1.960387,1.639487,3.755833),"radius":.3488,"track":Vector2(1.486,1.486),"wb":2.2423,"mid_z":-.06805,"overhang":.688999,"clearance":.23882,"seat":Vector3(-.3566,.601,.15305),"handle":Vector3(.95,.94,-.06),"eye":Vector3(0,.76,-.17),"feet":[Vector3(-.49,.510,-.39695),Vector3(-.26,.510,-.39695)],"hands":[Vector3(-.51,.998,-.18195),Vector3(-.23,.998,-.18195)]},
 "mercedes_c_class_w202": {"traffic":"mercedes_c_class_w202","title":"Mercedes C-Class W202","trim":"w202_c180_game_5mt","id":"panj_mercedes_w202","dim":Vector3(1.97,1.427,4.605338),"radius":.307,"track":Vector2(1.499,1.464),"wb":2.690,"mid_z":-.093,"overhang":.876544,"clearance":.1785,"seat":Vector3(-.375,.514,.118),"handle":Vector3(.985,.78,-.10),"eye":Vector3(0,.72,-.12),"feet":[Vector3(-.492,.420,-.352),Vector3(-.254,.420,-.352)],"hands":[Vector3(-.504,.851,-.329),Vector3(-.246,.851,-.329)]},
 "mercedes_sprinter": {"traffic":"mercedes_sprinter","title":"Mercedes Sprinter","trim":"sprinter_312d_game_5mt","id":"panj_sprinter","dim":Vector3(2.426767,2.539085,5.91),"radius":.364311,"track":Vector2(1.714714,1.714714),"wb":3.656467,"mid_z":-.1138985,"overhang":1.012868,"clearance":.220574,"seat":Vector3(-.45,.99,-.9161),"handle":Vector3(1.16,1.22,-.90),"eye":Vector3(0,.78,-.20),"feet":[Vector3(-.58,.830,-1.2511),Vector3(-.325,.830,-1.2511)],"hands":[Vector3(-.598,1.260,-1.3091),Vector3(-.302,1.260,-1.3091)]},
 "uaz_452": {"traffic":"clinic","service":true,"title":"UAZ 452","trim":"uaz_sgr_game_5mt","id":"panj_uaz_452","dim":Vector3(1.8179,2.02,4.2),"radius":.306,"track":Vector2(1.129814,1.129814),"wb":2.24681,"mid_z":-.087215,"overhang":.88938,"clearance":.270325,"seat":Vector3(-.305,.873,-1.0558),"handle":Vector3(.90,1.13,-1.25),"eye":Vector3(0,.78,-.12),"feet":[Vector3(-.425,.892,-1.5028),Vector3(-.225,.892,-1.5128)],"hands":[Vector3(-.551,1.369,-1.3208),Vector3(-.272,1.369,-1.3208)]},
 "izh_2715": {"traffic":"market","service":true,"title":"IZH 2715","trim":"izh_2715_game_4mt","id":"panj_izh_2715","dim":Vector3(1.823,1.8164,4.089),"radius":.306,"track":Vector2(1.189405,1.137904),"wb":2.3617055,"mid_z":-.13723675,"overhang":.7263955,"clearance":.14,"seat":Vector3(-.306,.540,-.000763),"handle":Vector3(.90,.82,-.15),"eye":Vector3(0,.70,-.12),"feet":[Vector3(-.446,.317,-.36776),Vector3(-.264,.317,-.36776)],"hands":[Vector3(-.480,.919,-.31276),Vector3(-.132,.919,-.31276)]},
}
static func asset(model:String,far:bool)->String:
	var p:Dictionary=PROFILES[model]
	var folder:="panj_service_bodies" if p.get("service",false) else "traffic_fleet"
	return "res://assets/%s/%s_%s.scn"%[folder,p.traffic,"far" if far else "near"]
static func available(model:String)->bool:
	return PROFILES.has(model) and ResourceLoader.exists(asset(model,false),"PackedScene") and ResourceLoader.exists(asset(model,true),"PackedScene")
static func row(model:String)->Dictionary:
	var p:Dictionary=PROFILES[model]
	return {"model_key":model,"trim_id":p.trim,"paint":"source_original","paint_rgb_hex":"#747c7e","instance_id":p.id}
static func fit_geometry(model:String,row_:Dictionary)->Dictionary:
	if row_.is_empty() or not PROFILES.has(model):return row_
	var p:Dictionary=PROFILES[model]
	row_.dims=p.dim;row_.wb=p.wb;row_.track=p.track;row_.radius=p.radius;row_.front_overhang=p.overhang;row_.clearance=p.clearance
	row_.dimensions_m=p.dim;row_.wheelbase_m=p.wb;row_.track_m=p.track;row_.tire_radius_m=p.radius
	return row_
static func populate(parts:Dictionary,target:Array,is_far:bool)->bool:
	var model:String=parts.model
	return preload("res://game/yozgand/district_traffic_player_art.gd").populate(parts,target,is_far,asset(model,false),asset(model,true),float(PROFILES[model].mid_z))
