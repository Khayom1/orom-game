extends Node
## A single curb-to-curb *passenger ride*, never the private drivable fleet.
## Right door, actual waiting taxi, one seat lease, surveyed native game
## floor/hull checks and existing mobile icons only. No fare or mission.
const ACTION:=&"solo_shared_taxi_board"
const HOLD:=&"local_transit_passenger"
const MASK:=1|2|4|8|16
const SEAT:=Vector3(.36,.446,.005)
const VISUAL_OFFSET:=Vector3(0,-.51,-.46)
const HANDLE:=Vector3(.87,.89,-.16)
var session:CanvasLayer
var city:Node
var west:Node
var regional:Node
var actor:CharacterBody3D
var controls:Control
var aboard:=false
var inside:=false
var current:AnimatableBody3D
var line:Node
var camera:Camera3D
var _shown:int=0
var _previous_fp:=false
var _last_safe:=Vector3.INF
var _safe_basis:=Basis.IDENTITY
var _boarding_stops:=0
var _scan:=0.
var _look:=Vector2.ZERO
var _shape:=CapsuleShape3D.new()
var _q:=PhysicsShapeQueryParameters3D.new()
var total_rides:=0

func setup(s:CanvasLayer,panj:Node,village:Node,intercity:Node=null)->void:
	session=s;city=panj;west=village;regional=intercity;actor=s.visitor;controls=s.visit_controls
	_shape.radius=.30;_shape.height=1.74
	_q.shape=_shape;_q.collision_mask=MASK;_q.margin=.035
	# Follow the authoritative chassis after both taxi controllers moved.
	process_physics_priority=10

func _vehicle(source:Node)->AnimatableBody3D:
	if not is_instance_valid(source):return null
	if source==regional:return regional.vehicle()
	if source==city:return city.body
	if source==west and is_instance_valid(west.car):return west.car.body
	return null

func _speed(source:Node)->float:
	if source==regional and is_instance_valid(regional) and regional.car!=null:return regional.car.speed
	if source==city:return city.speed
	if source==west and is_instance_valid(west.car):return west.car.speed
	return INF

func _stops(source:Node)->int:
	if source==regional and is_instance_valid(regional):return regional.stops
	if source==city:return city.service_stops
	if source==west and is_instance_valid(west.car):return west.car.served.size()
	return 0

func _at_stop(source:Node,boarding:bool)->bool:
	if _vehicle(source)==null or _speed(source)>.085:return false
	if source==regional:return regional.at_stop(boarding)
	if source==city:
		if city._in_service and city._dwell>(.35 if boarding else .02):return true
		return not boarding and not city._in_service
	if source==west:
		return west.car._dwell>(.35 if boarding else .02) and (not boarding or west.car._next<west.car.plan.stops.size())
	return false

func _idle()->bool:
	return session.active() and not session._app_paused and session._app_focused and controls.enabled and controls.hud_visible and not controls.menu_open and not controls.phone_focus and not controls.vehicle_mode and actor.enabled and not actor.in_water and not actor.swimming and not session.fleet.aboard and (not is_instance_valid(session.handset) or not session.handset.is_out()) and (not is_instance_valid(session.district_map) or not session.district_map.is_large_open())

func _can_reach(car:AnimatableBody3D)->bool:
	var feet:=actor.global_position;var local:=car.to_local(feet)
	if local.x<.78 or local.x>2.33 or absf(local.z-HANDLE.z)>1.14 or absf(local.y)>.55:return false
	var ray:=PhysicsRayQueryParameters3D.create(feet+Vector3.UP*.95,car.to_global(HANDLE),MASK,[car.get_rid(),actor.get_rid()])
	return car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _candidate()->Node:
	if not _idle():return null
	var found:Node=null;var best:=INF
	for source:Node in [city,west,regional]:
		var v:=_vehicle(source)
		if v==null or not _at_stop(source,true) or v.has_meta(HOLD) or not _can_reach(v):continue
		var gap:=actor.global_position.distance_squared_to(v.to_global(HANDLE))
		if gap<best:best=gap;found=source
	return found

func _clear_context()->void:
	if is_instance_valid(controls) and _shown>0 and controls.get_meta(&"qualified_context_identity","")=="taxi:"+str(_shown):
		controls.remove_meta(&"qualified_context_identity")
	_shown=0
	if is_instance_valid(controls) and controls.context_action==ACTION:
		controls.context_action=&"";controls.context_label="";controls.context_icon="hand";controls.queue_redraw()

