extends Node3D
## One existing household member on an authored district street, opt-in Solo only.
## Both gates, road-side clearance and the round trip derive from the live game map.
const Resident=preload("res://game/yozgand/solo_verge_resident.gd")
const SiteCatalog=preload("res://world/yozgand/family_sites.json")
const Households=preload("res://world/yozgand/family_catalog.json")
const Streets=preload("res://game/yozgand/yozgand.json")
const HOUSEHOLD_ID := "family_02" # Existing resident Farhod uses the Kamol rig.
const NEAR_M := 36.0
const FAR_M := 49.0
const NEIGHBOUR:=136 # Actual front gate on the same side of the same street.
const FIRST_MINUTE:=465
const LAST_DEPARTURE:=555
var road_a:=Vector2.ZERO
var road_b:=Vector2.ZERO
var half_width:=0.
var outward:=Vector2.ZERO
var _market:Node
const WALK_MASK := 1|2|4|16 # Land, player, humans and vehicles.
var player:CharacterBody3D
var lodges:Node3D # No archive doorway or furniture claims.
var rain:=0.
var wind:=.28
var nav:=AStarGrid2D.new() # Only world bounds for the shared bounded local planner.
var route_points:Array[Vector2]=[]
var resident:CharacterBody3D
var household_address:=-1
var _session:CanvasLayer
var _land:Node3D
var _focus_check:=0.0

func setup(session:CanvasLayer)->void:
	_session=session
	_land=session.world
	player=session.visitor
	route_points=_verge_route()
	set_physics_process(not route_points.is_empty())

func minute()->int:
	if not is_instance_valid(_market):_market=_land.get_node_or_null("DistrictMarketLife")
	return int(_market.clock.now()) if _market else -1

func day_to_visit()->int:
	var m:=minute()
	if m<0 or posmod(m,1440)<FIRST_MINUTE or posmod(m,1440)>LAST_DEPARTURE:return -1
	return floori(float(m)/1440.)

func outside_lane(p:Vector3)->bool:
	var point:=Vector2(p.x,p.z)
	var edge:=Geometry2D.get_closest_point_to_segment(point,road_a,road_b)
	var off:float=(point-edge).dot(outward)
	return off>=half_width+.33 and off<=half_width+4.8

func ground(x:float,z:float)->float:
	return _land.visit_floor_at(x,z)

func _physics_process(delta:float)->void:
	if not is_instance_valid(player):return
	if not _session.active() or _session.visit_controls.menu_open or _session._app_paused or not _session._app_focused:
		if is_instance_valid(resident) and resident.is_physics_processing():
			resident.set_physics_process(false)
		_focus_check=0.
		return
	_focus_check-=delta
	if _focus_check>0.:return
	_focus_check=.20
	var focus:=Vector2(player.global_position.x,player.global_position.z)
	var near:=Geometry2D.get_closest_point_to_segment(focus,route_points[0],route_points[-1]).distance_squared_to(focus)
	if not is_instance_valid(resident):
		if near<=NEAR_M*NEAR_M and day_to_visit()>=0:_spawn()
		return
	# Once created, preserve the exact location/route. Sleeping far away never
	# teleports to a marker (and avoids ticking on unloaded collision chunks).
	var active:bool=near<=(FAR_M*FAR_M if resident.is_physics_processing() else NEAR_M*NEAR_M)
	if resident.finished or resident.visiting():
		# Never pop a person from a visible doorstep. When the doorway is
		# off camera, an interior visit costs no skin or physics; wait until
		# the same gate is unwatched to rematerialise for the return trip.
		var cam:=get_viewport().get_camera_3d()
		var watched:bool=cam and (cam.is_position_in_frustum(resident.global_position+Vector3.UP) or cam.is_position_in_frustum(resident.global_position))
		if not watched:
			resident.hide();resident.collision_layer=0;resident.set_physics_process(false)
		if resident.finished:
			if active and not watched and day_to_visit()>resident.trip_day and _door_clear():
				resident.show();resident.collision_layer=4;resident.begin_visit(day_to_visit())
				resident.set_physics_process(true)
			return
		if not resident.visible:
			if active and not watched and minute()>=resident.leave_minute() and _door_clear():
				resident.show();resident.collision_layer=4;resident.leave_visit();resident.set_physics_process(true)
			return
	if resident.is_physics_processing()!=active:resident.set_physics_process(active)

