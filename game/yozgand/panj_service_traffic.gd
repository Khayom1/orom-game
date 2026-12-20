extends Node
## Panj's Solo civic transit dispatcher. Three working routes share two active
## service slots, one close vehicle skin and the existing taxi's public loop.
## Every other district and off-hours keep zero service bodies or rigs.
const Table := preload("res://game/yozgand/panj_service_timetable.gd")
const Car := preload("res://game/yozgand/panj_service_car.gd")
const Rural := preload("res://game/rural_layout.gd")
const MAX_CARS := 2
const NEAR_RADIUS := 16.
const FAR_LOD := 22.
const LOAD_RADIUS := 104.
const UNLOAD_RADIUS := 134.
var guide:Node
var cars:Dictionary={}
var trips:Dictionary={}
var plans:Dictionary={}
var crossings:=PackedFloat32Array()
var deployment_count:=0
var peak_live:=0
var peak_detailed:=0
var _scan:=0.
var _in_range:=false

func setup(taxi:Node)->void:
	guide=taxi
	crossings=_crossings()
	for key:StringName in Table.ROLES:
		plans[key]=Table.service_plan(key,guide.road)

func _crossings()->PackedFloat32Array:
	# Intersections with existing drawn *crosswalk segments*, not invented
	# crosswalks at every waypoint. Exclude the longitudinal pedestrian spine.
	var result:=PackedFloat32Array()
	var knots:PackedVector3Array=guide.road.get_baked_points()
	for line:Array in Rural.CHASHMASOR_WALKS:
		var a:Vector2=line[0];var b:Vector2=line[1]
		if absf(a.x-b.x)<.5:continue
		var base:Vector3=guide.town.LEGACY_ARRIVAL
		a-=Vector2(base.x,base.z);b-=Vector2(base.x,base.z)
		for i in range(1,knots.size()):
			var s:=Vector2(knots[i-1].x,knots[i-1].z);var e:=Vector2(knots[i].x,knots[i].z)
			var intersection:Variant=Geometry2D.segment_intersects_segment(a,b,s,e)
			if intersection==null:continue
			var p:Vector2=intersection
			var offset:float=guide.road.get_closest_offset(Vector3(p.x,0,p.y))
			var duplicate:=false
			for existing:float in result:
				if absf(existing-offset)<2.:duplicate=true;break
			if not duplicate:result.append(offset)
	result.sort()
	return result

func _physics_process(dt:float)->void:
	if not is_instance_valid(guide) or not is_instance_valid(guide.visit) or not guide.visit.active():return
	if guide.visit._app_paused or not guide.visit._app_focused:return
	if guide.visit.visit_controls.menu_open and not guide.has_method("shared_service_clock"):return
	_scan-=dt
	if _scan<=0.:
		_scan=.32 if _in_range else .70
		_poll()
	if not _in_range:return
	for role:StringName in cars:cars[role].tick(dt)

func _poll()->void:
	if not is_instance_valid(guide.town) or not guide.town.built or guide.visit.fleet.visual==null:return
	var pos:Vector3=guide.visit.visitor.global_position
	var d:float=pos.distance_squared_to(guide.town.to_global(guide.CENTRE))
	if guide.has_method("nearest_interest2"):d=guide.nearest_interest2(guide.town.to_global(guide.CENTRE))
	if d>UNLOAD_RADIUS*UNLOAD_RADIUS:
		for key:StringName in cars.keys():
			# A partial departed run is not marked complete. Its offscreen
			# abstract position can be recovered on the next approach.
			var car:RefCounted=cars[key]
			if car.complete:trips[key]=car.departure
			car.release()
		cars.clear();_in_range=false;return
	if not _in_range and d>=LOAD_RADIUS*LOAD_RADIUS:return
	_in_range=true
	var close_role:StringName=&""
	var nearest:=NEAR_RADIUS*NEAR_RADIUS
	var incumbent:StringName=&""
	for key:StringName in cars.keys():
		var car:RefCounted=cars[key]
		var gap:float=pos.distance_squared_to(car.body.global_position)
		var visible_to_any:float=guide.nearest_interest2(car.body.global_position) if guide.has_method("nearest_interest2") else gap
		if car.complete and (visible_to_any>70.*70. or visible_to_any>19.*19. and not _seen(car.body.global_position)):
			trips[key]=car.departure
			car.release();cars.erase(key);continue
		if car.near_model and gap<FAR_LOD*FAR_LOD:incumbent=key
		if gap<nearest:nearest=gap;close_role=key
	# Hysteresis: no repeated replacement of shared close mesh/driver when
	# walking along two queued cars near the range threshold.
	if not incumbent.is_empty():close_role=incumbent
	var detailed:=0
	for key:StringName in cars:
		var car:RefCounted=cars[key]
		car.set_detail(key==close_role)
		if car.near_model:detailed+=1
	peak_detailed=maxi(peak_detailed,detailed)
	if cars.size()>=MAX_CARS:return
	var minute:int=guide.clock.now()
	for key:StringName in Table.ROLES:
		if cars.has(key):continue
		var w:=Table.window(key,minute)
		if w.x<0 or int(trips.get(key,-1))==w.x:continue
		var car:=Car.new()
		if car.start(guide,key,w,plans[key],crossings):
			cars[key]=car;deployment_count+=1;peak_live=maxi(peak_live,cars.size())
			# At most one GLTF instantiation per poll, no simultaneous burst.
			break
		if car.complete:trips[key]=w.x

func _seen(feet:Vector3)->bool:
	var director:Node=guide.visit.world.get_node_or_null("DistrictMarketLife")
	return is_instance_valid(director) and director._watched(feet)

func live_snapshot()->Array:
	var out:Array=[]
	for role:StringName in Table.ROLES:
		if cars.has(role):out.append(cars[role].snapshot())
	return out

func clear_services()->void:
	for key:StringName in cars:cars[key].release()
	cars.clear();_in_range=false

func _exit_tree()->void:clear_services()
