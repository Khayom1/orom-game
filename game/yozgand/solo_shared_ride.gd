extends Node
## Curb-to-curb passenger ride (local loops and the ten mapped regional taxis).
## Never the private drivable fleet; no driver authority is granted.
## Right door, actual waiting taxi, one seat lease, surveyed native game
## floor/hull checks and existing mobile icons only. No fare or mission.
const ACTION:=&"solo_shared_taxi_board"
const HOLD:=&"local_transit_passenger"
const PLAYER_SLOT:=&"player_taxi_seat"
const Book:=preload("school_taxi_register.gd")
const SeatLink:=preload("chassis_seat_constraint.gd")
const CabinFit:=preload("traffic_cabin_fit.gd")
const MASK:=1|2|4|8|16
const SEAT:=Vector3(.36,.446,.005)
const HANDLE:=Vector3(.87,.89,-.16)
var session:CanvasLayer
var city:Node
var west:Node
var school:Node
var _candidate_unit:Dictionary={}
var _active_unit:Dictionary={}
var _candidate_slot:int=-1
var _candidate_side:float=1.
var _shown_slot:int=-1
var _shown_side:float=1.
var _shown_identity:String=""
var seat_slot:int=-1
var seat_point:=SEAT
var _door_side:=1.
var _gesture_cab:AnimatableBody3D
var _gesture_identity:String=""
var _gesture_deadline:=0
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
var _seat_link:=preload("res://game/yozgand/chassis_seat_constraint.gd").new()
var _boarding_stops:=0
var _scan:=0.
var _exit_retry:=0.
var _look:=Vector2.ZERO
var _shape:=CapsuleShape3D.new()
var _q:=PhysicsShapeQueryParameters3D.new()
var total_rides:=0

func setup(s:CanvasLayer,panj:Node,village:Node)->void:
	session=s;city=panj;west=village;actor=s.visitor;controls=s.visit_controls
	_shape.radius=.30;_shape.height=1.74
	_q.shape=_shape;_q.collision_mask=MASK;_q.margin=.035
	# Follow the authoritative chassis after both taxi controllers moved.
	process_physics_priority=10

func _regional_unit()->Dictionary:
	return _active_unit if aboard else _candidate_unit

func _unit_body(u:Dictionary)->AnimatableBody3D:
	var car:Variant=u.get("car",null)
	return car.body if is_instance_valid(car) and is_instance_valid(car.body) else null

func _vehicle(source:Node)->AnimatableBody3D:
	if not is_instance_valid(source):return null
	if is_instance_valid(school) and source==school:return _unit_body(_regional_unit())
	if source==city:return city.body
	if source==west and is_instance_valid(west.car):return west.car.body
	return null

func _speed(source:Node)->float:
	if is_instance_valid(school) and source==school:
		var u:=_regional_unit()
		return float(u.car.speed) if _unit_body(u)!=null else INF
	if source==city:return city.speed
	if source==west and is_instance_valid(west.car):return west.car.speed
	return INF

func _stops(source:Node)->int:
	if is_instance_valid(school) and source==school:return int(_regional_unit().get("cycles",0))
	if source==city:return city.service_stops
	if source==west and is_instance_valid(west.car):return west.car.served.size()
	return 0

func _at_stop(source:Node,boarding:bool)->bool:
	if _vehicle(source)==null or _speed(source)>.085:return false
	if is_instance_valid(school) and source==school:
		return _regional_unit().get("phase","") in ["stand","panj_stand"]
	if source==city:
		if city._in_service and city._dwell>(.35 if boarding else .02):return true
		return not boarding and not city._in_service
	if source==west:
		return west.car._dwell>(.35 if boarding else .02) and (not boarding or west.car._next<west.car.plan.stops.size())
	return false

func _idle()->bool:
	return session.active() and not session._app_paused and session._app_focused and controls.enabled and controls.hud_visible and not controls.menu_open and not controls.phone_focus and not controls.vehicle_mode and actor.enabled and actor.is_on_floor() and not actor.sitting and not actor.crouch_active() and not actor.manual_drop_active and not actor.in_water and not actor.swimming and not session.fleet.aboard and (not is_instance_valid(session.handset) or not session.handset.is_out()) and (not is_instance_valid(session.district_map) or not session.district_map.is_large_open())

func _can_reach(car:AnimatableBody3D)->bool:
	return _reach_door(car,HANDLE,1.,1.14)

