extends Node
## Optional opt-in private drive. Instantiates the stock Sarband body in the
## visitor's World3D; never reuses a main-world car, player, save, LAN or clock.
signal occupant_changed(aboard: bool)
const CAR = preload("res://game/vehicle.gd")
const ENTRY_STATIONS := [1.0, 18.0, 42.0, 74.0, 119.0, 172.0, 246.0, 390.0, 535.0, 670.0, 860.0]
var world: Node3D
var actor: CharacterBody3D
var controls: Control
var car: RigidBody3D
var camera: Camera3D
var label: Label
var aboard := false
var interior := false
var initial_station := -1.0
var recovering := false
var _seat_link:=preload("chassis_seat_constraint.gd").new()
var _staged_ticks := 0
var _phase := 0 # 0 select spawn, 1 settle chassis, 2 normal, -1 unavailable
var _saved_first_person := false
var _request := &""
var _look := Vector2.ZERO
var _loss_ticks := 0
var _safe := Transform3D.IDENTITY
var _message := ""
var _message_left := 0.0
var _paused_input := false

func setup(in_world: Node3D, walker: CharacterBody3D, touch: Control, ui: Control) -> bool:
	if not in_world.has_method("valid_visit_position") or not in_world.has_method("visit_floor_at"):
		return false
	if not is_instance_valid(in_world.get("corridor")) or not ResourceLoader.exists(CAR.MODEL_PATH):
		return false
	world=in_world;actor=walker;controls=touch
	label=Label.new();label.name="VisitSarbandStatus";label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_color_override("font_color",Color("#fff1d5"))
	label.add_theme_color_override("font_shadow_color",Color(0.04,.045,.055,.99))
	label.add_theme_constant_override("shadow_offset_x",2);label.add_theme_constant_override("shadow_offset_y",2)
	ui.add_child(label);label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	label.offset_left=-240.0;label.offset_right=240.0;label.offset_top=-62.0;label.offset_bottom=-27.0
	label.text="Мошин омода мешавад…"
	controls.reset_input();controls.enabled=false
	return true

func focus_position() -> Vector3:
	return car.global_position if is_instance_valid(car) and (aboard or _phase==1) else actor.global_position

func _message_for(value: String, time := 3.2) -> void:
	_message=value;_message_left=time

func _present(delta: float) -> void:
	_message_left=maxf(0.0,_message_left-delta)
	label.visible=controls.hud_visible and not controls.menu_open and (_phase in [0,1] or aboard or _message_left>0.0)
	if not label.visible:return
	if _message_left>0.0:label.text=_message
	elif _phase<2:label.text="Мошин омода мешавад…"
	elif aboard:label.text="%d км/соат"%roundi(car.movement_speed()*3.6)
	else:label.text=""

func tick(delta: float) -> void:
	if not is_instance_valid(actor) or not is_instance_valid(controls): return
	match _phase:
		0:
			_staged_ticks+=1
			if _staged_ticks>=5: _spawn()
		1:
			_staged_ticks+=1
			if _staged_ticks>=35:
				var step: Vector3=car.safe_exit_position(actor,0)
				if not step.is_finite() or not world.valid_visit_position(step):
					_fail("Назди мошин ҷои бехатар ёфт нашуд.")
				else:
					# The user explicitly chose the car visit. This first placement
					# is not a gameplay teleport. Reboarding later uses real reach.
					actor.global_position=step
					actor.last_safe_position=step
					_phase=2
					controls.enabled=true
					if not _board(): _message_for("Барои нишастан ба ронанда наздик шавед.")
		2:
			var q := _request
			_request=&""
			if aboard:
				if q==&"exit_vehicle":
					if _exit(): _present(delta);return
				_run_driver(delta)
			else:
				var near: bool = actor.global_position.distance_to(car.get_seat_position(0)) < 3.30 and car.movement_speed() < 0.70
				var context := &"vehicle_enter" if near else &""
				if controls.context_action!=context:
					controls.context_action=context;controls.context_label="Савор шудан" if near else ""
					controls.context_icon="hand";controls.queue_redraw()
				if q==&"vehicle_enter" and near: _board()
	_present(delta)

func _probe_ground(at: Vector3, expected: float) -> Dictionary:
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(at.x,expected+1.18,at.z),Vector3(at.x,expected-1.3,at.z),1|16)
	ray.exclude=[actor.get_rid()]
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or (hit.normal as Vector3).y<.8:return {}
	if absf(float(hit.position.y)-expected)>.37:return {}
	return hit

