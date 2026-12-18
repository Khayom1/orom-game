extends SceneTree
const R=preload("res://game/rural_layout.gd")
func p3(p:Vector3)->Array:return [p.x,p.y,p.z]
func p2(p:Vector2)->Array:return [p.x,p.y]
func distance_to_chain(p:Vector2,chain:Array)->float:
	var result:=INF
	for i in range(chain.size()-1):
		var a:Vector3=chain[i]
		var b:Vector3=chain[i+1]
		var q:=Geometry2D.get_closest_point_to_segment(p,Vector2(a.x,a.z),Vector2(b.x,b.z))
		result=minf(result,p.distance_to(q))
	return result
func distance_to_network(p:Vector2)->float:
	var result:=INF
	for r:Dictionary in R.ROADS+R.CHASHMASOR_STREETS:
		result=minf(result,distance_to_chain(p,r.points))
	for site in R.VILLAGES:
		var d:Vector2=p-site.center
		var loop:=absf(Vector2(d.x,maxf(absf(d.y)-26.0,0.0)).length()-12.0)
		result=minf(result,loop)
	const S=preload("res://game/shore.gd")
	const V=preload("res://game/village_layout.gd")
	if R.LEGACY_BOUNDS.has_point(p):
		result=minf(result,minf(S.track_distance(p.x,p.y),V.road_distance(p.x,p.y)))
	return result
func _initialize():
	var js=JSON.parse_string(FileAccess.get_file_as_string("res://sample_requests.json"))
	var samples=[]
	var cells:=R.BOUNDS
	for pt:Array in js:
		var x:=float(pt[0])
		var z:=float(pt[1])
		if not cells.has_point(Vector2(x,z)):
			samples.append(null)
			continue
		var y:=R.height(x,z)
		var w:=R.water_height(x,z)
		var d:=distance_to_chain(Vector2(x,z),R.STREAM)
		var recorded_water:Variant=w if is_finite(w) else null
		samples.append({"y":y,"water_y":recorded_water,"stream_distance_m":d,"road_distance_m":distance_to_network(Vector2(x,z)),"surface":String(R.surface(Vector3(x,y,z)))})
	var roads={}
	for r:Dictionary in R.ROADS:
		var pts=[]
		for p:Vector3 in r.points:pts.append(p3(p))
		roads[r.id]=pts
	var preserved=[]
	for p:Dictionary in R.LANDMARKS:
		preserved.append({"id":p.id,"xz":p2(Vector2(p.position.x,p.position.z))})
	print("PANJ_CORRIDOR_RAW="+JSON.stringify({
		"samples":samples,"roads":roads,"preserved_landmarks":preserved,
		"bounds":[p2(R.BOUNDS.position),p2(R.BOUNDS.end)],
		"legacy_bounds":[p2(R.LEGACY_BOUNDS.position),p2(R.LEGACY_BOUNDS.end)]
	}))
	quit()