func _reach_door(car:AnimatableBody3D,handle:Vector3,side:float,depth:=.69)->bool:
	var feet:=actor.global_position;var local:=car.to_local(feet)
	if side*local.x<.78 or side*local.x>2.33 or absf(local.z-handle.z)>depth or absf(local.y)>.55:return false
	var ray:=PhysicsRayQueryParameters3D.create(feet+Vector3.UP*.95,car.to_global(handle),MASK,[car.get_rid(),actor.get_rid()])
	return car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _candidate()->Node:
	_candidate_unit={};_candidate_slot=-1;_candidate_side=1.
	if not _idle():return null
	if not is_instance_valid(school) and is_instance_valid(city):
		school=city.get_node_or_null("RegionalRoadTraffic/SchoolMarketTaxis")
	var found:Node=null;var best:=INF
	for source:Node in [city,west]:
		var v:=_vehicle(source)
		if v==null or not _at_stop(source,true) or v.has_meta(HOLD) or not _can_reach(v):continue
		var gap:=actor.global_position.distance_squared_to(v.to_global(HANDLE))
		if gap<best:best=gap;found=source
	if not is_instance_valid(school):return found
	for u:Dictionary in school.units:
		if u.get("phase","") not in ["stand","panj_stand"]:continue
		var car:=_unit_body(u)
		if car==null or float(u.car.speed)>.085 or car.has_meta(HOLD) or car.has_meta(PLAYER_SLOT):continue
		var occupied:Dictionary={}
		for rider in u.riders:occupied[int(rider.slot)]=true
		# Actual curb door approach, not an interaction through the body.
		# Front passenger is right only; rear-left/right use their own doors.
		for slot:int in [0,3,1,2]:
			if occupied.has(slot):continue
			var rear:=slot!=0
			var sides:Array=[1.] if slot in [0,3] else [-1.] if slot==1 else [1.,-1.]
			for side:float in sides:
				var handle:=Vector3(side*.87,.89,.78 if rear else -.16)
				if not _reach_door(car,handle,side):continue
				var gap:=actor.global_position.distance_squared_to(car.to_global(handle))
				# Prefer the window seat at that door over the centre seat.
				if slot==2:gap+=.07
				if gap>=best:continue
				if not _safe_exit(car,side,true).is_finite():continue
				best=gap;found=school;_candidate_unit=u;_candidate_slot=slot;_candidate_side=side
	return found

func _clear_gesture()->void:
	if is_instance_valid(_gesture_cab) and _gesture_cab.has_meta(&"player_taxi_boarding"):_gesture_cab.remove_meta(&"player_taxi_boarding")
	_gesture_cab=null

func _gesture_tick()->void:
	# Series of ordinary HUD frames while a finger is down. The short
	# lease only prevents a taxi departing halfway through a normal tap;
	# holding a finger forever cannot stop a taxi indefinitely.
	var identity:String=controls._context_press_identity if controls._context_press_kind==ACTION and controls._market_touch_owner>=0 else ""
	if identity.is_empty() or identity!=_shown_identity or _shown_slot<0:
		_clear_gesture();_gesture_identity="";return
	if identity!=_gesture_identity:
		_clear_gesture();_gesture_identity=identity;_gesture_deadline=Time.get_ticks_msec()+950
		var body:=instance_from_id(_shown) as AnimatableBody3D
		if is_instance_valid(body):_gesture_cab=body;body.set_meta(&"player_taxi_boarding",true)
	elif Time.get_ticks_msec()>_gesture_deadline:_clear_gesture()

func _clear_context()->void:
	_clear_gesture()
	if is_instance_valid(controls) and _shown>0 and controls.get_meta(&"qualified_context_identity","")==_shown_identity:
		controls.remove_meta(&"qualified_context_identity")
	_shown=0;_shown_slot=-1;_shown_identity=""
	if is_instance_valid(controls) and controls.context_action==ACTION:
		controls.context_action=&"";controls.context_label="";controls.context_icon="hand";controls.queue_redraw()

func _advertise()->void:
	if controls.context_action not in [&"",ACTION]:
		_clear_context();return
	var source:=_candidate()
	if source==null:_clear_context();return
	var id:=_vehicle(source).get_instance_id()
	var slot:=_candidate_slot if source==school else -1
	var side:=_candidate_side if source==school else 1.
	if _shown==id and _shown_slot==slot and _shown_side==side and controls.context_action==ACTION:return
	_shown=id;_shown_slot=slot;_shown_side=side
	_shown_identity="taxi:"+str(id) if slot<0 else "taxi:"+str(id)+":"+str(slot)+":"+str(int(side))
	controls.context_action=ACTION;controls.context_label=""
	controls.set_meta(&"qualified_context_identity",_shown_identity)
	controls.context_icon="vehicle_door";controls.queue_redraw()

