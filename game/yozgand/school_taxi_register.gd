extends RefCounted
## Vehicles belong to stable game people, not the nearest player. No paid fare,
## survival resource or unrelated worker is invented by this timetable.
const Ownership:=preload("res://game/people/private_car_owners.gd")
const SHIFT_START:=340.
const SHIFT_END:=1150.
static func service_window(now:float)->bool:
	var minute:=fposmod(now,1440.)
	return minute>=SHIFT_START and minute<=SHIFT_END
const DRIVERS:=["p015_n03","p031_n01","p016_n01","p018_n02","p037_n02","bahrom","cha_somon","p010_n02","bog_said","p032_n01"]
const SEATS:=[Vector3(.355,.38,.005),Vector3(-.385,.40,.62),Vector3(0,.40,.62),Vector3(.385,.40,.62)]
const PURPOSES:={"p019_n03":"school","p016_n05":"school","p016_n02":"pharmacy","p019_n01":"seller","bog_rustam":"seller","family_02_n01":"shopping","p021_n02":"shopping","p021_n01":"shopping"}
const YH=preload("res://world/yozgand/family_sites.json")
const DH=preload("res://world/dehbaland/house_sites.json")
const FOOTWAYS=preload("res://game/yozgand/school_taxi_footways.json")
## Front passenger seat is an adult-only place. Never infer seat safety from
## passenger order: age/role and actual free slot both matter.
static func allowed_seat(row:Dictionary,slot:int)->bool:
	if slot<0 or slot>=SEATS.size():return false
	var minor:bool=int(row.get("age",0))<18 or row.get("category","") in ["student","pre_school"]
	return slot>0 or not minor
const MINIBUS_DRIVER:="p020_n02"
const MINIBUS_PUPILS:=["p019_n03","p016_n05","family_03_n02","p018_n05","p017_n03","p017_n04"]
static func school_minibus_rider(id:String)->bool:return id in MINIBUS_PUPILS
static func school_minibus_driver(id:String)->bool:return id==MINIBUS_DRIVER
static func purpose(id:String)->String:return PURPOSES.get(id,"shopping")
static func manifest(rows:Dictionary,day:int)->Array:
	var out:Array=[[],[]]
	var workday:=posmod(day,7)<5
	var list:=["p019_n03","p016_n05","p016_n02","bog_rustam","p019_n01"] if workday else []
	# Market errands come only from the actual household calendar in
	# SchoolTaxiService.scheduled_trip, never an invented dawn booking.
	for id:String in list:
		if Ownership.owns_car(id) or id in DRIVERS or not rows.has(id):continue
		var p:Dictionary=rows[id]
		if PURPOSES[id]=="school" and (p.school!="panj_town_existing" or p.shift!="morning"):continue
		if out[0].size()<SEATS.size():out[0].append(id)
		elif out[1].size()<SEATS.size():out[1].append(id)
	return out
static func house_path(p:Dictionary,curb:Vector3)->PackedVector3Array:
	var arr:Array=YH.data.placements if p.village=="yozgand" else DH.data.sites
	var path:=PackedVector3Array()
	for h:Dictionary in arr:
		if h.address!=p.address:continue
		for pair:Array in [h.gate_xz,h.get("road_edge_xz",h.get("road_join_xz",[]))]:
			path.append(Vector3(pair[0],0.,pair[1]))
		break
	if path.is_empty():return path
	match int(p.address):
		122:
			path.append(Vector3(-241.,0.,118.));path.append(Vector3(-223.9,0.,225.7))
			path.append(Vector3(-217.5,0.,269.));path.append(Vector3(-207.8,0.,337.2))
		132,135:path.append(Vector3(-207.8,0.,337.2))
		141:
			path.append(Vector3(-191.,0.,483.));path.append(Vector3(-214.7,0.,347.6))
			path.append(Vector3(-214.,0.,339.));path.append(Vector3(-207.8,0.,337.2))
		145:
			path.append(Vector3(-254.5,0.,347.3));path.append(Vector3(-219.,0.,339.8))
			path.append(Vector3(-207.8,0.,337.2))
		_:
			if not FOOTWAYS.data.has(str(int(p.address))):return PackedVector3Array()
			for q:Array in FOOTWAYS.data[str(int(p.address))]:
				var v:=Vector3(q[0],0,q[1])
				if path[-1].distance_to(v)>.4:path.append(v)
	path.append(Vector3(curb.x,0,curb.z));return path
static func panj_path(town:Node3D,curb:Vector3,purpose:String)->PackedVector3Array:
	var out:=PackedVector3Array([curb])
	match purpose:
		"school":
			for v:Vector2 in [Vector2(-16.,-41.0),Vector2(-21.9,-42.)]:out.append(town.to_global(Vector3(v.x,0,v.y)))
		"pharmacy":
			for v:Vector2 in [Vector2(-16.1,-45.),Vector2(-16.5,-61.),Vector2(-13.9,-68.),Vector2(-10.5,-72.),Vector2(-8.5,-75.),Vector2(-6.8,-76.),Vector2(-2.,-77.),Vector2(-2.,-88.),Vector2(-10.25,-88.1),Vector2(-10.25,-84.2)]:out.append(town.to_global(Vector3(v.x,0,v.y)))
		_:
			for v:Vector2 in [Vector2(-12.,-40.4),Vector2(-6.,-41.7),Vector2(.15,-42.2),Vector2(.15,-45.),Vector2(.8,-48.1)]:out.append(town.to_global(Vector3(v.x,0,v.y)))
	return out