func _advertise()->void:
	if controls.context_action not in [&"",ACTION]:
		_clear_context();return
	var source:=_candidate()
	if source==null:_clear_context();return
	var id:=_vehicle(source).get_instance_id()
	if _shown==id and controls.context_action==ACTION:return
	_shown=id;controls.context_action=ACTION;controls.context_label=""
	controls.set_meta(&"qualified_context_identity","taxi:"+str(id))
	controls.context_icon="vehicle_door";controls.queue_redraw()

func _safe_exit(car:AnimatableBody3D)->Vector3:
	if not is_instance_valid(car) or not car.is_inside_tree():return Vector3.INF
	var world:=car.get_world_3d().direct_space_state
	# Only the curb/right side. Do not send a passenger across the driving lane
	# when an obstacle blocks a door; wait or try the other right-hand door.
	for row:float in [-.14,.78]:
		var handle:=car.to_global(Vector3(.87,.90,row))
		for x:float in [2.65,2.90,2.42]:
			var candidate:=car.to_global(Vector3(x,0,row))
			var ray:=PhysicsRayQueryParameters3D.create(candidate+Vector3.UP*.8,candidate-Vector3.UP*.65,1,[actor.get_rid(),car.get_rid()])
			var hit:=world.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y<.86 or absf(hit.position.y-candidate.y)>.40 or not session.world.valid_visit_position(hit.position):continue
			var feet:Vector3=hit.position+Vector3.UP*.045
			_q.transform.origin=feet+Vector3.UP*.88;_q.exclude=[actor.get_rid(),car.get_rid()]
			if not world.intersect_shape(_q,1).is_empty():continue
			var pass_ray:=PhysicsRayQueryParameters3D.create(handle,_q.transform.origin,MASK,[actor.get_rid(),car.get_rid()])
			if world.intersect_ray(pass_ray).is_empty():return feet
	return Vector3.INF

func input_action(action:StringName)->bool:
	if action==ACTION:
		if aboard:return true
		var s:=_candidate()
		if s==null or controls.context_action!=ACTION or _shown!=_vehicle(s).get_instance_id():return true
		_board(s)
		return true
	if not aboard:return false
	if action==&"exit_vehicle":
		if _at_stop(line,false) and not controls.menu_open and not controls.phone_focus:
			var at:=_safe_exit(current)
			if at.is_finite():_leave(at)
		return true
	if action==&"camera" and (not is_instance_valid(session.handset) or not session.handset.is_out()):
		inside=not inside;actor.first_person=inside;actor.avatar.set_first_person(inside)
		_camera_tick(0.);return true
	# Keep existing phone/menu camera-focus controls. All driver/on-foot intents
	# are consumed while in a passenger seat; the taxi alone decides where to go.
	return action in [&"accelerate",&"brake",&"steer",&"reverse",&"horn",&"lights",&"jump",&"secondary",&"crouch_walk",&"district_vehicle_enter",&"vehicle_enter"]

func _board(source:Node)->void:
	var v:=_vehicle(source)
	if v==null or v.has_meta(HOLD) or not _at_stop(source,true):return
	var safe:=_safe_exit(v)
	if not safe.is_finite():return
	_last_safe=safe;_safe_basis=v.global_basis.orthonormalized()
	_previous_fp=actor.first_person
	v.set_meta(HOLD,get_instance_id())
	if source==regional:regional.begin_ride(v)
	current=v;line=source;aboard=true;inside=false;_look=Vector2.ZERO
	_boarding_stops=_stops(line);total_rides+=1
	current.tree_exiting.connect(_vehicle_exiting,CONNECT_ONE_SHOT)
	_clear_context()
	if is_instance_valid(session.handset):session.handset.pocket()
	actor.reset_motion();actor.stand_up();actor.enabled=false
	actor.first_person=false;actor.collision_shape.set_deferred("disabled",true)
	actor.avatar.set_first_person(false);actor.avatar.set_swimming(false)
	actor.avatar.set_instant_vehicle_pose(true,true)
	_sync(0.,true)
	controls.vehicle_mode=true;controls.driver_controls=false;controls.reverse_selected=false
	controls.reset_input();controls.queue_redraw()
	if not is_instance_valid(camera):
		camera=Camera3D.new();camera.name="SharedTaxiPassengerCamera";camera.far=5200.
		add_child(camera)
	_camera_tick(0.);camera.make_current()

func _sync(dt:float,snap:=false)->void:
	var p:=current.global_transform
	actor.global_position=p*SEAT;actor.yaw=current.global_rotation.y
	actor.avatar.global_position=actor.global_position+p.basis*VISUAL_OFFSET
	if snap:actor.avatar.rotation.y=actor.yaw+PI
	if actor.avatar.held_pose_update.is_valid():actor.avatar.update_motion(dt,Vector3.ZERO,true,false,true,actor.yaw,inside)

