extends SceneTree
## Export the live phone/map definitions, not a copy of town coordinates.
const Map = preload("res://game/phone_map.gd")
const R = preload("res://game/rural_layout.gd")

func normal(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR3, TYPE_VECTOR3I: return [v.x, v.z]
		TYPE_VECTOR2, TYPE_VECTOR2I: return [v.x, v.y]
		TYPE_RECT2, TYPE_RECT2I: return [v.position.x, v.position.y, v.size.x, v.size.y]
		TYPE_DICTIONARY:
			var d := {}
			for k in v:
				d[str(k)] = normal(v[k])
			return d
		TYPE_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
			var a := []
			for item in v:
				a.append(normal(item))
			return a
		TYPE_FLOAT, TYPE_INT, TYPE_STRING, TYPE_BOOL, TYPE_NIL: return v
		_: return str(v)

func _town() -> Dictionary:
	var d := {"places":[], "roads":[], "constants":{}}
	for site in R.VILLAGES:
		if site.id == "chashmasor":
			d["site"] = normal(site)
	for p in R.points():
		if str(p.id).begins_with("chashmasor") or str(p.id).begins_with("cha_home"): d["places"].append(normal(p))
	for road in R.ROADS:
		for p in road.points:
			if p.x > 200.0 and p.x < 360.0 and p.z>1450.0 and p.z<1610.0:
				d["roads"].append(normal(road))
				break
	var all:Dictionary = R.new().get_script().get_script_constant_map()
	for k in all:
		if str(k).begins_with("CHASH") or str(k).begins_with("TOWN") or str(k).contains("BAZAAR"):
			d["constants"][k] = normal(all[k])
	var heights := []
	for z in range(1460,1601,2):
		var row := []
		for x in range(214,347,2):
			row.append(snappedf(R.height(x,z),.001))
		heights.append(row)
	d["terrain"]={"x0":214,"z0":1460,"step":2,"samples":heights}
	return d

func _phone() -> Dictionary:
	var phone := Map.new()
	phone.points=R.points()
	phone.size=Vector2(393,891)
	phone.center=Vector2(R.CHASHMASOR_BAZAAR.road_link.x,R.CHASHMASOR_BAZAAR.road_link.z)
	var atlas := {"destinations":{}, "positive_x":[], "positive_z":[]}
	for p in phone.points:
		if p.id == "chashmasor":
			phone.player_position=p.position
	var center:Vector2=phone.world_to_map(phone.center)
	var dx:=phone.world_to_map(phone.center+Vector2(1,0))-center
	var dz:=phone.world_to_map(phone.center+Vector2(0,1))-center
	atlas.positive_x=[dx.x,dx.y]
	atlas.positive_z=[dz.x,dz.y]
	for p in phone.points:
		if p.get("kind","") not in Map.CIVIC_KINDS:continue
		var path:=phone._civic_path(p)
		var mets:=0.0
		var points:=[]
		for i in path.size():
			if i>0:mets+=path[i-1].distance_to(path[i])
			points.append([path[i].x,path[i].z])
		var size: Vector2 = Map.CIVIC_KINDS[p.kind].size
		atlas.destinations[p.kind]={"distance":mets, "points":points, "label":p.name, "footprint":[size.x,size.y]}
	phone.free()
	return atlas

func _init() -> void:
	var failures: Array[String] = []
	var records := {}
	for street in R.CHASHMASOR_STREETS:
		var samples:=0
		var off:=0
		var worst:=0.0
		var steep:=0.0
		var vertices = street.points
		for i in range(vertices.size()-1):
			var a:Vector3=vertices[i]
			var b:Vector3=vertices[i+1]
			var count:=ceili(a.distance_to(b)/.125)
			for j in count+1:
				var q:=a.lerp(b,float(j)/float(count))
				var s:=R.street_sample(q.x,q.z)
				var at:=R.height(q.x,q.z)
				if s.x>.002 or R.surface(q)!=&"gravel":
					off+=1
				worst=maxf(worst,absf(at-q.y))
				steep=maxf(steep,absf(R.normal(q.x,q.z).y-1.0))
				samples+=1
		records[street.id]={"samples":samples, "off_centre":off,"max_abs_grade_error":worst,"slope_peak":steep}
		if off>0: failures.append(str(street.id)+" mismatches live street sample")
	var total_samples := 0
	for w in R.CHASHMASOR_WALKS:
		var a:Vector2=w.front()
		var b:Vector2=w.back()
		var count:=ceili(a.distance_to(b)/.125)
		for j in count+1:
			var q:=a.lerp(b,float(j)/float(count))
			var at:=Vector3(q.x,R.height(q.x,q.y),q.y)
			if R.surface(at)!=&"gravel":
				failures.append("Pedestrian route not on graded surface at %s" % [at])
			total_samples+=1
	records['walks']={"samples":total_samples}
	var phone := _phone()
	var town := _town()
	var path_points := 0
	for kind in phone.destinations:
		var points: Array = phone.destinations[kind].points
		for i in range(points.size() - 1):
			var a:=Vector2(points[i][0],points[i][1])
			var b:=Vector2(points[i+1][0],points[i+1][1])
			var count:=ceili(a.distance_to(b)/.125)
			for j in count+1:
				var q:=a.lerp(b,float(j)/float(count))
				var at:=Vector3(q.x,R.height(q.x,q.y),q.y)
				if R.surface(at)!=&"gravel":
					failures.append("Unsurfaced phone approach at "+str(at)+" ("+str(kind)+")")
				path_points+=1
	records.phone={"links":phone.destinations.size(),"samples":path_points}
	var file:=FileAccess.open("res://source.json",FileAccess.WRITE)
	if not file:
		push_error("Could not save plan data.")
		quit(2)
		return
	file.store_string(JSON.stringify({"town":town, "phone":phone,"results":records,"failures":failures},"",true,false))
	file.close()
	for failure in failures.slice(0,4):
		push_error(failure)
	quit(0 if failures.is_empty() else 1)
