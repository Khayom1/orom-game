extends Node3D
## A pooled service vehicle is a normal live body only around a local visitor.
## Catalog records are independent of the original four network slots.
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const Templates=preload("res://game/fleet_art_templates.gd")
const ART_LOOKAHEAD_M:=106.0
const ART_NEAREST_COUNT:=4
const CONSTRUCTION_SAMPLES:=64
const MAX_ACTIVE:=4
const ARRIVE_M:=68.0
const LEAVE_M:=92.0
const PROTECTED_M:=14.0
const CADENCE_MS:=230
const RETRY_MS:=1200
const REST_SECONDS:=1.1
signal attached(car:RigidBody3D)
signal detaching(car:RigidBody3D)
var game:Node3D
var _bays:Dictionary={}
var _live:Dictionary={}
var _settling:Dictionary={}
var _retry:Dictionary={}
var _models:Dictionary={}
var _next_at:=0
var _peak:=0
var _attaches:=0
var _detaches:=0
var _query_uses:=0
var _awake_peak:=0
var _build_peak_usec:=0
var _rejected:Dictionary={}
var _art:=Templates.new()
var _build_samples:Array[Dictionary]=[]

func setup(host_game:Node3D)->void:
	game=host_game
	for bay in Catalog.BAYS:
		if Catalog.available(bay):_bays[bay.id]=bay
	add_to_group("orom_map_provider")

func _save()->Node:
	if not is_instance_valid(game):return null
	var check:Node=game.get("world_save")
	if not is_instance_valid(check) or not check.has_method("attach_vehicle") or not check.has_method("saved_vehicle"):
		return null
	return check

func _offline()->bool:
	return is_instance_valid(game) and is_instance_valid(game.products) and is_instance_valid(game.products.lan) \
		and game.products.lan.state not in ["hosting","connecting","connected"] and not game.products.lan.is_connected_session()

func _xr(at:Vector3)->Vector2:
	return Vector2(at.x,at.z)

func _find_id(car:RigidBody3D)->String:
	if not is_instance_valid(car):return ""
	var id:=str(car.get_meta("vehicle_id",""))
	return id if _live.get(id)==car else ""

func contains(car:RigidBody3D)->bool:
	return _offline() and not _find_id(car).is_empty()

func wake_after_board(car:RigidBody3D)->void:
	var id:=_find_id(car)
	if id.is_empty():return
	car.set_meta("stream_frozen",false)
	car.freeze=false
	car.sleeping=false
	car.set_physics_process(true)
	_settling[id]=0.0

func _idle(car:RigidBody3D)->bool:
	return car.occupants.is_empty() and not car.engine_running \
		and car.linear_velocity.length_squared()<.045*.045 and car.angular_velocity.length_squared()<.09*.09

func _retire(id:String,save:Node)->bool:
	var car:RigidBody3D=_live[id]
	if not _idle(car) or not save.detach_vehicle(car):return false
	detaching.emit(car)
	_live.erase(id);_settling.erase(id)
	car.queue_free()
	_detaches+=1
	return true

func prepare_lan()->bool:
	# When leaving the solo world, commit the parked transforms and grants
	# before existing LAN negotiation. Extras do not expose unsupported seats.
	if _live.is_empty():return true
	var save:=_save()
	if save==null:return false
	for car:RigidBody3D in _live.values():
		if not _idle(car):return false
	for id:String in _live.keys():
		if not _retire(id,save):return false
	return true

func _next_pose(bay:Dictionary,state:Dictionary)->Transform3D:
	if state.get("transform") is Transform3D:return state.transform
	return Transform3D(Basis(Vector3.UP,bay.yaw),Catalog.parking_point(bay))

