extends Node3D
## Local reflections from actual stationary geometry at the inhabited hubs,
## Dehbaland and the open corridor; not a copy of the camera view.
## Only one stationary engine probe is resident.
## At driving speed retain the regional radiance and ease out of local captures; at a slower
## roadside pace a fixed section samples nearby real terrain, trees and electricity poles.
## Culling mask contains only the authored scenery; moving people, wheels,
## held phone, traffic and particles never leave ghosts in a captured cube.
const STATIC_CAPTURE_MASK := 1<<16 # Secondary visibility bit; normal main-camera layer 1 is preserved.
const WARM_M := 57.0
const RELEASE_M := 71.0
const FADE_INNER_M := 42.0
const FADE_OUTER_M := 67.0
const FADE_SECONDS := .85
const CAPTURE_SETTLE_FRAMES := 10
const MOTION_HOLD_SECONDS := 1.25
const TRAVEL_SPEED_MPS := 3.0
const CAPTURE_RANGE_M := 115.0
const SCAN_BUDGET := 96
const VILLAGE_ROOTS := ["RoadsFieldsAndRills","ExteriorOnlyBuildings","CivicDestinations","TwentyEnterableFamilyHomes","OrchardsCourtyardsAndTreeLines","WesternNeighborhood","NeighborhoodShadeAndPlanting","YozgandStreetCourts"]
const PANJ_ROOTS := ["PanjCivicArrival/PanjPublicRealm","PanjCivicArrival/CivicPad","PanjMappedQuarter","NeighborhoodShadeAndPlanting","MappedRoadsideContext"]
const ROUTE_ROOTS := ["YozgandToPanjRealRoad","MappedRoadsideContext","DocumentedWaterPoints"]
const HILL_ROOTS := ["DehbalandHouseholds","WesternNeighborhood","NeighborhoodShadeAndPlanting","RoadsFieldsAndRills","OrchardsCourtyardsAndTreeLines"]
const HILL_SITES := preload("res://world/dehbaland/house_sites.json")
const ROUTE_DWELL_FRAMES := 60
const ROUTE_DWELL_M := 9.
var _dwell_from := -1
var _dwell_pos := Vector3.INF
var _freeway_ready := false
var land:Node3D
var probe:ReflectionProbe
var _region := ""
var _period := -1
var _wet_class:=0
var _centre := Vector3.INF
var _pending:Array[WeakRef] = []
var _tagged:Array[WeakRef] = []
var captures := 0
var tagged_count := 0
var _geometry_count:=0
var _retry_frame:=0
var _retiring:=false
var _capture_process_frame:=0
var _motion_hold:=0.0

func setup(world:Node3D)->void:
	land=world

