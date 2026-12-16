extends RefCounted
## Authored offline community parking bays. IDs and since revisions are
## persistence keys, not LAN slots. Extra passenger wagon = original family_03.
const Rural=preload("res://game/rural_layout.gd")
const OWNER:="fleet_pool"
const BASE_COUNT:=4
const REVISION:=2
const STYLES := {
	"white":Color("e9e7df"), "silver":Color("aaaeb0"), "gray":Color("686d70"),
	"black":Color("24282b"), "navy":Color("2c3c52"), "beige":Color("b8a58c")
}
const TYPES := {
	"hatchback":{"model":"res://game/rural_compact.gd","ground_clearance":.500,"half":Vector2(1.90,2.72),"height":1.60,"label":"Хетчбек","cargo":false},
	"sedan":{"model":"res://game/rural_compact.gd","ground_clearance":.516,"half":Vector2(1.90,2.94),"height":1.60,"label":"Седан","cargo":false},
	"suv":{"model":"res://game/village_vehicle.gd","ground_clearance":.655,"half":Vector2(2.06,2.92),"height":2.10,"label":"Мошини кӯҳӣ","cargo":false},
	"utility_pickup":{"model":"res://game/rural_pickup.gd","ground_clearance":.68,"half":Vector2(1.99,3.16),"height":2.10,"label":"Пикап","cargo":true},
	"minibus":{"model":"res://game/passenger_minibus.gd","ground_clearance":.68,"half":Vector2(2.10,3.18),"height":2.44,"label":"Микроавтобус","cargo":false},
	"light_truck":{"model":"res://game/light_truck.gd","ground_clearance":.66,"half":Vector2(2.16,3.22),"height":2.35,"label":"Мошини боркаш","cargo":true}
}
const AREAS := {
	"sarband":"Сарбанд","lower_valley":"Водии поён","orchard":"Боғ",
	"bogiston":"Боғистон","meadow":"Чарогоҳ","chashmasor":"Чашмасор",
	"spring":"Чашма"
}
# Fixed X/Z in metres from the reviewed district. Nothing is generated around
# the player, added to traffic lanes, or a substitute for a missing mesh.
const BAYS := [
	{"id":"pool_sarband_01","kind":"sedan","site":"sarband","at":Vector2(-1,278),"yaw":-0.88,"paint":"silver"},
	{"id":"pool_sarband_02","kind":"minibus","site":"sarband","at":Vector2(-29,298),"yaw":-0.88,"paint":"white"},
	{"id":"pool_lower_01","kind":"hatchback","site":"lower_valley","at":Vector2(-121,445),"yaw":0.00,"paint":"gray"},
	{"id":"pool_lower_02","kind":"utility_pickup","site":"lower_valley","at":Vector2(-227,610),"yaw":-1.38,"paint":"beige"},
	{"id":"pool_bogiston_04","kind":"light_truck","site":"bogiston","at":Vector2(-267,759),"yaw":0.00,"paint":"white"},
	{"id":"pool_orchard_01","kind":"hatchback","site":"orchard","at":Vector2(-354,638),"yaw":-0.88,"paint":"white"},
	{"id":"pool_orchard_02","kind":"suv","site":"orchard","at":Vector2(-400,677),"yaw":0.00,"paint":"navy"},
	{"id":"pool_orchard_03","kind":"light_truck","site":"orchard","at":Vector2(-413,687),"yaw":1.57,"paint":"silver"},
	{"id":"pool_bogiston_01","kind":"sedan","site":"bogiston","at":Vector2(-242,756),"yaw":0.00,"paint":"white"},
	{"id":"pool_bogiston_02","kind":"hatchback","site":"bogiston","at":Vector2(-227,754),"yaw":1.57,"paint":"navy"},
	{"id":"pool_bogiston_03","kind":"minibus","site":"bogiston","at":Vector2(-262,841),"yaw":0.59,"paint":"beige"},
	{"id":"pool_meadow_01","kind":"hatchback","site":"meadow","at":Vector2(301,1328),"yaw":1.57,"paint":"silver"},
	{"id":"pool_meadow_02","kind":"utility_pickup","site":"meadow","at":Vector2(316,1332),"yaw":1.57,"paint":"gray"},
	{"id":"pool_chashma_01","kind":"sedan","site":"chashmasor","at":Vector2(291,1487),"yaw":0.00,"paint":"black"},
	{"id":"pool_chashma_02","kind":"sedan","site":"chashmasor","at":Vector2(260,1524),"yaw":0.00,"paint":"beige"},
	{"id":"pool_chashma_03","kind":"minibus","site":"chashmasor","at":Vector2(292,1572),"yaw":1.57,"paint":"white"},
	{"id":"pool_spring_01","kind":"suv","site":"spring","at":Vector2(353,1647),"yaw":1.57,"paint":"silver"}
]

static func available(bay:Dictionary)->bool:
	var model:String=TYPES[bay.kind].model
	return ResourceLoader.exists(model,"Script")

static func title(bay:Dictionary)->String:
	return "%s · %s"%[TYPES[bay.kind].label,AREAS[bay.site]]

static func specs()->Dictionary:
	var known:Array[Dictionary]=[]
	var revision:=1
	for bay in BAYS:
		if not available(bay):continue
		var spec:Dictionary=TYPES[bay.kind]
		var since:=2 if bay.kind=="light_truck" else 1
		known.append({
			"id":bay.id,"kind":bay.kind,"owner":OWNER,"home":"parking_"+bay.site,
			"at":bay.at,"yaw":bay.yaw,"since":since,"door_count":6,"cargo":spec.cargo,
			"default_access":true,"ground_clearance":spec.ground_clearance
		})
		revision=maxi(revision,since)
	return {"revision":revision,"definitions":known}

static func parking_point(bay:Dictionary)->Vector3:
	var at:Vector2=bay.at
	return Vector3(at.x,Rural.walk_height(at.x,at.y)+TYPES[bay.kind].ground_clearance,at.y)

static func clearance_samples(bay:Dictionary)->Array[Vector2]:
	var offsets:Array[Vector2]=[]
	var half:Vector2=TYPES[bay.kind].half
	var b:=Basis(Vector3.UP,bay.yaw)
	for x in [-half.x,0.0,half.x]:
		for z in [-half.y,0.0,half.y]:
			var d:=b*Vector3(x,0,z)
			offsets.append(bay.at+Vector2(d.x,d.z))
	return offsets

static func parking_metrics(bay:Dictionary)->Dictionary:
	var minimum:=INF
	var maximum:=-INF
	var setback:=INF
	var wet:=false
	var inside:=true
	for p in clearance_samples(bay):
		var road:=Rural.road_sample(p.x,p.y)
		var y:=Rural.height(p.x,p.y)
		minimum=minf(minimum,y)
		maximum=maxf(maximum,y)
		setback=minf(setback,road.x-road.z)
		wet=wet or is_finite(Rural.water_height(p.x,p.y))
		inside=inside and Rural.BOUNDS.grow(-6).has_point(p) and not Rural.LEGACY_BOUNDS.has_point(p)
	return {"spread":maximum-minimum,"setback":setback,"wet":wet,"inside":inside}
