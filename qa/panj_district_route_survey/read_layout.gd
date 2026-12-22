extends SceneTree
const R=preload("res://game/rural_layout.gd")
func p3(p:Vector3)->Array:return [p.x,p.y,p.z]
func p2(p:Vector2)->Array:return [p.x,p.y]
const S=preload("res://game/shore.gd")
const V=preload("res://game/village_layout.gd")
func ground(p:Vector2)->Vector3:return Vector3(p.x,S.height(p.x,p.y),p.y)
func straight(points:Array[Vector2],destination:Vector2)->void:
	var origin:=points.back() as Vector2
	var steps:=maxi(1,ceili(origin.distance_to(destination)/0.25))
	for j in range(1,steps+1):points.append(origin.lerp(destination,float(j)/steps))
func arc(points:Array[Vector2],center:Vector2,r:float,a:float,b:float)->void:
	var steps:=maxi(1,ceili(absf(b-a)*r/0.25))
	for j in range(1,steps+1):points.append(center+r*Vector2.from_angle(lerpf(a,b,float(j)/steps)))
func shore_route(side:float)->Dictionary:
	var c:Vector2=V.CENTER
	var r:float=V.ROAD_RADIUS
	var v:float=V.ROAD_END
	var t:float=S.TRACK_Z
	var tr:float=S.TRACK_RADIUS
	var te:float=S.TRACK_END
	var points:Array[Vector2]=[Vector2(0,194)]
	straight(points,c+Vector2(0,v+r))
	arc(points,c+Vector2(0,v),r,PI/2,0 if side>0 else PI)
	straight(points,c+Vector2(side*r,-v))
	arc(points,c+Vector2(0,-v),r,0 if side>0 else PI,-PI/2 if side>0 else 3*PI/2)
	straight(points,Vector2(0,t+tr))
	straight(points,Vector2(side*te,t+tr))
	arc(points,Vector2(side*te,t),tr,PI/2,-PI/2 if side>0 else 3*PI/2)
	straight(points,Vector2(0,t-tr))
	var total:=0.0
	var max_road_distance:=0.0
	for i in range(1,points.size()):
		var pt:=points[i]
		total+=ground(points[i-1]).distance_to(ground(pt))
		max_road_distance=maxf(max_road_distance,minf(S.track_distance(pt.x,pt.y),V.road_distance(pt.x,pt.y)))
	return {"length_m":total,"end_xz":p2(points.back()),"sample_count":points.size(),"max_distance_from_finished_gravel_center_m":max_road_distance}
func _initialize():
	var road_rows=[]
	for r:Dictionary in R.ROADS+R.CHASHMASOR_STREETS:
		var ps=[]
		for p:Vector3 in r.points:ps.append(p3(p))
		road_rows.append({"id":r.id,"half_width":r.width,"points":ps})
	var hub={}
	for v:Dictionary in R.VILLAGES:
		if v.id=="chashmasor":hub={"site_id":v.id,"center_xz":p2(v.center),"level":v.level}
	var d={"roads":road_rows,"legacy_loop_half_paths":[shore_route(-1.0),shore_route(1.0)],"bounds_min":p2(R.BOUNDS.position),"bounds_max":p2(R.BOUNDS.end),"hub":hub,
		"school":p3(R.CHASHMASOR_SCHOOL.position),"school_bypass":p3(R.CHASHMASOR_SCHOOL.road_link),
		"hospital":p3(R.CHASHMASOR_HOSPITAL.position),"bazaar":p3(R.CHASHMASOR_BAZAAR.position)}
	print("OROM_ROUTE_JSON="+JSON.stringify(d))
	quit()
