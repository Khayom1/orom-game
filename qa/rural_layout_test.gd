extends SceneTree
const Rural=preload("res://game/rural_layout.gd")
const Shore=preload("res://game/shore.gd")
var checks: Array[Dictionary]=[]
func _initialize() -> void: run.call_deferred()
func check(label: String,passed: bool,detail: Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func run() -> void:
	check("continuous metre-scale district includes the entire original footprint",
		Rural.PREVIOUS_DISTRICT==Rect2(-768,-24,1536,2048)
		and Rural.BOUNDS==Rect2(-768,-24,1536,2176) and Rural.BOUNDS.encloses(Rural.PREVIOUS_DISTRICT))
	var same:=true
	for x in [-80,-15,-5,0,5,12,80]:
		for z in [-20,0,7,15,21,44,74,132,174]: same=same and is_equal_approx(Rural.height(x,z),Shore.height(x,z))
	check("old shoreline and lived-in village retain source geometry",same)
	var road_length:=0.0
	var highest_grade:=0.0
	var max_error:=0.0
	for road in Rural.BASE_ROADS:
		for i in range(road.points.size()-1):
			var a: Vector3=road.points[i];var b: Vector3=road.points[i+1]
			var distance:=Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))
			road_length+=distance
			highest_grade=maxf(highest_grade,absf(a.y-b.y)/distance)
			for step in 11:
				var at:=a.lerp(b,float(step)/10.0)
				if at.z>216: max_error=maxf(max_error,absf(Rural.walk_height(at.x,at.z)-at.y))
	check("roads connect named destinations over two kilometres",road_length>2400,road_length)
	check("surveyed grades remain driveable without scaled geometry",highest_grade<0.15,highest_grade)
	check("all surveyed road centres meet actual ground",max_error<.16,max_error)
	var seam:=0.0
	for x in range(-120,121,8): seam=maxf(seam,absf(Rural.height(x,216.001)-Shore.height(x,216)))
	for z in range(-24,217,8):
		seam=maxf(seam,absf(Rural.height(-120.001,z)-Shore.height(-120,z)))
		seam=maxf(seam,absf(Rural.height(120.001,z)-Shore.height(120,z)))
	check("original terrain edge has no height discontinuity",seam<.05,seam)
	var crossings:=true
	for definition:Dictionary in Rural.BRIDGES:
		var at:Vector3=definition.center;var water:=Rural.water_height(at.x,at.z)
		crossings=crossings and is_finite(water) and Rural.height(at.x,at.z)<water-.25 and Rural.bridge_deck(at.x,at.z)>water+1
	check("all three real road crossings preserve open water under supported decks",Rural.BRIDGES.size()==3 and crossings)
	check("continuous mountain stream reaches the actual lake footprint",Rural.water_height(234,-24)==0 and Rural.height(234,-24)<-.25)
	check("water provider rejects dry and nonfinite positions without inventing sea level",not is_finite(Rural.water_height(400,1600)) and not is_finite(Rural.water_height(NAN,0)))
	var homes:=0;var ids: Dictionary={};var unique:=true
	for place in Rural.points():
		unique=unique and not ids.has(place.id) and Rural.contains_position(place.position)
		ids[place.id]=true
	for site in Rural.VILLAGES: homes+=site.homes.size()
	check("six new homes and all map destinations have stable unique validIDs",homes==6 and unique,ids.size())
	var route:=Rural.road_path(Vector3(0,7.2,216),Vector3(505,109,1770))
	var route_length:=0.0
	for i in range(route.size()-1): route_length+=route[i].distance_to(route[i+1])
	check("phone route follows surveyed connected valley and spring roads",route.size()>12 and route_length>1700,route_length)
	var short:=Rural.road_path(Vector3(-205,26,600),Vector3(-207,26,610))
	var short_length:=0.0
	for i in range(short.size()-1): short_length+=short[i].distance_to(short[i+1])
	check("same road segment navigation does not detour to distant junction",short_length<45,short_length)
	check("nonfinite and out-of-world positions are rejected",not Rural.contains_position(Vector3(INF,0,0)) and not Rural.contains_position(Vector3(0,0,9000)) and Rural.contains_position(Vector3(280,92,1530)))
	var passed:=checks.all(func(c):return c.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/rural-layout.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"passed":passed},"\t"));file.close()
	print("OROM_RURAL_LAYOUT_OK "+str(checks.size()) if passed else "OROM_RURAL_LAYOUT_FAILED")
	quit(0 if passed else 1)