func _admission(bay:Dictionary,pose:Transform3D,stream:Node)->String:
	if not pose.is_finite() or not stream.is_area_ready(pose.origin,6.0):return "terrain_pending"
	var spec:Dictionary=Catalog.TYPES[bay.kind]
	var center:=pose.origin
	var floor_high:=-INF
	var floor_low:=INF
	var direct:=get_world_3d().direct_space_state
	# A real floor hit at every corner, not a position inferred from a road
	# sign. Tight and dry body footprint; the separate box checks door space.
	for x in [-spec.half.x*.55,spec.half.x*.55]:
		for z in [-spec.half.y*.78,spec.half.y*.78]:
			var pt:=center+pose.basis*Vector3(x,0,z)
			var r:=PhysicsRayQueryParameters3D.create(pt+Vector3.UP*1.15,pt-Vector3.UP*1.40,1)
			_query_uses+=1
			var hit:=direct.intersect_ray(r)
			if hit.is_empty() or hit.normal.y<.91:return "no_dry_support"
			var height:float=hit.position.y
			if Catalog.Rural.water_height(pt.x,pt.z)>height-.02:return "no_dry_support"
			# Geometry on top of the soil is not mistaken for a parking floor.
			if absf(height-Catalog.Rural.walk_height(pt.x,pt.z))>.30:return "unmatched_support"
			floor_high=maxf(floor_high,height);floor_low=minf(floor_low,height)
	if floor_high-floor_low>.57 or center.y-floor_high<.14 or center.y-floor_low>1.30:return "unsafe_grade"
	var hull:=BoxShape3D.new()
	hull.size=Vector3(spec.half.x*2.0,maxf(1.2,spec.height-.31),spec.half.y*2.0)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=hull
	query.transform=Transform3D(pose.basis,Vector3(center.x,floor_high+.24+hull.size.y/2.0,center.z))
	query.collision_mask=1|2|4|8|16
	_query_uses+=1
	return "blocked_clearance" if not direct.intersect_shape(query,1).is_empty() else ""

func _attach(bay:Dictionary,pose:Transform3D,save:Node)->bool:
	var began:=Time.get_ticks_usec()
	var spec:Dictionary=Catalog.TYPES[bay.kind]
	var kind:String=bay.kind
	if not _models.has(kind):
		var cls:=load(spec.model) as Script
		if cls==null:return false
		_models[kind]=cls
	var car:RigidBody3D=_models[kind].new()
	if not is_instance_valid(car) or not car.has_method("configure_owned"):
		if is_instance_valid(car):car.free()
		return false
	car.configure_owned({"id":bay.id,"owner":Catalog.OWNER,"home":"parking_"+bay.site,
		"kind":bay.kind,"at":bay.at,"yaw":bay.yaw,"color":Catalog.STYLES[bay.paint]},game._shore_height,game.climate)
	car.set_meta("map_name",Catalog.title(bay))
	var recipe:=Templates.key(bay.kind,bay.paint)
	var packed:=_art.get_scene(recipe)
	if packed!=null:
		car.set_meta(Templates.KEY_META,recipe)
		car.set_meta(Templates.SCENE_META,packed)
	car.audio_enabled=not game.inspection and not game.smoke_test and not game.android_test
	car.freeze=true
	car.transform=pose
	add_child(car)
	# Live nodes retain the immutable mesh resources they use, not the entire
	# template or a hidden copy of any vehicle body.
	if packed!=null:car.remove_meta(Templates.SCENE_META)
	if car.get_meta("vehicle_kind","suv")!=kind or not save.attach_vehicle(car):
		car.queue_free()
		return false
	car.set_meta("map_name",Catalog.title(bay))
	# Let the real ray suspension settle each admitted car before sleeping
	# it, so grade and wheel contact look right without an airborne pose.
	car.freeze=false
	car.sleeping=false
	car.set_meta("stream_frozen",false)
	car.set_physics_process(true)
	_live[bay.id]=car
	_settling[bay.id]=0.0
	_peak=maxi(_peak,_live.size())
	_attaches+=1;_rejected.erase(bay.id);_retry.erase(bay.id)
	var used:bool=car.get_meta("parking_art_template_used",false)
	var built:=Time.get_ticks_usec()-began
	_build_peak_usec=maxi(_build_peak_usec,built)
	if _build_samples.size()>=CONSTRUCTION_SAMPLES:_build_samples.pop_front()
	_build_samples.append({"kind":kind,"art":"baked" if used else "original" if not recipe.is_empty() else "imported",
		"usec":built})
	attached.emit(car)
	return true

