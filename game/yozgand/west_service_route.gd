extends RefCounted
## Trace a loop on seven existing source-road spans. No full village dataset
## copied: origin, branches and the RB08 exchange come from the map in use.
## Construction rejects mismatched source geometry; never cut across a plot.
const ORIGINAL := preload("res://game/yozgand/yozgand.json")
const SPANS := [
	["osm:377212634:0",Vector2(-271.41,-20.63),Vector2(-313.74,-4.69)],
	["west:377212634",Vector2(-313.74,-4.69),Vector2(-420.79,43.45)],
	["west:377212651",Vector2(-420.79,43.45),Vector2(-517.68,273.20)],
	["west:377212629",Vector2(-517.68,273.20),Vector2(-433.22,429.63)],
	["west:666756977",Vector2(-433.22,429.63),Vector2(-256.97,351.23)],
	["osm:666756977:0",Vector2(-256.97,351.23),Vector2(-212.54,341.54)],
	["osm:377422928:0",Vector2(-212.54,341.54),Vector2(-271.41,-20.63)],
]
const HUB := Vector2(-246.4,114.95) # RB08 / existing village bus street.
const WEST_CURB := Vector2(-411.,178.)
const FARM_CURB := Vector2(-457.,370.)
var road:=Curve3D.new()
var origin:=0.
var stops:Dictionary
var support:Callable
var traced_count:=0
var world:Node3D
var _meters:=0.
var merge_station:=0.
var merge_pose:=Transform3D.IDENTITY
var crossing_offsets:=PackedFloat32Array()

func _lookup(points:Array,p:Vector2)->int:
	for i in points.size():
		if Vector2(points[i][0],points[i][1]).distance_squared_to(p)<.13*.13:return i
	return -1

func _push2(samples:PackedVector2Array,p:Vector2)->void:
	if samples.is_empty() or samples[-1].distance_to(p)>.035:samples.append(p)

func build(district:Node3D,extension:Node)->bool:
	if not is_instance_valid(extension) or not is_instance_valid(district):return false
	if not ("DATA" in extension) or not extension.DATA.data.get("roads",[]) is Array:return false
	var all:Dictionary={}
	for r:Dictionary in ORIGINAL.data.roads:all[r.id]=r
	for r:Dictionary in extension.DATA.data.roads:all[r.id]=r
	var nodes:=PackedVector2Array()
	for sec:Array in SPANS:
		if not all.has(sec[0]):return false
		var points:Array=all[sec[0]].points
		var a:=_lookup(points,sec[1]);var b:=_lookup(points,sec[2])
		if a<0 or b<0 or a==b:return false
		var inc:=1 if b>a else -1
		for i in range(a,b+inc,inc):_push2(nodes,Vector2(points[i][0],points[i][1]))
		traced_count+=1
	if nodes.size()<12 or nodes[0].distance_to(nodes[-1])>.05:return false
	nodes.resize(nodes.size()-1)
	world=district;support=Callable(world,"height_local")
	# Trim at most 3.0 m per corner instead of smoothing a fixed percentage
	# of these long rural spans. Control tangents stay inside the junction.
	var fine:=PackedVector2Array()
	for i in nodes.size():
		var p:=nodes[i];var a:=nodes[posmod(i-1,nodes.size())];var b:=nodes[(i+1)%nodes.size()]
		var cut:=minf(3.0,minf(p.distance_to(a),p.distance_to(b))*.18)
		var e:=p+(a-p).normalized()*cut;var f:=p+(b-p).normalized()*cut
		for j in 7:
			var t:=float(j)/6.
			_push2(fine,e.lerp(p,t).lerp(p.lerp(f,t),t))
	# Drive on the right side, inside the physical road, with smooth curbside
	# positioning at the primary-road interface. No inward diagonal shortcuts.
	var lane:=PackedVector2Array()
	for i in fine.size():
		var p:=fine[i];var a:=fine[posmod(i-1,fine.size())];var b:=fine[(i+1)%fine.size()]
		var heading:=((p-a).normalized()+(b-p).normalized()).normalized()
		var edge:=Vector2(-heading.y,heading.x)
		var foot:=Geometry2D.get_closest_point_to_segment(p,SPANS[-1][1],SPANS[-1][2])
		var gap:=p.distance_to(foot)
		var offset:=lerpf(1.25,1.70,1.-smoothstep(1.,11.,gap))
		lane.append(p+edge*offset)
	road.bake_interval=1.0
	for i in lane.size():
		var a:=lane[i];var b:=lane[(i+1)%lane.size()]
		var n:=maxi(1,ceili(a.distance_to(b)/4.0))
		for j in n:
			var p:=a.lerp(b,float(j)/n);var y:float=support.call(p.x,p.y)
			if not is_finite(y):return false
			road.add_point(Vector3(p.x,y+.106,p.y))
	road.add_point(road.get_point_position(0))
	_meters=road.get_baked_length()
	if _meters<900 or _meters>1750:return false
	origin=_closest(HUB)
	var intersection:Vector2=SPANS[-1][1]
	merge_station=fposmod(_closest(intersection)-4.8-origin,_meters)
	var w:=Vector3(intersection.x,support.call(intersection.x,intersection.y),intersection.y)
	var highway:Vector2=HUB-intersection
	merge_pose=Transform3D(Basis.looking_at(Vector3(highway.x,0,highway.y).normalized(),Vector3.UP),w+Vector3.UP*.94)
	var next:Array=[]
	for pair in [[&"west_homes",WEST_CURB,8.],[&"field_gate",FARM_CURB,7.]]:
		next.append({"key":pair[0],"offset":fposmod(_closest(pair[1])-origin,_meters),"dwell":pair[2]})
	next.sort_custom(func(a,b):return a.offset<b.offset)
	next.append({"key":&"highway_transfer","offset":_meters,"dwell":3.})
	stops={"origin":origin,"length":_meters,"stops":next}
	return true

func _closest(p:Vector2)->float:
	var y:float=support.call(p.x,p.y)
	return road.get_closest_offset(Vector3(p.x,y+.106,p.y))

func pose(s:float)->Transform3D:
	var m:=fposmod(s,_meters)
	var p:=road.sample_baked(m)
	var a:=road.sample_baked(fposmod(m-1.,_meters))
	var b:=road.sample_baked(fposmod(m+1.,_meters))
	return Transform3D(Basis.looking_at((b-a).normalized(),Vector3.UP),p)