func _camera_tick(_dt:float)->void:
	if not is_instance_valid(camera) or not is_instance_valid(current):return
	if controls.phone_focus:return
	var delta:Vector2=controls.consume_look()*actor.sensitivity
	_look.x=wrapf(_look.x-delta.x,-PI,PI);_look.y=clampf(_look.y-delta.y,-.65,.62)
	var basis:=current.global_basis.orthonormalized()
	if inside:
		camera.global_transform=Transform3D(basis*Basis(Vector3.UP,_look.x)*Basis(Vector3.RIGHT,_look.y),current.to_global(SEAT+Vector3(0,.68,-.085)))
		camera.near=.052;camera.fov=73.;return
	var centre:=current.global_position+Vector3.UP*.76
	var wanted:=centre+basis*Vector3(0,1.85-_look.y*1.6,5.42).rotated(Vector3.UP,_look.x)
	var ray:=PhysicsRayQueryParameters3D.create(centre,wanted,MASK,[current.get_rid(),actor.get_rid()])
	var hit:=current.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():wanted=hit.position+hit.normal*.16
	if centre.distance_squared_to(wanted)>.04:camera.global_transform=Transform3D(Basis.looking_at(centre-wanted,Vector3.UP),wanted)
	camera.near=.075;camera.fov=69.

func _physics_process(dt:float)->void:
	if not is_instance_valid(actor) or not is_instance_valid(session):return
	if not aboard:
		_scan-=dt
		if _scan<=0.:
			_scan=.10;_advertise()
		return
	if not is_instance_valid(current) or not current.is_inside_tree():
		_leave(_last_safe);return
	if session._app_paused or not session._app_focused or controls.menu_open:return
	_sync(dt);_camera_tick(dt)
	if _stops(line)>_boarding_stops and _at_stop(line,false):
		var at:=_safe_exit(current)
		if at.is_finite():_leave(at)
		# If the two curb doors are obstructed, stay seated. Do not warp into
		# an occupied verge or push a vehicle/NPC aside.

func _fallback_curb()->Vector3:
	# A different walker/car may now occupy the former boarding spot. While
	# the world still exists, prefer a newly clear patch on the same verge.
	if not _last_safe.is_finite() or not is_instance_valid(actor) or not actor.is_inside_tree() or not is_instance_valid(session.world) or not session.world.is_inside_tree():return _last_safe
	var space:=actor.get_world_3d().direct_space_state
	for side:float in [0.,.45,.95,1.55]:
		for fore:float in [0.,.80,-.80,1.52,-1.52]:
			var p:=_last_safe+_safe_basis*Vector3(side,0,fore)
			var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.72,p-Vector3.UP*.62,1,[actor.get_rid()])
			var hit:=space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y<.86 or absf(hit.position.y-p.y)>.36:continue
			var feet:Vector3=hit.position+Vector3.UP*.045
			_q.transform.origin=feet+Vector3.UP*.88;_q.exclude=[actor.get_rid()]
			if session.world.valid_visit_position(feet) and space.intersect_shape(_q,1).is_empty():return feet
	return _last_safe # teardown fallback if no live physics sector remains

func _vehicle_exiting()->void:
	if aboard:_leave(_fallback_curb())

func _leave(at:Vector3)->void:
	if not aboard:return
	aboard=false
	if is_instance_valid(current):
		if current.tree_exiting.is_connected(_vehicle_exiting):current.tree_exiting.disconnect(_vehicle_exiting)
		if current.has_meta(HOLD):current.remove_meta(HOLD)
	if is_instance_valid(actor):
		# The taxi can exit after the visitor was detached during a menu
		# return. Restore local flags, but never write a detached world pose.
		if actor.is_inside_tree():
			if is_instance_valid(session) and is_instance_valid(session.handset):session.handset.pocket()
			if at.is_finite():actor.global_position=at;actor.last_safe_position=at
		actor.enabled=true;actor.first_person=_previous_fp
		if is_instance_valid(actor.avatar):
			actor.avatar.set_instant_vehicle_pose(false);actor.avatar.set_first_person(_previous_fp);actor.avatar.position=Vector3.ZERO
		if is_instance_valid(actor.collision_shape):actor.collision_shape.set_deferred("disabled",false)
		actor.reset_motion()
		if actor.is_inside_tree() and is_instance_valid(actor.camera):actor.camera.make_current()
	if is_instance_valid(controls):
		controls.vehicle_mode=false;controls.driver_controls=false;controls.reverse_selected=false;controls.reset_input();controls.queue_redraw()
	current=null;line=null;inside=false;_shown=0

func _exit_tree()->void:
	_clear_context()
	if aboard:_leave(_last_safe)