func _candidate(station: float) -> Transform3D:
	var route:Node3D=world.corridor
	var p:Vector3=route.point_at(station)
	var forward:Vector3=route.point_at(station+3.6)-route.point_at(maxf(0.0,station-3.0))
	forward.y=0.0
	if forward.length_squared()<.01:return Transform3D(Basis.IDENTITY,Vector3.INF)
	var basis:=Basis.looking_at(forward.normalized(),Vector3.UP)
	var hit:=_probe_ground(p,p.y)
	if hit.is_empty():return Transform3D(Basis.IDENTITY,Vector3.INF)
	var origin:Vector3=hit.position+Vector3.UP*.78
	if not world.valid_visit_position(origin):return Transform3D(Basis.IDENTITY,Vector3.INF)
	for wheel:Vector3 in CAR.ANCHORS:
		var at:=origin+basis*wheel
		if _probe_ground(at,float(hit.position.y)).is_empty():return Transform3D(Basis.IDENTITY,Vector3.INF)
	var check:=PhysicsShapeQueryParameters3D.new()
	var body:=BoxShape3D.new();body.size=Vector3(2.13,1.92,4.85);check.shape=body
	check.transform=Transform3D(basis,origin+Vector3.UP*.52);check.collision_mask=1|2|4|8|16
	check.exclude=[actor.get_rid()]
	if not world.get_world_3d().direct_space_state.intersect_shape(check,1).is_empty():
		return Transform3D(Basis.IDENTITY,Vector3.INF)
	return Transform3D(basis,origin)

func _spawn() -> void:
	if not is_instance_valid(world) or not is_instance_valid(world.corridor):
		_fail("Дар ин боздид мошин дастрас нест.");return
	var chosen:=Transform3D(Basis.IDENTITY,Vector3.INF)
	for station:float in ENTRY_STATIONS:
		chosen=_candidate(station)
		if chosen.origin.is_finite():
			initial_station=station;break
	if not chosen.origin.is_finite():
		_fail("Барои мошин ҷойи бехатар ёфт нашуд.");return
	car=CAR.new()
	car.position=world.to_local(chosen.origin)
	car.basis=world.global_basis.inverse()*chosen.basis
	# No callback to the stock sea datum: the private map is above that map's
	# logic and uses actual collider support checked above and on all exits.
	world.add_child(car)
	# The stock constructor adds a global lookup tag used by the main map.
	# A parked private visit car must not appear in that catalog or observers.
	car.remove_from_group("orom_vehicle")
	car.reset_controls()
	_safe=chosen
	camera=Camera3D.new();camera.name="VisitCarCamera";camera.near=.075;camera.far=5200. if is_instance_valid(world.get_node_or_null("RegionalVisualOnlyTerrain")) else 640.
	world.add_child(camera)
	_staged_ticks=0;_phase=1

func _fail(reason: String) -> void:
	if is_instance_valid(car):car.queue_free();car=null
	if is_instance_valid(camera):camera.queue_free();camera=null
	controls.reset_input();controls.enabled=true
	_phase=-1;_message_for(reason,7.0)

func _board() -> bool:
	if aboard or not is_instance_valid(car) or not car.board(actor,0):return false
	car.freeze=false
	car.sleeping=false
	_saved_first_person=actor.first_person
	actor.reset_motion();actor.stand_up()
	actor.collision_shape.set_deferred("disabled",true)
	actor.enabled=false
	actor.avatar.set_first_person(false)
	aboard=true;interior=false;_look=Vector2.ZERO
	actor.avatar.set_instant_vehicle_pose(true)
	var cushion:Vector3=car.SEAT_FEET[0]
	_seat_link.attach(actor,car,cushion,Transform3D(Basis(Vector3.UP,PI),cushion+CAR.SEAT_ANIMATION_OFFSET))
	camera.global_transform=car.camera_transform(false,0)
	camera.make_current()
	controls.context_action=&"";controls.context_label=""
	controls.vehicle_mode=true;controls.driver_controls=true;controls.reverse_selected=false
	controls.reset_input();controls.queue_redraw()
	car.reset_controls()
	occupant_changed.emit(true)
	return true

func _exit() -> bool:
	if car.movement_speed()>.70 or car.global_basis.y.dot(Vector3.UP)<.60:
		car.reset_controls();_message_for("Барои фаромадан мошинро боздоред.");return false
	var step: Vector3=car.safe_exit_position(actor,0)
	if not step.is_finite() or not world.valid_visit_position(step) or not car.leave(actor):
		car.reset_controls();_message_for("Ин ҷо барои фаромадан ҷойи бехатар нест.");return false
	# Keep the deliberately parked car where it actually stopped. Opening
	# its separate animating door must not bump the empty car down a slope.
	# Its collision and access remain; boarding resumes ordinary suspension.
	car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.freeze_mode=RigidBody3D.FREEZE_MODE_STATIC;car.freeze=true
	car.doors[0].set_open(true,1.6)
	_seat_link.release(actor)
	actor.global_position=step;actor.last_safe_position=step;actor.yaw=car.global_rotation.y
	actor.reset_physics_interpolation()
	actor.avatar.set_instant_vehicle_pose(false)
	actor.avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
	actor.avatar.position=Vector3.ZERO;actor.sitting=false;actor.first_person=_saved_first_person
	actor.collision_shape.set_deferred("disabled",false)
	actor.enabled=true;actor.reset_motion();actor.camera.make_current()
	controls.vehicle_mode=false;controls.driver_controls=false;controls.reverse_selected=false
	controls.reset_input();controls.queue_redraw()
	aboard=false;occupant_changed.emit(false)
	return true