func _maintain(delta:float,player_at:Vector3,stream:Node)->void:
	var awake:=0
	for id:String in _live:
		var car:RigidBody3D=_live[id]
		if car.has_method("set_observer"):car.set_observer(player_at)
		if car.freeze:continue
		awake+=1
		var ahead:Vector3=car.global_position+car.linear_velocity*2.8
		car.streaming_blocked=not stream.is_area_ready(ahead,5.0)
		if not car.occupants.is_empty() and car.streaming_blocked:stream.pin_ground(ahead,8.0,2.0)
		_settling[id]=float(_settling[id])+delta if _idle(car) else 0.0
		if _settling[id]>=REST_SECONDS:
			car.freeze=true
			car.set_physics_process(false)
			car.set_meta("stream_frozen",true)
	_awake_peak=maxi(_awake_peak,awake)

func _physics_process(delta:float)->void:
	if not _offline() or not is_instance_valid(game.player) or not is_instance_valid(game.world_stream):return
	var save:=_save()
	if save==null or not save._pending.is_empty() or save.diagnostics().get("disk_write_blocked",false):return
	var loc:Vector3=game.player.global_position
	var stream:Node=game.world_stream
	if not _live.is_empty():_maintain(delta,loc,stream)
	var now:=Time.get_ticks_msec()
	if now<_next_at:return
	_next_at=now+CADENCE_MS
	var furthest:=""
	var far:=0.0
	for id:String in _live:
		var car:RigidBody3D=_live[id]
		var d:=_xr(car.global_position).distance_to(_xr(loc))
		if d>far and _idle(car):
			furthest=id;far=d
	if far>LEAVE_M and not furthest.is_empty() and _retire(furthest,save):return
	var candidates:Array[Dictionary]=[]
	for id:String in _bays:
		if _live.has(id) or int(_retry.get(id,0))>now:continue
		var row:Dictionary=save.saved_vehicle(id)
		# With no trusted persistence registration, omit the car and its pin.
		if row.is_empty():continue
		var bay:Dictionary=_bays[id]
		var candidate:=_next_pose(bay,row)
		var distance:=_xr(candidate.origin).distance_to(_xr(loc))
		if distance<ART_LOOKAHEAD_M:
			candidates.append({"bay":bay,"pose":candidate,"distance":distance,"recipe":Templates.key(bay.kind,bay.paint)})
	candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.distance<b.distance)
	var recipes:Array[String]=[]
	for item in candidates:
		var recipe:String=item.recipe
		if not recipe.is_empty() and recipe not in recipes:recipes.append(recipe)
		if recipes.size()>=ART_NEAREST_COUNT:break
	_art.pump(recipes)
	var offer:Dictionary={}
	var near:=ARRIVE_M
	var target:=Transform3D.IDENTITY
	for item in candidates:
		if item.distance>=ARRIVE_M:break
		if _art.state(item.recipe)=="waiting":continue
		offer=item.bay;near=item.distance;target=item.pose
		break
	if offer.is_empty():return
	if _live.size()>=MAX_ACTIVE:
		# Admit a nearer bay only after releasing a more distant, idle body.
		if not furthest.is_empty() and far>maxf(PROTECTED_M,near+14.0):_retire(furthest,save)
		return
	# A moved car is never teleported back into its yard if this fails. Keep
	# the saved pose unchanged and retry after obstructions clear.
	var reason:=_admission(offer,target,stream)
	if not reason.is_empty() or not _attach(offer,target,save):
		_retry[offer.id]=now+RETRY_MS
		_rejected[offer.id]=reason if not reason.is_empty() else "factory_or_save_refused"

func map_points()->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var save:=_save()
	if save==null or not _offline() or save.diagnostics().get("disk_write_blocked",false):return result
	# The handset discovers loaded bodies through orom_vehicle. Only provide
	# known cold parking records, so there is exactly one marker for each ID.
	for id:String in _bays:
		if _live.has(id):continue
		var row:Dictionary=save.saved_vehicle(id)
		if row.is_empty():continue
		result.append({"id":"vehicle:"+id,"name":Catalog.title(_bays[id]),
			"position":_next_pose(_bays[id],row).origin})
	return result

func diagnostics()->Dictionary:
	return {"available_bays":_bays.size(),"resident":_live.keys(),"resident_peak":_peak,"attaches":_attaches,
		"detaches":_detaches,"awake_peak":_awake_peak,"native_space_queries":_query_uses,"construction_peak_usec":_build_peak_usec,
		"rejected":_rejected.duplicate(),"offline_only":true,"construction_samples":_build_samples.duplicate(true),
		"art_templates":_art.diagnostic()}