func _horizontal_squared(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length_squared()

func _candidate(at:Vector3)->Dictionary:
	var origin:Vector3=land.arrival_marker()+Vector3.UP*1.65
	var best:Dictionary={}
	if _horizontal_squared(at,origin)<=WARM_M*WARM_M:
		best={"zone":"village","at":origin,"roots":VILLAGE_ROOTS,"size":Vector3(88.,22.,84.),"yaw":0.}
	var site:=land.get("panj") as Node3D
	if is_instance_valid(site) and bool(site.get("built")):
		# Actual public visitor lane beside the marked parking, not an invented
		# camera room or a probe inside the BMW. Site-local coordinate system.
		var centre:=site.to_global(Vector3(29.25,1.65,-86.2))
		if _horizontal_squared(at,centre)<=WARM_M*WARM_M and (best.is_empty() or _horizontal_squared(at,centre)<_horizontal_squared(at,best.at)):
			best={"zone":"panj","at":centre,"roots":PANJ_ROOTS,"size":Vector3(100.,22.,92.),"yaw":site.global_rotation.y}
	if not best.is_empty():return best
	# Actual front-road positions recorded by the six house assets. Pick the
	# road, not the centre of a private house or a terrain bounding box.
	var hills:=land.get_node_or_null("DehbalandHouseholds")
	if is_instance_valid(hills):
		var nearest_d:=INF
		var waiting_for_house:=false
		for row:Dictionary in HILL_SITES.data.sites:
			var edge:Array=row.road_edge_xz
			var ds:=Vector2(at.x,at.z).distance_squared_to(Vector2(edge[0],edge[1]))
			if ds<53.*53. and ds<nearest_d:
				# Assets stream asynchronously: a cubemap is immutable once
				# captured. Never capture an as-yet empty property.
				if not hills.active.has(int(row.address)):
					waiting_for_house=true
					continue
				nearest_d=ds
				best={"zone":"dehbaland","at":Vector3(edge[0],land.height_local(edge[0],edge[1])+1.65,edge[1]),"roots":HILL_ROOTS,"size":Vector3(120.,30.,120.),"yaw":0.}
		if best.is_empty() and waiting_for_house:return {}
	if not best.is_empty() or not _freeway_ready:return best
	var road:=land.get_node_or_null("YozgandToPanjRealRoad")
	if not is_instance_valid(road):return {}
	var trace:Vector3=road.nearest(Vector2(at.x,at.z))
	if not trace.is_finite() or trace.z>36. or absf(at.y-trace.y)>13.:return {}
	# Quantization anchors the capture in world space, not to the driver's
	# camera, and preserves the profile height of the actual road.
	var station:=clampf(snappedf(trace.x,64.),0.,road.length_m)
	var anchor:Vector3=road.point_at(station)
	return {"zone":"road","at":anchor+Vector3.UP*2.2,"roots":ROUTE_ROOTS,"size":Vector3(142.,34.,142.),"yaw":0.}

func _update_road_dwell(at:Vector3,frame:int)->void:
	if _dwell_from<0 or _horizontal_squared(at,_dwell_pos)>ROUTE_DWELL_M*ROUTE_DWELL_M:
		_dwell_pos=at;_dwell_from=frame;_freeway_ready=false
	else:
		_freeway_ready=frame-_dwell_from>=ROUTE_DWELL_FRAMES

func tick(at:Vector3,period:int,wetness:=0.0,delta:=1./60.,travel_speed:=0.0)->void:
	if not at.is_finite() or not is_instance_valid(land):return
	delta=clampf(delta,0.,.1)
	_motion_hold=MOTION_HOLD_SECONDS if travel_speed>TRAVEL_SPEED_MPS else maxf(0.,_motion_hold-delta)
	var wet:=1 if wetness>=.72 else 0 if wetness<=.08 else _wet_class
	var distance:=sqrt(_horizontal_squared(at,_centre)) if _centre.is_finite() else INF
	if not _region.is_empty() and (period<0 or period!=_period or wet!=_wet_class or distance>RELEASE_M):
		_retiring=true
	_wet_class=wet
	if is_instance_valid(probe):
		# Do not let a local capture replace the global warm diffuse grade.
		# Keep a smoothly weighted reflection during travel and ramp to
		# zero BEFORE dropping the local cubemap. A true distant teleport
		# cannot see this volume; it can safely retire immediately.
		if distance>RELEASE_M+CAPTURE_RANGE_M:
			clear()
		else:
			var prepared:=Engine.get_process_frames()-_capture_process_frame>=CAPTURE_SETTLE_FRAMES
			var weight:=0. if _retiring or not prepared else 1.-smoothstep(FADE_INNER_M,FADE_OUTER_M,distance)
			var next:=move_toward(probe.intensity,weight,delta/FADE_SECONDS)
			if not is_equal_approx(probe.intensity,next):probe.intensity=next
			if _retiring and probe.intensity<=.0001:clear()
			else:return
	elif _retiring:
		clear()
	if period<0:return
	# Do not introduce a six-face/shadow capture during a moving drive.
	# The fixed regional sky radiance remains active at all speeds.
	if _motion_hold>0.:
		if not _region.is_empty():clear()
		return
	if _region.is_empty():
		var frame:=Engine.get_physics_frames()
		if frame<_retry_frame:return
		_update_road_dwell(at,frame)
		var rec:=_candidate(at)
		if rec.is_empty():_retry_frame=Engine.get_physics_frames()+30;return
		_region=rec.zone;_period=period;_centre=rec.at
		# Create the node only after bounded root traversal; capture cannot
		# begin on a partially tagged collection of scenery.
		_capture_size=rec.size;_capture_yaw=rec.yaw
		for path:String in rec.roots:
			var top:=land.get_node_or_null(path)
			if is_instance_valid(top):_pending.append(weakref(top))
		if _pending.is_empty():clear();_retry_frame=Engine.get_physics_frames()+60;return
		for n:Node in get_viewport().get_children():
			if n is DirectionalLight3D:_tag_light(n)
	if is_instance_valid(probe):return
	for i in mini(SCAN_BUDGET,_pending.size()):
		var item:=(_pending.pop_back() as WeakRef).get_ref() as Node
		if not is_instance_valid(item) or item.is_queued_for_deletion():continue
		if item is CharacterBody3D or item is RigidBody3D or item is AnimatableBody3D or item is GPUParticles3D or item is CPUParticles3D:continue
		# Collision support, anchors and UI cannot contribute reflected pixels.
		if item is CollisionShape3D or item is Area3D or item is Control:continue
		for child:Node in item.get_children():_pending.append(weakref(child))
		if item is Light3D:
			if _horizontal_squared(item.global_position,_centre)<CAPTURE_RANGE_M*CAPTURE_RANGE_M:_tag_light(item)
			continue
		if not item is MeshInstance3D and not item is MultiMeshInstance3D:continue
		var geo:=item as GeometryInstance3D
		if geo.layers!=1 or not geo.is_visible_in_tree():continue
		if item is MeshInstance3D and (item.mesh==null or item.skin!=null):continue
		if item is MultiMeshInstance3D and item.multimesh==null:continue
		var bounds:=geo.global_transform*geo.get_aabb()
		var nearest:=_centre.clamp(bounds.position,bounds.end)
		if nearest.distance_squared_to(_centre)>CAPTURE_RANGE_M*CAPTURE_RANGE_M:continue
		geo.layers|=STATIC_CAPTURE_MASK
		_tagged.append(weakref(geo))
		_geometry_count+=1
	if not _pending.is_empty():return
	if _geometry_count==0:clear();_retry_frame=Engine.get_physics_frames()+60;return
	tagged_count=_tagged.size()
	# Official Mobile probe path, parallax-corrected local volumes.
	# One native capture and subsequent roughness filtering; no UPDATE_ALWAYS loop.
	probe=ReflectionProbe.new()
	probe.name="StationaryDistrictReflection"
	probe.position=to_local(_centre)
	probe.rotation.y=_capture_yaw
	probe.size=_capture_size
	probe.blend_distance=15. if _region=="road" or _region=="dehbaland" else 8.
	probe.box_projection=true
	probe.max_distance=CAPTURE_RANGE_M
	probe.enable_shadows=true
	probe.update_mode=ReflectionProbe.UPDATE_ONCE
	probe.cull_mask=STATIC_CAPTURE_MASK
	probe.reflection_mask=1
	probe.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
	probe.intensity=0.
	_capture_process_frame=Engine.get_process_frames()
	add_child(probe)
	captures+=1

func _tag_light(light:Light3D)->void:
	if light.layers==1:
		light.layers|=STATIC_CAPTURE_MASK
		_tagged.append(weakref(light))

var _capture_size:=Vector3.ZERO
var _capture_yaw:=0.

func clear()->void:
	if is_instance_valid(probe):
		probe.hide()
		remove_child(probe)
		probe.queue_free()
	probe=null
	for ref:WeakRef in _tagged:
		var geometry:=ref.get_ref() as VisualInstance3D
		if is_instance_valid(geometry):geometry.layers&=~STATIC_CAPTURE_MASK
	_tagged.clear();_pending.clear();_region="";_period=-1;_centre=Vector3.INF;tagged_count=0;_geometry_count=0;_retiring=false

func _exit_tree()->void:
	# Nodes are already leaving the same world; avoid removing children
	# recursively in tree teardown, but drop our layer bit on any live item.
	for ref:WeakRef in _tagged:
		var geometry:=ref.get_ref() as VisualInstance3D
		if is_instance_valid(geometry):geometry.layers&=~STATIC_CAPTURE_MASK
	_tagged.clear();_pending.clear()
