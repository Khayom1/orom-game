extends Node3D
## One existing household member on an authored district street, opt-in Solo only.
## No global nav bake, off-map simulation, schedules, or edits to town/save data.
const Resident=preload("res://game/yozgand/solo_verge_resident.gd")
const SiteCatalog=preload("res://world/yozgand/family_sites.json")
const Households=preload("res://world/yozgand/family_catalog.json")
const Streets=preload("res://game/yozgand/yozgand.json")
const HOUSEHOLD_ID := "family_02" # Existing resident Farhod uses the Kamol rig.
const NEAR_M := 36.0
const FAR_M := 49.0
const STROLL_M := 16.0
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
		if near<=NEAR_M*NEAR_M:_spawn()
		return
	# Once created, preserve the exact location/route. Sleeping far away never
	# teleports to a marker (and avoids ticking on unloaded collision chunks).
	var active:bool=near<=(FAR_M*FAR_M if resident.is_physics_processing() else NEAR_M*NEAR_M)
	if resident.is_physics_processing()!=active:resident.set_physics_process(active)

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
	resident.itinerary=floor_points
	resident.set_meta(&"district_household",HOUSEHOLD_ID)
	resident.set_meta(&"district_address",household_address)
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
	var gate:=_point(site.gate_xz)
	var join:=_point(site.road_join_xz)
	var toward_gate:=(gate-join).normalized()
	var along:=Vector2.ZERO
	var best:=INF
	for i in range(road.points.size()-1):
		var a:=_point(road.points[i]);var b:=_point(road.points[i+1])
		var nearest:=Geometry2D.get_closest_point_to_segment(join,a,b)
		if nearest.distance_squared_to(join)>=best:continue
		best=nearest.distance_squared_to(join)
		# Travel west on the actual segment, toward the authored bus shelter.
		var west:=a if a.x<b.x else b
		along=(west-nearest).normalized() if west.distance_to(nearest)>STROLL_M+1. else Vector2.ZERO
	if along.is_zero_approx() or toward_gate.is_zero_approx():return []
	var anchor:=join+toward_gate*.35
	var result:Array[Vector2]=[gate.lerp(join,.58)]
	for i in range(1,5):
		result.append(anchor+along*(STROLL_M*float(i)/4.))
	var bounds:=Rect2(result[0],Vector2.ZERO)
	for pos in result:bounds=bounds.expand(pos)
	bounds=bounds.grow(13.)
	nav.region=Rect2i(Vector2i(bounds.position.floor()),Vector2i(bounds.size.ceil()))
	nav.cell_size=Vector2.ONE
	return result