func _door_clear()->bool:
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=resident.collision_shape.shape;q.collision_mask=WALK_MASK
	q.exclude=[resident.get_rid()];q.transform=Transform3D(Basis.IDENTITY,resident.global_position+Vector3.UP*.91)
	return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func _spawn()->void:
	if not ResourceLoader.exists("res://assets/characters/kamol.glb","PackedScene"):
		set_physics_process(false)
		return
	var floor_points:Array[Vector3]=[]
	for xz in route_points:
		var y:=ground(xz.x,xz.y)
		var feet:=Vector3(xz.x,y,xz.y)
		if not feet.is_finite() or not _land.valid_visit_position(feet):return
		var ray:=PhysicsRayQueryParameters3D.create(feet+Vector3.UP*.5,feet-Vector3.UP*.5,1)
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y<.78 or absf(hit.position.y-y)>.28:return
		floor_points.append(hit.position)
	# Do not appear inside an already-parked car or a player at the gate.
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.34;capsule.height=1.72
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=capsule;query.collision_mask=WALK_MASK
	query.transform=Transform3D(Basis.IDENTITY,floor_points[0]+Vector3.UP*.92)
	if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():return
	resident=Resident.new()
	resident.ecosystem=self
	resident.actor_id="farhod"
	resident.display_name="Фарҳод"
	resident.model_index=4
	resident.itinerary=floor_points;resident.trip_day=day_to_visit()
	resident.set_meta(&"district_household",HOUSEHOLD_ID)
	resident.set_meta(&"district_address",household_address)
	resident.set_meta(&"neighbour_address",NEIGHBOUR)
	resident.position=floor_points[0]+Vector3.UP*.04
	resident.water_height=func(_x:float,_z:float)->float:return -INF
	add_child(resident)

func _point(raw:Array)->Vector2:
	return Vector2(raw[0],raw[1])

func _verge_route()->Array[Vector2]:
	for home:Dictionary in Households.data.households:
		if home.household_id==HOUSEHOLD_ID:household_address=int(home.address);break
	var site:Dictionary={}
	for placement:Dictionary in SiteCatalog.data.placements:
		if int(placement.address)==household_address:site=placement;break
	if site.is_empty():return []
	var road:Dictionary={}
	for entry:Dictionary in Streets.data.roads:
		if entry.id==site.road_id:road=entry;break
	if road.is_empty():return []
	var neighbour:Dictionary={}
	for house:Dictionary in SiteCatalog.data.placements:
		if int(house.address)==NEIGHBOUR and house.road_id==site.road_id:neighbour=house;break
	if neighbour.is_empty():return []
	var gate:=_point(site.gate_xz);var other:=_point(neighbour.gate_xz)
	var join:=_point(site.road_join_xz);var other_join:=_point(neighbour.road_join_xz)
	outward=(gate-join).normalized();half_width=float(road.width_m)*.5
	# Both gates project onto the same actual OSM segment. Do not replace a
	# new bend or opposite-side address with a diagonal road shortcut.
	if outward.dot((other-other_join).normalized())<.9:return []
	var found:=false
	for i in range(road.points.size()-1):
		var start:=_point(road.points[i]);var end:=_point(road.points[i+1])
		var near0:=Geometry2D.get_closest_point_to_segment(join,start,end)
		var near1:=Geometry2D.get_closest_point_to_segment(other_join,start,end)
		if near0.distance_to(join)>half_width+.25 or near1.distance_to(other_join)>half_width+.25:continue
		if near0.distance_to(near1)<30.:continue
		road_a=start;road_b=end;found=true;break
	if not found:return []
	var first:=join+outward*.90;var last:=other_join+outward*.90
	var result:Array[Vector2]=[gate.lerp(join,.24)]
	var n:=ceili(first.distance_to(last)/5.)
	for i in n+1:result.append(first.lerp(last,float(i)/n))
	result.append(other.lerp(other_join,.24))
	var bounds:=Rect2(result[0],Vector2.ZERO)
	for pos in result:bounds=bounds.expand(pos)
	bounds=bounds.grow(13.)
	nav.region=Rect2i(Vector2i(bounds.position.floor()),Vector2i(bounds.size.ceil()))
	nav.cell_size=Vector2.ONE
	return result