func _exit_side()->float:
	if line!=school or _active_unit.is_empty() or not is_instance_valid(current):return _door_side
	if _stops(line)<=_boarding_stops:return _door_side
	var kerb:Vector3=_active_unit.track.home_curb if _active_unit.phase=="stand" else _active_unit.track.town_curb
	var x:=current.to_local(kerb).x
	return signf(x) if absf(x)>.50 else _door_side

func _safe_exit(car:AnimatableBody3D,side:float=1.,regional:=false)->Vector3:
	if not is_instance_valid(car) or not car.is_inside_tree():return Vector3.INF
	var world:=car.get_world_3d().direct_space_state
	# Only the curb/right side. Do not send a passenger across the driving lane
	# when an obstacle blocks a door; wait or try the other right-hand door.
	var rows:Array=([.78,-.14] if regional and seat_slot>0 else [-.14,.78]) if side>0. else [.78]
	var widths:Array=[2.65,2.90,2.42] if not regional else [1.48,1.72,1.96,2.42,2.65,2.90]
	for row:float in rows:
		var handle:=car.to_global(Vector3(side*.87,.90,row))
		for x:float in widths:
			var candidate:=car.to_global(Vector3(side*x,0,row))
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
		if s==school and (_shown_slot!=_candidate_slot or _shown_side!=_candidate_side):return true
		_board(s)
		return true
	if not aboard:return false
	if action==&"exit_vehicle":
		if _at_stop(line,false) and not controls.menu_open and not controls.phone_focus:
			var at:=_safe_exit(current,_exit_side(),line==school)
			if at.is_finite():_leave(at)
		return true
	if action==&"camera" and (not is_instance_valid(session.handset) or not session.handset.is_out()):
		inside=not inside;actor.first_person=inside;actor.avatar.set_first_person(inside)
		controls.consume_look();_look=Vector2.ZERO
		_camera_tick(0.);camera.reset_physics_interpolation();return true
	# Keep existing phone/menu camera-focus controls. All driver/on-foot intents
	# are consumed while in a passenger seat; the taxi alone decides where to go.
	return action in [&"accelerate",&"brake",&"steer",&"reverse",&"horn",&"lights",&"jump",&"secondary",&"crouch_walk",&"district_vehicle_enter",&"vehicle_enter"]

func _board(source:Node)->void:
	var v:=_vehicle(source)
	if v==null or v.has_meta(HOLD) or not _at_stop(source,true):return
	var regional:=is_instance_valid(school) and source==school
	var slot:=_candidate_slot if regional else -1
	var side:=_candidate_side if regional else 1.
	if regional:
		if slot<0 or slot>=Book.SEATS.size() or v.has_meta(PLAYER_SLOT):return
		if not _candidate_unit.car.skin.near_model and not _candidate_unit.car.skin.set_detail(true):return
		for rider in _candidate_unit.riders:
			if int(rider.slot)==slot:return
	var safe:=_safe_exit(v,side,regional)
	if not safe.is_finite():return
	_last_safe=safe;_safe_basis=v.global_basis.orthonormalized()
	_previous_fp=actor.first_person
	v.set_meta(HOLD,get_instance_id())
	if regional:v.set_meta(PLAYER_SLOT,slot)
	_active_unit=_candidate_unit if regional else {}
	seat_slot=slot;seat_point=Book.SEATS[slot] if regional else SEAT
	_door_side=side
	current=v;line=source;aboard=true;inside=false;_look=Vector2.ZERO;_exit_retry=0.
	_boarding_stops=_stops(line);total_rides+=1
	current.tree_exiting.connect(_vehicle_exiting,CONNECT_ONE_SHOT)
	_clear_context()
	if is_instance_valid(session.handset):session.handset.pocket()
	actor.reset_motion();actor.stand_up();actor.enabled=false
	actor.first_person=false;actor.collision_shape.set_deferred("disabled",true)
	actor.avatar.set_first_person(false);actor.avatar.set_swimming(false)
	actor.avatar.set_instant_vehicle_pose(true,true)
	attach_passenger_pose(_seat_link,actor,current,seat_point,slot)
	_sync(0.,true)
	controls.vehicle_mode=true;controls.driver_controls=false;controls.reverse_selected=false
	controls.range_selector_active=false
	controls.reset_input();controls.queue_redraw()
	if not is_instance_valid(camera):
		camera=Camera3D.new();camera.name="SharedTaxiPassengerCamera";camera.far=5200.
		add_child(camera)
	_camera_tick(0.);camera.make_current()