func input_action(action: StringName) -> bool:
	if _phase!=2 or not is_instance_valid(car):return false
	if not aboard:
		if action==&"vehicle_enter":
			_request=action;return true
		return false
	match action:
		&"camera":
			interior=not interior;controls.consume_look();_look=Vector2.ZERO
			_update_camera(0.,true);camera.reset_physics_interpolation()
			return true
		&"exit_vehicle":
			_request=action;return true
		&"lights":
			car.toggle_lights();return true
		&"horn":
			car.honk();return true
		&"reverse":
			return true
	return false

func pause_inputs() -> void:
	_paused_input=true
	if is_instance_valid(controls):controls.reset_input()
	if is_instance_valid(car):car.reset_controls()
	_request=&""

func resume_inputs() -> void:
	_paused_input=false
	if is_instance_valid(controls):controls.reset_input()

func _run_driver(delta: float) -> void:
	actor.yaw=car.global_rotation.y
	var grips: Array[Vector3]=car.steering_hand_targets()
	actor.avatar.set_driving_pose(grips[0],grips[1],1.0,.72,car.steering_hand_bases(),true,car.steering_grip_frame())
	actor.avatar.set_swimming(false)
	actor.avatar.update_motion(delta,Vector3.ZERO,true,false,true,0.,interior)
	var at:=car.global_position;var up:=car.global_basis.y.dot(Vector3.UP)
	var valid:bool=world.valid_visit_position(at)
	var floor_y:float=world.visit_floor_at(at.x,at.z)
	if valid and up>.80 and car.wheel_contacts.count(true)>=3:
		_safe=Transform3D(Basis(Vector3.UP,car.global_rotation.y),at)
	var lost:=not valid or up<.40 or (is_finite(floor_y) and at.y<floor_y-4.0)
	_loss_ticks=_loss_ticks+1 if lost else 0
	if _loss_ticks>90:
		_return_to_safe()
		return
	var drive:Vector3=controls.drive_input()
	if not controls.enabled or _paused_input or lost:drive=Vector3(0,0,1)
	# Native vehicle obeys free steering. This look-ahead only brakes at the
	# private map's boundary and never forces the player onto the route.
	var ahead:=at+Vector3(car.linear_velocity.x,0,car.linear_velocity.z)*.56
	if not world.valid_visit_position(ahead):
		drive=Vector3(0,drive.y,1)
	car.set_drive_input(drive.x,drive.y,drive.z)
	_update_camera(delta)

func _return_to_safe() -> void:
	if recovering:return
	recovering=true;_loss_ticks=0;car.reset_controls()
	controls.reset_input()
	# Only after staying fallen/outside. No rewritten position in normal travel.
	var recovery:=Transform3D(_safe.basis,_safe.origin+Vector3.UP*.16)
	car.global_transform=recovery;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,recovery)
	PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY,Vector3.ZERO)
	PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY,Vector3.ZERO)
	world.set_visit_focus(recovery.origin)
	camera.global_transform=car.camera_transform(interior,0)
	_message_for("Ба ҷои бехатари охирин баргаштед.")
	recovering=false

func _update_camera(delta: float, snap:=false) -> void:
	var look:Vector2=controls.consume_look()*actor.sensitivity
	_look.x=clampf(_look.x-look.x*.0022,-1.18,1.18)
	_look.y=clampf(_look.y-look.y*.0022*(-1.0 if actor.invert_y else 1.0),-.57,.41)
	var desired: Transform3D=car.camera_transform(interior,0)
	camera.fov=78.0 if interior else 69.0
	if interior:
		desired.basis=desired.basis*Basis(Vector3.UP,_look.x)*Basis(Vector3.RIGHT,_look.y-.15)
		camera.global_transform=desired
	else:
		var target:=car.global_position+Vector3.UP*.67
		var off:=desired.origin-target
		off=off.rotated(Vector3.UP,_look.x)+Vector3.UP*(-_look.y)*2.2
		var wanted:=target+off
		var test:=PhysicsRayQueryParameters3D.create(target,wanted,1|4|16)
		test.exclude=[car.get_rid(),actor.get_rid()]
		for door in car.doors:test.exclude.append(door.leaf.get_rid())
		var hit:=world.get_world_3d().direct_space_state.intersect_ray(test)
		if not hit.is_empty():wanted=hit.position+hit.normal*.24
		if wanted.distance_squared_to(target)>.015:
			desired=Transform3D(Basis.looking_at(target-wanted,Vector3.UP),wanted)
		# Position stays collision-tested each frame. Smooth look only.
		camera.global_transform=Transform3D(desired.basis if snap else camera.global_basis.slerp(desired.basis,1.0-exp(-delta*16.0)),desired.origin)
	camera.make_current()