# The player rides the real near Astra, in the same chassis-local physical
# seat as every civilian rider. Reusable by the native weighted-mesh gate.
static func attach_passenger_pose(link:RefCounted,who:CharacterBody3D,car:Node3D,point:Vector3,slot:int)->void:
	var pose_seat:=1 if slot<=0 else (3 if slot==3 else 2)
	link.attach(who,car,point,SeatLink.frame("opel_astra_g",pose_seat,point))
	# Traffic chassis has no RigidBody datum API. These are measured local
	# footwell ankle targets for the imported Astra shell; real limbs stay
	# fully rendered and unchanged in length.
	var z:=point.z-(.48 if pose_seat==1 else .225)
	var spread:=.105 if pose_seat==1 else .085
	var feet:Array[Vector3]=[Vector3(point.x-spread,.265,z),Vector3(point.x+spread,.265,z)]
	who.avatar.set_cabin_feet(car,feet,.12 if pose_seat==1 else .10)
	# Keep the arms in the passenger's own lap, leaving the neighbouring
	# rear seats available (the phone controller may then use its own grip).
	var wrist_y:=point.y+.20
	CabinFit.limb(car,who.avatar.skeleton,"L UpperArm","L Forearm","L Hand",Vector3(point.x-.095,wrist_y,point.z-.175),Vector3(-.45,-.8,.1))
	CabinFit.limb(car,who.avatar.skeleton,"R UpperArm","R Forearm","R Hand",Vector3(point.x+.095,wrist_y,point.z-.175),Vector3(.45,-.8,.1))

func _sync(dt:float,_snap:=false)->void:
	actor.yaw=current.global_rotation.y
	if actor.avatar.held_pose_update.is_valid():
		actor.avatar.update_motion(dt,Vector3.ZERO,true,false,true,0.,inside)

func _camera_tick(_dt:float)->void:
	if not is_instance_valid(camera) or not is_instance_valid(current):return
	if controls.phone_focus:return
	var delta:Vector2=controls.consume_look()*actor.sensitivity*.0022
	_look.x=wrapf(_look.x-delta.x,-PI,PI);_look.y=clampf(_look.y-delta.y*(-1.0 if actor.invert_y else 1.0),-.65,.62)
	var basis:=current.global_basis.orthonormalized()
	if inside:
		camera.global_transform=Transform3D(basis*Basis(Vector3.UP,_look.x)*Basis(Vector3.RIGHT,_look.y),current.to_global(seat_point+Vector3(0,.68,-.085)))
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
		_gesture_tick()
		_scan-=dt
		if _scan<=0.:
			_scan=.10;_advertise()
		return
	if not is_instance_valid(current) or not current.is_inside_tree():
		_leave(_last_safe);return
	if session._app_paused or not session._app_focused or controls.menu_open:return
	_sync(dt);_camera_tick(dt)
	_exit_retry=maxf(0.,_exit_retry-dt)
	if _exit_retry<=0. and _stops(line)>_boarding_stops and _at_stop(line,false):
		_exit_retry=.08
		var at:=_safe_exit(current,_exit_side(),line==school)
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
			var p:=_last_safe+_safe_basis*Vector3(_door_side*side,0,fore)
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
		if current.get_meta(HOLD,0)==get_instance_id():
			if current.has_meta(PLAYER_SLOT):current.remove_meta(PLAYER_SLOT)
			current.remove_meta(HOLD)
	if not is_instance_valid(actor) or not actor.is_inside_tree():_seat_link.release(actor)
	if is_instance_valid(actor) and actor.is_inside_tree():
		if is_instance_valid(session) and is_instance_valid(session.handset):session.handset.pocket()
		_seat_link.release(actor)
		if at.is_finite():actor.global_position=at;actor.last_safe_position=at
		actor.reset_physics_interpolation()
		actor.enabled=true;actor.first_person=_previous_fp
		if is_instance_valid(actor.avatar):
			actor.avatar.set_instant_vehicle_pose(false);actor.avatar.set_first_person(_previous_fp);actor.avatar.position=Vector3.ZERO
		if is_instance_valid(actor.collision_shape):actor.collision_shape.set_deferred("disabled",false)
		actor.reset_motion()
		if actor.is_inside_tree() and is_instance_valid(actor.camera):
			actor.pivot.rotation.y=actor.yaw;actor.pivot.rotation.x=actor.pitch
			actor.camera.reset_physics_interpolation();actor.camera.make_current()
	if is_instance_valid(controls) and controls.is_inside_tree():
		controls.vehicle_mode=false;controls.driver_controls=false;controls.reverse_selected=false;controls.reset_input();controls.queue_redraw()
	current=null;line=null;inside=false;_shown=0;seat_slot=-1;seat_point=SEAT;_active_unit={}

func _exit_tree()->void:
	_clear_context()
	if aboard:_leave(_last_safe)
