extends Node
## Binds the vehicle, physical handset and LAN world to the existing lakeshore.
## All normal input still passes through the original movement/interaction system.
const VehicleDirectory = preload("res://game/vehicle_directory.gd")
const Vehicle = preload("res://game/vehicle.gd")
const Parking=preload("res://game/fleet_parking_stream.gd")
const FleetCatalog=preload("res://game/fleet_parking_catalog.gd")
const RuralPickup = preload("res://game/rural_pickup.gd")
const Lan = preload("res://game/lan_session.gd")
const Visual = preload("res://game/character_visual.gd")
const ResidentActivity = preload("res://game/resident_activity.gd")
const SharedObjects = preload("res://game/shared_objects.gd")
var game
var vehicle: RigidBody3D
var fleet: Array[RigidBody3D]=[] # Four existing legacy/LAN slots. Never append the parked fleet.
var parking:Node3D
var phone: Node3D
var lan: Node
var car_camera: Camera3D
var seat := -1
var interior := false
var transition := false
var car_look := Vector2.ZERO
var remote_guests := {}
var remote_states := {}
var remote_targets := {}
var world_target := {}
var active_speaker: Node3D
var _last_remote_control := 0
var _fleet_control_times := {}
var _loan_session_active := false
var _offline_guest_access: Array[bool]=[]
var _last_world_publish := -1000
var _last_state := "offline"
var _saved_player_camera := false
var _boarding_start := Vector3.ZERO
var _boarding_clock := 0.0
var _exiting := false
var _exit_point := Vector3.ZERO
var _paused := false
var _application_paused := false
var _application_focused := true
var _ready_complete := false
var _awaiting_exit := false
var _phone_focus_pending := false
var _pending_hand_kind: StringName = &""
var _pending_hand_target: WeakRef
var _pending_hand_water := Vector3.ZERO
var _pending_hand_age := 0.0
var _rpc_times := {}
var resident_activities: Array[Node3D]=[]
var objects: Node

func setup(owner_game: Node3D) -> void:
	game = owner_game
	# Resolve a requested close view after the handset has updated for this draw.
	process_priority=10
	vehicle = Vehicle.new()
	vehicle.configure(game._shore_height, game.climate)
	vehicle.position = Vector3(12,game._shore_height(12,12.5)+0.65,12.5)
	vehicle.rotation.y = -PI*0.5
	vehicle.audio_enabled = not game.smoke_test and not game.inspection
	game.add_child(vehicle)
	fleet.append(vehicle)
	var settlement: Node=game.get("settlement")
	if settlement!=null:
		for car in settlement.vehicles:
			if car is RigidBody3D and fleet.size()<Lan.MAX_VEHICLES: fleet.append(car)
	if game.get("rural_world")!=null:
		var work_car:=RuralPickup.new()
		work_car.configure_owned({"id":"bogiston_pickup","owner":"bog_aziz","home":"bog_home_03","at":Vector2(-235,840),"yaw":0.0,"color":Color(.60,.34,.13)},game._shore_height,game.climate)
		work_car.position=Vector3(-235,game._shore_height(-235,840)+.68,840)
		work_car.audio_enabled=not game.smoke_test and not game.inspection
		work_car.rotation.y=0;work_car.freeze=true;work_car.set_meta("stream_frozen",true)
		game.add_child(work_car);fleet.append(work_car)
	for i in fleet.size():
		var car: RigidBody3D=fleet[i]
		car.set_meta("fleet_index",i)
		if i==0:
			car.set_meta("vehicle_id","beach")
			car.set_meta("map_name","Мошини соҳил")
		else:
			car.set_meta("vehicle_id",str(car.get("vehicle_id")))
			car.set_meta("map_name",{"navruz":"Мошини Наврӯз","bahrom":"Мошини Баҳром","bog_aziz":"Пикапи Азиз"}.get(str(car.get("owner_id")),"Мошин"))
		car.board_requested.connect(_board_requested.bind(car))
		car.exit_requested.connect(_exit_requested)
		car.wildlife_disturbed.connect(game.life.notify_birds)
	car_camera = Camera3D.new()
	car_camera.name = "VehicleCamera"
	car_camera.near = 0.06
	car_camera.far = 640.0
	car_camera.fov = 69.0
	game.add_child(car_camera)
	lan = Lan.new()
	lan.name = "LAN"
	if game.inspection or game.smoke_test or game.android_test:
		lan.storage_path = "user://OROM-qa-lan.json"
	add_child(lan)
	lan.peer_state_changed.connect(_peer_state)
	lan.peer_left.connect(_peer_left)
	lan.world_state_received.connect(_world_state)
	lan.seat_result.connect(_seat_result)
	lan.seats_changed.connect(_seats_changed)
	lan.vehicle_control_received.connect(_remote_controls)
	lan.status_changed.connect(_session_changed)
	lan.before_session_start = _can_start_session
	lan.before_vehicle_action = _configure_fleet_access
	# Phone is a real 3D object, built only by its module. Its preview shares this World3D.
	var script: Script = load("res://game/phone.gd")
	if script != null:
		phone = script.new()
		if game.inspection or game.smoke_test or game.android_test: phone.save_directory="user://OROM-qa-phone"
		game.add_child(phone)
		phone.setup(game.player,game.climate,game.soundscape,game.life,game.lodges)
		phone.set_lan(lan)
		phone.rural_life=game.get("rural_life")
		phone.products=self
		phone.pose_driven_externally=true
		game.player.avatar.held_pose_update=_prepare_held_pose
		phone.state_changed.connect(_phone_state)
		phone.connect("notification_requested",func(text: String): game._show_subtitle(text,"",3.3))
	game.controls.context_pressed.connect(game.interaction.capture_context_target)
	game.life.voice_requested.disconnect(game.soundscape.voice)
	game.life.voice_requested.connect(_play_voice)
	if game.get("village")!=null:
		if game.village.voice_requested.is_connected(game.soundscape.voice): game.village.voice_requested.disconnect(game.soundscape.voice)
		game.village.voice_requested.connect(_play_voice)
	if game.get("rural_life")!=null:
		if game.rural_life.voice_requested.is_connected(game.soundscape.voice):game.rural_life.voice_requested.disconnect(game.soundscape.voice)
		game.rural_life.voice_requested.connect(_play_voice)
	for resident in game.life.humans:
		var activity:=ResidentActivity.new()
		resident.add_child(activity)
		activity.setup(resident,game.player)
		resident_activities.append(activity)
	objects=SharedObjects.new()
	objects.name="SharedObjects"
	add_child(objects)
	objects.setup(game,self)
	parking=Parking.new()
	parking.name="RuralFleetParking"
	add_child(parking)
	parking.setup(game)
	parking.attached.connect(_parked_car_attached)
	parking.detaching.connect(_parked_car_detaching)
	_ready_complete = true

func additional_fleet_catalog()->Dictionary:
	return FleetCatalog.specs()

func _parked_car_attached(car:RigidBody3D)->void:
	car.board_requested.connect(_board_requested.bind(car))
	car.exit_requested.connect(_exit_requested)
	car.wildlife_disturbed.connect(game.life.notify_birds)

func _parked_car_detaching(car:RigidBody3D)->void:
	# A recently used parked car may still be the idle selection. No caller
	# should retain a freed body when the normal boarding fallback is used.
	if vehicle==car and seat<0:vehicle=fleet[0]

func handle_action(action: StringName) -> bool:
	if not _ready_complete: return false
	if action in [&"phone",&"settings"]:_clear_pending_hand()
	if action in [&"pickup",&"water"] and phone!=null and (phone.is_open or phone.grip_weight>.001):
		game.interaction.refresh_context()
		if not game.interaction.busy and game.interaction.action==action:
			_pending_hand_kind=action
			_pending_hand_target=weakref(game.interaction.target) if is_instance_valid(game.interaction.target) else null
			_pending_hand_water=game.interaction.last_water_point
			_pending_hand_age=0.0
			phone.put_away()
		return true
	if objects!=null and objects.handle_action(action): return true
	match action:
		&"phone":
			if transition: return true
			if game.interaction.held != null:
				game._show_subtitle("Аввал сангро гузоред.","",2.5)
			elif phone != null:
				phone.toggle()
			return true
		&"camera":
			_cycle_camera()
			return true
		&"settings":
			_phone_focus_pending=false
			if phone!=null and phone.focus_mode:
				phone.set_focus(false)
				return false
		&"vehicle_enter", &"vehicle_hold":
			if action==&"vehicle_hold" and _client():
				var target = game.interaction.pinned_mechanism
				game.interaction.pinned_mechanism = null
				var address:=_vehicle_panel(target)
				if address.x>=0:
					_request_panel.rpc_id(1,"vehicle",address.y,address.x)
			else:
				game.interaction.execute_vehicle_press(action==&"vehicle_hold")
			return true
		&"door_open", &"door_close":
			if _client():
				game.interaction.refresh_context()
				var target = game.interaction.target
				var address:=_vehicle_panel(target)
				if address.x>=0:
					_request_panel.rpc_id(1,"vehicle",address.y,address.x)
				elif target in game.lodges.doors:
					_request_panel.rpc_id(1,"lodge",game.lodges.doors.find(target))
				elif game.get("settlement")!=null and target in game.settlement.doors:
					_request_panel.rpc_id(1,"village",game.settlement.doors.find(target))
				elif game.get("rural_world")!=null:
					var rural_address: Vector2i=game.rural_world.door_address(target)
					if rural_address.x>=0:_request_panel.rpc_id(1,"rural",rural_address.y,rural_address.x)
				return true
		&"exit_vehicle":
			if seat>=0 and not transition:
				if not vehicle.request_exit(game.player): game._show_subtitle("Аввал мошинро боздоред ва ҷойи баромадро холӣ кунед.","",3.0)
			return true
		&"lights":
			if seat==0:
				if _client(): _request_equipment.rpc_id(1,"lights")
				else: vehicle.toggle_lights()
			return true
		&"horn":
			if seat==0:
				if _client(): _request_equipment.rpc_id(1,"horn")
				else: vehicle.honk()
			return true
		&"reverse": return true
	return false

func _cycle_camera() -> void:
	if transition: return
	if _phone_focus_pending:
		_phone_focus_pending=false
		if seat>=0:interior=false
		else:game.player.first_person=false
		return
	if phone!=null and phone.is_open:
		if phone.focus_mode:
			phone.set_focus(false)
			if seat>=0: interior=false
			else: game.player.first_person=false
		elif (seat>=0 and interior) or (seat<0 and game.player.first_person):
			_phone_focus_pending=true
			_try_phone_focus()
		elif seat>=0: interior=true
		else: game.player.first_person=true
	elif seat>=0: interior=not interior
	else: game.player.toggle_camera()

func _process(_delta: float) -> void:
	if _ready_complete and _client(): _reconcile_rural_driver()
	if _phone_focus_pending:_try_phone_focus()

func _try_phone_focus() -> void:
	if not _ready_complete or phone==null or not phone.is_open or _paused or transition or game.settings_panel.visible:
		_phone_focus_pending=false
		return
	if phone.hold_weight<0.999 or not game.player.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform):
		return
	_phone_focus_pending=false
	phone.set_focus(true)

func _phone_state(_open: bool, focused: bool) -> void:
	if not _open or focused:_phone_focus_pending=false
	var focus_changed:bool=game.controls.phone_focus!=focused
	game.controls.phone_focus=focused
	# Drawing/pocketing a handheld prop does not change input ownership. In
	# particular, automatic water pocketing must not discard the held joystick
	# finger or keyboard direction. Entering/leaving Phone Focus still clears
	# every owner so screen touches cannot become locomotion on release.
	if focus_changed:game.controls.reset_input()
	if focused:
		game.player.avatar.set_first_person(false)
		game.player.reset_motion()
		if seat==0: vehicle.reset_controls()
	else:
		if seat>=0: car_camera.make_current()
		else: game.player.camera.make_current()
	_update_input()

func _update_input() -> void:
	if game==null: return
	var focus: bool = phone!=null and phone.focus_mode
	var available: bool = not game.settings_panel.visible and not _paused and not transition
	game.player.enabled = available and seat<0 and not focus
	game.controls.enabled = available
	game.controls.phone_focus=focus
	game.controls.vehicle_mode=seat>=0
	game.controls.driver_controls=seat==0
	game.controls.set_swimming_mode(game.player.swimming and seat<0)
	game.controls.queue_redraw()

func _board_requested(actor: Node3D, index: int, source: RigidBody3D=null) -> void:
	if actor!=game.player or transition or seat>=0: return
	if source==null: source=vehicle
	if source not in fleet and (parking==null or not parking.contains(source)):return
	if source.has_method("can_guest_board") and not source.can_guest_board(actor):
		var lender := str(VehicleDirectory.OWNER_NAMES.get(source.get_meta("owner_id",""),"соҳиби мошин"))
		game._show_subtitle("Аз %s иҷозат пурсед. Харита › Мошинҳо"%lender,"",4.0)
		return
	vehicle=source
	if phone!=null: phone.put_away()
	if lan.is_connected_session():
		_publish_player()
		if lan.is_host(): _configure_fleet_access()
		lan.request_seat(fleet.find(source)*4+index)
	else:
		_start_board(index)

func _start_board(index: int, accepted_by_host:=false) -> void:
	if accepted_by_host:
		# Only an authoritative seat-result enters this path. Rechecking delayed
		# replica speed after the grant could strand a real host reservation.
		vehicle.assign_network_occupant(game.player,index)
		vehicle.doors[index].set_open(true,1.8)
	elif not vehicle.board(game.player,index):
		game._show_subtitle("Курсӣ дастрас нест.","",2.5)
		return
	if parking!=null and parking.contains(vehicle):parking.wake_after_board(vehicle)
	seat=index
	transition=true
	_exiting=false
	_boarding_clock=0.0
	_boarding_start=game.player.global_position
	_saved_player_camera=game.player.first_person
	game.player.reset_motion()
	game.player.stand_up()
	game.player.collision_shape.set_deferred("disabled",true)
	game.controls.reset_input()
	car_look=Vector2.ZERO
	car_camera.global_transform=game.player.camera.global_transform
	_update_input()

func _exit_requested(actor: Node3D, point: Vector3) -> void:
	if actor!=game.player or transition: return
	if phone!=null: phone.put_away()
	transition=true
	_exiting=true
	_exit_point=point
	_boarding_clock=0.0
	_boarding_start=game.player.global_position
	game.controls.reset_input()
	vehicle.reset_controls()
	_update_input()

func _physics_process(delta: float) -> void:
	if not _ready_complete: return
	_update_input()
	_update_remote_control_watchdog()
	if _paused: return
	var player = game.player
	# Seat retargeting belongs to the visual, never the actor/collision anchor.
	player.avatar.position=Vector3.ZERO
	var focus: bool = phone!=null and phone.focus_mode
	if seat>=0:
		if transition and not _awaiting_exit:
			_boarding_clock+=delta
			var t := smoothstep(0.25,1.10,_boarding_clock)
			var destination: Vector3 = _exit_point if _exiting else vehicle.seat_transform(seat).origin
			player.global_position=_boarding_start.lerp(destination,t)
			if _boarding_clock>=1.10:
				transition=false
				if _exiting: _finish_exit()
		else:
			player.global_position=vehicle.seat_transform(seat).origin
		if seat>=0:
			player.yaw=vehicle.global_rotation.y
			var seat_blend:=1.0
			if transition:
				seat_blend=smoothstep(0.25,1.10,_boarding_clock)
				if _exiting: seat_blend=1.0-seat_blend
			player.avatar.global_position=player.global_position+vehicle.global_basis*Vehicle.SEAT_ANIMATION_OFFSET*seat_blend
			var grips: Array[Vector3] = vehicle.steering_hand_targets()
			player.avatar.set_driving_pose(grips[0],grips[1],1.0 if seat==0 and not (phone!=null and (phone.is_open or phone.hold_weight>0.006)) else 0.0,.72,vehicle.steering_hand_bases(),true,vehicle.steering_grip_frame())
			player.avatar.set_swimming(false)
			player.avatar.update_motion(delta,Vector3.ZERO,not _exiting,false,true,player.yaw,interior and not focus)
			var drive: Vector3 = game.controls.drive_input()
			if not game.controls.enabled or focus or transition: drive=Vector3(0,0,1)
			if lan.is_connected_session():
				lan.send_vehicle_controls(drive.x,drive.y,drive.z)
			elif seat==0: vehicle.set_drive_input(drive.x,drive.y,drive.z)
			_update_car_camera(delta,focus)
	elif focus:
		player.avatar.set_first_person(false)
		player.avatar.update_motion(delta,Vector3.ZERO,player.sitting,player.in_water,player.is_on_floor(),player.yaw,false)
	if phone!=null:
		game.camera=phone.focus_camera if phone.focus_mode else (car_camera if seat>=0 else player.camera)
	else: game.camera=car_camera if seat>=0 else player.camera
	_advance_pending_hand(delta)
	if active_speaker!=null and is_instance_valid(active_speaker):
		active_speaker.set_speech_energy(game.soundscape.speech_energy)
	_update_remote(delta)
	_sync_world()

func _update_remote_control_watchdog() -> void:
	if lan.is_host():
		for i in fleet.size():
			if int(lan.seat_owners.get(i*4,0))>1 and (_paused or Time.get_ticks_msec()-int(_fleet_control_times.get(i,0))>550):
				fleet[i].reset_controls()

func _clear_pending_hand() -> void:
	_pending_hand_kind=&"";_pending_hand_target=null;_pending_hand_age=0.0

func _advance_pending_hand(delta: float) -> void:
	if _pending_hand_kind.is_empty():return
	_pending_hand_age+=delta
	if _pending_hand_age>1.5 or _paused or transition or seat>=0 or not game.player.enabled or game.player.swimming or (phone!=null and phone.is_open):
		_clear_pending_hand();return
	if phone!=null and phone.grip_weight>.001:return
	var kind:=_pending_hand_kind
	var expected:Node3D=_pending_hand_target.get_ref() if _pending_hand_target!=null else null
	var expected_water:=_pending_hand_water
	_clear_pending_hand()
	game.interaction.refresh_context()
	if game.interaction.action!=kind:return
	if kind==&"pickup" and (not is_instance_valid(expected) or game.interaction.target!=expected):return
	if kind==&"water" and game.interaction.last_water_point.distance_to(expected_water)>.12:return
	# This is the same explicitly requested object, after a real pocket gesture.
	# Re-enter the normal action path so LAN still validates its ownership.
	game._handle_action(kind)

func _prepare_held_pose(delta: float) -> void:
	if not is_instance_valid(phone): return
	var player=game.player
	if player.swimming and phone.is_open:
		# Deep swimming needs the free arm. Pocket the owned phone through the
		# same reversible gesture; a held stone is never silently discarded.
		phone.put_away()
	if phone.sync_held_pose(delta,player.avatar.global_rotation.y-PI,seat!=0 or player.avatar._drive_weight<.001):
		player.avatar.set_phone_pose(phone.hand_target(),phone.grip_weight,phone.grip_basis())

func _update_car_camera(delta: float, focus: bool) -> void:
	if focus: return
	var look: Vector2 = game.controls.consume_look()
	car_look.x=clampf(car_look.x-look.x*0.0022,-1.35,1.35)
	car_look.y=clampf(car_look.y-look.y*0.0022,-0.65,0.45)
	var desired: Transform3D = vehicle.camera_transform(interior,seat)
	# A modest downward default and wider cabin lens keep both analog dials
	# in frame without moving the fixed eye or sacrificing the road view.
	car_camera.fov=78.0 if interior else 69.0
	if interior:
		desired.basis=desired.basis*Basis(Vector3.UP,car_look.x)*Basis(Vector3.RIGHT,car_look.y-0.18)
	elif car_look.length()>0.01:
		var target := vehicle.global_position+Vector3.UP*0.7
		var offset := desired.origin-target
		desired.origin=target+offset.rotated(Vector3.UP,car_look.x)
		desired.basis=Basis.looking_at(target-desired.origin,Vector3.UP)
	# An interior eye is fixed in cabin coordinates. World-space chase smoothing
	# lagged ~0.5 m at driving speed, moving the eye behind the seat/headrest.
	# Exterior cameras retain their deliberate chase lag; look input is separate.
	car_camera.global_transform=desired if interior else car_camera.global_transform.interpolate_with(desired,1.0-exp(-delta*12.0))
	car_camera.make_current()

func _finish_exit() -> void:
	if lan.is_connected_session():
		_awaiting_exit=true
		transition=true
		lan.release_seat()
		return
	_complete_exit()

func _complete_exit() -> void:
	_awaiting_exit=false
	transition=false
	var was_seat:=seat
	if lan.is_connected_session():
		# Host acknowledgement already removed this reservation; replicas must
		# not apply a second speed gate to a slightly delayed network snapshot.
		vehicle.assign_network_occupant(null,was_seat)
	elif not vehicle.leave(game.player):
		_exiting=false
		return
	seat=-1
	_exiting=false
	game.player.global_position=_exit_point
	game.player.collision_shape.set_deferred("disabled",false)
	game.player.avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
	game.player.avatar.position=Vector3.ZERO
	game.player.sitting=false
	game.player.first_person=_saved_player_camera
	game.player.reset_motion()
	game.player.camera.make_current()
	vehicle.doors[was_seat].set_open(true,1.6)
	_update_input()

func _client() -> bool:
	return lan!=null and lan.is_connected_session() and not lan.is_host()

func _pose() -> String:
	if seat>=0: return "drive" if seat==0 else "sit"
	if phone!=null and phone.is_open: return "phone"
	if game.player.swimming: return "swim"
	if game.player.sitting: return "sit"
	if not game.player.is_on_floor(): return "jump"
	if game.player.locomotion_speed>2.7: return "run"
	return "walk" if game.player.locomotion_speed>0.15 else "idle"

func _publish_player() -> void:
	var pose:=_pose()
	# Third-person swimming can travel across the look direction. Replicate the
	# evaluated torso heading so the remote inclined body faces the same way.
	var facing:float=game.player.avatar.rotation.y-PI if pose=="swim" and game.player.avatar!=null else game.player.yaw
	lan.publish_player_state({"position":game.player.global_position,"velocity":game.player.velocity,"yaw":facing,"pose":pose})

func _sync_world() -> void:
	if not lan.is_connected_session(): return
	_publish_player()
	if not lan.is_host(): return
	# Collect the sizeable rigid-body/bird snapshot only when it can be sent.
	# LAN retains its own limit for callers outside this integration module.
	var now:=Time.get_ticks_msec()
	if now-_last_world_publish<Lan.STATE_INTERVAL_MS: return
	_last_world_publish=now
	_configure_fleet_access()
	var residents: Array=[]
	for human in game.life.humans:
		residents.append({"position":human.global_position,"velocity":human.velocity,"yaw":human.facing,"state":human.state,"seated":human.seated,"swimming":human.swimming})
	var doors: Array=[]
	for door in game.lodges.doors: doors.append(door.is_open)
	var cars: Array=[]
	var loans: Array=[]
	for car in fleet:
		cars.append(car.get_network_state())
		loans.append(bool(car.get("guest_access")) if car.has_method("set_guest_access") else true)
	var village_doors: Array=[]
	if game.get("settlement")!=null:
		for door in game.settlement.doors: village_doors.append(door.is_open)
	lan.publish_world_state({"clock":game.climate.elapsed_seconds,"vehicle":fleet[0].get_network_state(),"vehicles":cars,"loans":loans,"residents":residents,"doors":doors,"village_doors":village_doors,"village":game.village.capture_state() if game.get("village")!=null else {},"objects":objects.capture_state() if objects!=null else {},"rural_world":game.rural_world.capture_state() if game.get("rural_world")!=null else {},"rural_life":game.rural_life.capture_state() if game.get("rural_life")!=null else {},"rural_fauna":game.rural_fauna.capture_state() if game.get("rural_fauna")!=null else {}})

func _configure_fleet_access() -> void:
	var rows: Array=[]
	for car in fleet:
		var positions: Array[Vector3]=[]
		for i in 4: positions.append(car.get_seat_position(i))
		rows.append({"positions":positions,"speed":car.movement_speed(),"available":bool(car.get("guest_access")) if car.has_method("set_guest_access") else true,"reserved":[not str(car.get_meta("npc_driver_reserved","")).is_empty(),false,false,false]})
	lan.configure_fleet_access(rows)

func _world_state(snapshot: Dictionary) -> void:
	if not _client(): return
	var value: float=float(snapshot.get("clock",game.climate.elapsed_seconds))
	if is_finite(value) and value>=0: game.climate.elapsed_seconds=value
	var cars: Variant=snapshot.get("vehicles")
	if cars is Array and cars.size()==fleet.size():
		for i in fleet.size():
			if cars[i] is Dictionary: fleet[i].apply_network_state(cars[i])
	elif snapshot.get("vehicle") is Dictionary: fleet[0].apply_network_state(snapshot.vehicle)
	var loans: Variant=snapshot.get("loans")
	if loans is Array and loans.size()==fleet.size():
		for i in fleet.size():
			if loans[i] is bool and fleet[i].has_method("set_guest_access"): fleet[i].set_guest_access(loans[i])
	if game.get("village")!=null and snapshot.get("village") is Dictionary: game.village.receive_state(snapshot.village)
	if objects!=null and snapshot.get("objects") is Dictionary: objects.receive_state(snapshot.objects)
	if game.get("rural_world")!=null and snapshot.get("rural_world") is Dictionary:game.rural_world.receive_state(snapshot.rural_world)
	if game.get("rural_life")!=null and snapshot.get("rural_life") is Dictionary:game.rural_life.receive_state(snapshot.rural_life)
	if game.get("rural_fauna")!=null and snapshot.get("rural_fauna") is Dictionary:game.rural_fauna.receive_state(snapshot.rural_fauna)
	world_target=snapshot

func _peer_state(id: int, state: Dictionary) -> void:
	if not remote_guests.has(id):
		var actor := preload("res://game/remote_guest.gd").new()
		actor.name="Guest_%d"%id
		game.add_child(actor)
		actor.global_position=state.position
		# Interpolated network avatars must never inject teleport impulses into
		# host-authoritative rigid suspension, even just after a seat release.
		for car in fleet:
			car.add_collision_exception_with(actor)
			for panel in car.doors: panel.leaf.add_collision_exception_with(actor)
		var visual:=Visual.new()
		visual.model_index=1+(remote_guests.size()%6)
		actor.add_child(visual)
		actor.avatar=visual
		var activity:=ResidentActivity.new()
		actor.add_child(activity)
		activity.setup(actor,game.player)
		remote_guests[id]=actor
		remote_targets[id]=visual
	remote_states[id]=state
	# Reliable seat ownership can precede the first unreliable pose packet.
	_seats_changed(lan.seat_owners)

func _peer_left(id: int) -> void:
	if remote_guests.has(id):
		var actor: Node3D=remote_guests[id]
		for car in fleet:
			var index: int=car.seat_of(actor)
			if index>=0: car.assign_network_occupant(null,index)
		actor.queue_free()
	remote_guests.erase(id)
	remote_states.erase(id)
	remote_targets.erase(id)

func _update_remote(delta: float) -> void:
	for id in remote_guests:
		if not remote_states.has(id): continue
		var actor: CharacterBody3D=remote_guests[id]
		var state: Dictionary=remote_states[id]
		var visual: Node3D=remote_targets[id]
		var remote_car: RigidBody3D=_actor_vehicle(actor)
		var remote_seat: int=remote_car.seat_of(actor) if remote_car!=null else -1
		var target: Vector3=remote_car.seat_transform(remote_seat).origin if remote_seat>=0 else state.position
		actor.global_position=actor.global_position.lerp(target,1.0-exp(-delta*13.0))
		var seated:bool=remote_seat>=0 or state.pose in ["sit","drive"]
		var facing:float=remote_car.global_rotation.y if remote_seat>=0 else state.yaw
		actor.state="phone" if state.pose=="phone" else "walk"
		actor.velocity=state.velocity
		actor.facing=facing
		actor.seated=seated
		visual.position=Vector3.ZERO
		if remote_seat>=0:
			# Rigid visual attachment avoids network interpolation dragging seated
			# shoulders behind their cabin. The excluded proxy collider still lerps.
			visual.global_position=target+remote_car.global_basis*Vehicle.SEAT_ANIMATION_OFFSET
			var grips:Array[Vector3]=remote_car.steering_hand_targets()
			visual.set_driving_pose(grips[0],grips[1],1.0 if remote_seat==0 else 0.0,.72,remote_car.steering_hand_bases(),true,remote_car.steering_grip_frame())
		else:
			visual.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
		actor.prepare_network_swim(delta,state.pose=="swim" and remote_seat<0)
		visual.update_motion(delta,Vector3.ZERO if remote_seat>=0 else state.velocity,seated,actor.in_water and remote_seat<0,state.pose!="jump" and not actor.swimming,facing,false)
		actor.sync_swim_collision()
	if _client():
		var residents: Array=world_target.get("residents",[])
		for i in mini(residents.size(),game.life.humans.size()):
			var state: Dictionary=residents[i]
			if not state.get("position") is Vector3 or not state.position.is_finite(): continue
			var human=game.life.humans[i]
			human.global_position=human.global_position.lerp(state.position,1.0-exp(-delta*12.0))
			human.facing=float(state.get("yaw",0.0))
			human.state=str(state.get("state","view"))
			human.route.clear()
			human.velocity=state.get("velocity",Vector3.ZERO)
			human.seated=bool(state.get("seated",false))
			human.prepare_network_swim(delta,bool(state.get("swimming",false)))
			if human.avatar!=null:
				human.avatar.update_motion(delta,state.get("velocity",Vector3.ZERO),bool(state.get("seated",false)),human.in_water,not human.swimming,human.facing,false)
			human.sync_swim_collision()
			human.emit_water_stroke()
		var panels: Array=world_target.get("doors",[])
		for i in mini(panels.size(),game.lodges.doors.size()):
			game.lodges.doors[i]._set_open(bool(panels[i]),1000.0)
		if game.get("settlement")!=null:
			var village_panels: Array=world_target.get("village_doors",[])
			for i in mini(village_panels.size(),game.settlement.doors.size()):
				game.settlement.doors[i]._set_open(bool(village_panels[i]),1000.0)

func _actor_vehicle(actor: Node3D) -> RigidBody3D:
	for car in fleet:
		if car.seat_of(actor)>=0: return car
	return null

func _vehicle_panel(panel: Node) -> Vector2i:
	if panel==null: return Vector2i(-1,-1)
	for i in fleet.size():
		var index: int=fleet[i].doors.find(panel)
		if index>=0: return Vector2i(i,index)
	return Vector2i(-1,-1)

func _seat_result(id: int, index: int, accepted: bool, reason: String) -> void:
	if id==lan.local_peer_id():
		if index==-1:
			if _awaiting_exit and accepted: _complete_exit()
			elif _awaiting_exit:
				_awaiting_exit=false
				transition=false
				_exiting=false
				game._show_subtitle(reason,"",3.0)
			return
		if accepted and index>=0 and index<fleet.size()*4:
			vehicle=fleet[int(index/4)]
			_start_board(index%4,true)
		else: game._show_subtitle(reason,"",3.0)
	elif index>=0 and index<fleet.size()*4 and accepted and remote_guests.has(id):
		fleet[int(index/4)].assign_network_occupant(remote_guests[id],index%4)

func _seats_changed(owners: Dictionary) -> void:
	for car_index in fleet.size():
		var car: RigidBody3D=fleet[car_index]
		for index in car.occupants.keys():
			var actor=car.occupants[index]
			if actor==game.player: continue
			# A host NPC is a separate authority, never an ENet peer ID.
			if is_instance_valid(actor) and game.get("rural_life")!=null and game.rural_life.owns(actor): continue
			var owner_id:=0
			for id in remote_guests:
				if remote_guests[id]==actor: owner_id=id
			if int(owners.get(car_index*4+int(index),0))!=owner_id:
				car.assign_network_occupant(null,index)
	for index in owners:
		if not index is int or index<0 or index>=fleet.size()*4: continue
		var id:=int(owners[index])
		var car: RigidBody3D=fleet[int(index/4)]
		if id!=lan.local_peer_id() and remote_guests.has(id) and car.seat_of(remote_guests[id])<0:
			car.assign_network_occupant(remote_guests[id],int(index)%4)

func _reconcile_rural_driver() -> void:
	if game.get("rural_life")==null:return
	for car in fleet:
		if str(car.get_meta("vehicle_id",""))!="bogiston_pickup":continue
		var actor:=_owner_by_id("bog_aziz")
		var seated:bool=actor!=null and bool(actor.get_meta("npc_trip_active",false)) and str(actor.get_meta("npc_vehicle_id",""))=="bogiston_pickup" and int(actor.get_meta("npc_vehicle_seat",-1))==0
		if seated and car.seat_of(actor)!=0:car.assign_network_occupant(actor,0)
		elif not seated:
			var old:Node3D=car.occupants.get(0)
			if is_instance_valid(old) and str(old.get("actor_id"))=="bog_aziz":car.assign_network_occupant(null,0)

func _remote_controls(id: int, accelerator: float, steer: float, brake: float) -> void:
	var car_index: int=lan.driver_vehicle(id)
	if car_index<0 or car_index>=fleet.size(): return
	if _paused:
		# Keep the real seat owner, but never retain propulsion received while
		# this host is backgrounded. Only a later foreground packet may drive.
		fleet[car_index].reset_controls()
		return
	_last_remote_control=Time.get_ticks_msec()
	_fleet_control_times[car_index]=_last_remote_control
	fleet[car_index].set_drive_input(accelerator,steer,brake)

func _session_changed(state: String, message: String) -> void:
	_clear_pending_hand()
	var previous:=_last_state
	_last_state=state
	var replica:=state=="connected"
	if state!=previous:
		_last_world_publish=-1000
		for car in fleet: car.set_network_authority(not replica)
		for human in game.life.humans: human.set_physics_process(not replica)
		game.life.set_process(not replica)
		if objects!=null: objects.role_changed(replica)
		if game.get("village")!=null: game.village.role_changed(replica)
		if game.get("rural_life")!=null: game.rural_life.role_changed(replica)
		if game.get("rural_fauna")!=null: game.rural_fauna.role_changed(replica)
	_update_loan_session(state)
	if state in ["offline","failed","disconnected"]:
		for id in remote_guests.keys(): _peer_left(id)
		world_target={}
		# Losing a host leaves a safe, drivable local world, including an
		# existing local occupant. No frozen replica survives disconnection.
		if _awaiting_exit: _complete_exit()
	if state!=previous: game._show_subtitle(message,"",3.0)

func _can_start_session() -> String:
	if game.get("rural_life")!=null and game.rural_life.has_method("prepare_world_restore") and not game.rural_life.prepare_world_restore():
		return "То таваққуф ва фаромадани соҳиби мошин каме мунтазир шавед."
	if seat>=0 or transition:
		return "Барои оғоз ё пайвастани LAN аввал аз мошин фароед."
	if game.interaction.held!=null or game.interaction.busy:
		return "Аввал ашёи дар дастбударо гузоред."
	if parking!=null and not parking.prepare_lan():
		return "Аввал мошини умумиро боздоред, баъд LAN-ро оғоз кунед."
	return ""

@rpc("any_peer","call_remote","reliable",2)
func _request_panel(kind: String,index: int,car_index:=0) -> void:
	if not lan.is_host(): return
	var sender:=multiplayer.get_remote_sender_id()
	if not remote_guests.has(sender) or not _rpc_allowed(sender,"panel",240): return
	var panels: Array=[]
	if kind=="vehicle":
		if car_index<0 or car_index>=fleet.size(): return
		panels=fleet[car_index].doors
	elif kind=="lodge": panels=game.lodges.doors
	elif kind=="village" and game.get("settlement")!=null: panels=game.settlement.doors
	elif kind=="rural" and game.get("rural_world")!=null:
		var panel: Node3D=game.rural_world.door_at(car_index,index)
		if panel==null:return
		panels=[panel];index=0
	else: return
	if index<0 or index>=panels.size(): return
	var panel=panels[index]
	var actor: CharacterBody3D=remote_guests[sender]
	if actor.global_position.distance_to(panel.interaction_point())>3.1: return
	var ray:=PhysicsRayQueryParameters3D.create(actor.global_position+Vector3.UP*1.3,panel.interaction_point(),1|16)
	ray.exclude=[actor.get_rid()]
	var hit: Dictionary=game.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and not panel.is_ancestor_of(hit.collider) and (hit.position as Vector3).distance_to(panel.interaction_point())>0.15: return
	if kind=="vehicle": panel.hold_use(actor)
	else:
		if not panel.is_open or not panel._passage_busy(): panel._set_open(not panel.is_open,8.0)

@rpc("any_peer","call_remote","reliable",2)
func _request_equipment(kind: String) -> void:
	var sender:=multiplayer.get_remote_sender_id()
	if not lan.is_host() or not _rpc_allowed(sender,"equipment",350): return
	var car_index: int=lan.driver_vehicle(sender)
	if car_index<0 or car_index>=fleet.size(): return
	if kind=="lights": fleet[car_index].toggle_lights()
	elif kind=="horn": fleet[car_index].honk()

func request_vehicle_loan(owner: Node3D) -> void:
	if owner==null or not is_instance_valid(owner): return
	if not ((game.get("village")!=null and owner in game.village.humans) or (game.get("rural_life")!=null and game.rural_life.owns(owner))) or not owner.has_method("lending_offer"):return
	if owner.lending_offer().is_empty(): return
	var owner_id:=str(owner.get("actor_id"))
	if _client(): _request_loan.rpc_id(1,owner_id)
	else:
		if not _grant_loan(lan.local_peer_id() if lan.is_connected_session() else 1,owner_id):
			owner.lending_response(false)

func _owner_by_id(owner_id: String) -> Node3D:
	if game.get("village")!=null:
		for resident in game.village.humans:
			if str(resident.get("actor_id"))==owner_id: return resident
	if game.get("rural_life")!=null:
		if game.rural_life.has_method("resident_by_id"):
			var found:Node3D=game.rural_life.resident_by_id(owner_id)
			if found!=null:return found
		for simulation in game.rural_life.near_sites.values():
			for resident in simulation.humans:
				if str(resident.get("actor_id"))==owner_id:return resident
	return null

@rpc("any_peer","call_remote","reliable",2)
func _request_loan(owner_id: String) -> void:
	var sender:=multiplayer.get_remote_sender_id()
	if not lan.is_host() or not lan.peers.has(sender) or not remote_guests.has(sender): return
	if owner_id.length()>32 or not _rpc_allowed(sender,"loan",850): return
	# A real owner can be busy or newly obstructed since the client proposed
	# the action. Return an explicit refusal without changing any access flag.
	if _owner_by_id(owner_id)==null: return
	if not _grant_loan(sender,owner_id): _loan_response.rpc_id(sender,owner_id,false)

func _grant_loan(peer_id: int,owner_id: String) -> bool:
	if lan.is_connected_session() and not lan.is_host(): return false
	if lan.state=="connecting": return false
	var owner: Node3D=_owner_by_id(owner_id)
	var actor: Node3D=game.player if peer_id==1 else remote_guests.get(peer_id)
	if owner==null or actor==null: return false
	if not game._actor_available(owner,actor): return false
	if actor.global_position.distance_to(owner.global_position)>3.1: return false
	var car_index:=-1
	for i in range(1,fleet.size()):
		if str(fleet[i].get("owner_id"))==owner_id and fleet[i].has_method("set_guest_access"): car_index=i
	if car_index<1 or not owner.has_method("lending_offer") or owner.lending_offer()!=str(fleet[car_index].get("vehicle_id")): return false
	var from:=actor.global_position+Vector3.UP*1.3
	var to:=owner.global_position+Vector3.UP*1.3
	var query:=PhysicsRayQueryParameters3D.create(from,to,1|16)
	if actor is PhysicsBody3D: query.exclude=[actor.get_rid()]
	if not game.get_world_3d().direct_space_state.intersect_ray(query).is_empty(): return false
	fleet[car_index].set_guest_access(true)
	if lan.is_host():
		_configure_fleet_access()
		if lan.peers.size()>1: _receive_loan_access.rpc(car_index,true)
	if peer_id==1:
		owner.lending_response(true)
	elif lan.is_host():
		_loan_response.rpc_id(peer_id,owner_id,true)
	return true

@rpc("authority","call_remote","reliable",2)
func _receive_loan_access(car_index: int,allowed: bool) -> void:
	if not _client() or car_index<1 or car_index>=fleet.size(): return
	if fleet[car_index].has_method("set_guest_access"): fleet[car_index].set_guest_access(allowed)

@rpc("authority","call_remote","reliable",2)
func _loan_response(owner_id: String,granted: bool) -> void:
	if not _client(): return
	var owner:=_owner_by_id(owner_id)
	if owner!=null and owner.has_method("lending_response"): owner.lending_response(granted)

func offline_vehicle_access(car_index: int) -> bool:
	# Product receives LAN status before WorldSave. Preserve the private-world
	# permission even after session start has reset the live network access.
	if car_index<0 or car_index>=fleet.size(): return false
	if _loan_session_active and car_index<_offline_guest_access.size():
		return bool(_offline_guest_access[car_index])
	var car: RigidBody3D=fleet[car_index]
	return bool(car.get("guest_access")) if car.has_method("set_guest_access") else true

func _update_loan_session(state: String) -> void:
	var active:=state in ["hosting","connecting","connected"]
	if active and not _loan_session_active:
		_offline_guest_access.clear()
		for car in fleet:
			var owned: bool=car.has_method("set_guest_access")
			_offline_guest_access.append(bool(car.get("guest_access")) if owned else true)
			if owned: car.set_guest_access(false)
		_loan_session_active=true
	elif not active and _loan_session_active:
		for i in fleet.size():
			if fleet[i].has_method("set_guest_access") and i<_offline_guest_access.size():
				fleet[i].set_guest_access(_offline_guest_access[i])
		_offline_guest_access.clear()
		_loan_session_active=false

func _play_voice(path: String, at: Vector3, pitch: float) -> void:
	if active_speaker!=null and is_instance_valid(active_speaker): active_speaker.set_speech_energy(0.0)
	active_speaker=game.player.avatar
	var distance: float=game.player.global_position.distance_to(at)
	for human in game.life.humans:
		var d: float=(human.global_position+Vector3.UP*1.4).distance_to(at)
		if d<distance:
			distance=d
			active_speaker=human.avatar
	if game.get("village")!=null:
		for human in game.village.humans:
			var d: float=(human.global_position+Vector3.UP*1.4).distance_to(at)
			if d<distance:
				distance=d
				active_speaker=human.avatar
	if game.get("rural_life")!=null:
		for simulation in game.rural_life.near_sites.values():
			for human in simulation.humans:
				var d:float=(human.global_position+Vector3.UP*1.4).distance_to(at)
				if d<distance:distance=d;active_speaker=human.avatar
	game.soundscape.voice(path,at,pitch)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_application_paused=true
		NOTIFICATION_APPLICATION_FOCUS_OUT:_application_focused=false
		NOTIFICATION_APPLICATION_RESUMED:_application_paused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_application_focused=true
		_:return
	var blocked:bool=_application_paused or not _application_focused
	if blocked==_paused:return
	_paused=blocked
	if not _ready_complete:return
	if blocked:
		_clear_pending_hand()
		_phone_focus_pending=false
		if seat==0: vehicle.reset_controls()
		_update_remote_control_watchdog()
		if phone!=null: phone.set_focus(false)
	_update_input()

func _rpc_allowed(id: int,kind: String,interval: int) -> bool:
	var key := str(id)+":"+kind
	var now := Time.get_ticks_msec()
	if now-int(_rpc_times.get(key,-10000))<interval: return false
	_rpc_times[key]=now
	return true

func request_rural_service(site_id:String,action:String) -> void:
	if _client():_request_rural_service.rpc_id(1,site_id,action)

@rpc("any_peer","call_remote","reliable",2)
func _request_rural_service(site_id:String,action:String) -> void:
	var sender:=multiplayer.get_remote_sender_id()
	if not lan.is_host() or not lan.peers.has(sender) or not remote_guests.has(sender) or not _rpc_allowed(sender,"rural_service",750):return
	if site_id not in ["bogiston","chashmasor",""] or action not in ["bread","tea","eat"] or game.get("rural_life")==null:return
	var profile:=str(lan.peers[sender].get("profile",""))
	if profile.is_empty():return
	var result: Dictionary
	if action=="eat": result=game.rural_life.eat_for_peer(profile,remote_guests[sender])
	else:result=game.rural_life.service_for_peer(profile,site_id,remote_guests[sender],action)
	_rural_service_result.rpc_id(sender,result)

@rpc("authority","call_remote","reliable",2)
func _rural_service_result(result:Dictionary) -> void:
	if not _client() or str(result.get("text","")).length()>400:return
	if result.get("inventory") is Dictionary and game.get("rural_life")!=null:game.rural_life.apply_service_inventory(result.inventory)
	game._show_subtitle(str(result.get("text","")),"",4.5)
	if phone!=null and phone.ui.current_app=="companion":phone.ui.open_app("companion")

func eat_rural_food() -> Dictionary:
	if game.get("rural_life")==null:return {"ok":false,"text":"Захира дастрас нест."}
	if _client():request_rural_service("","eat");return {"ok":false,"text":"Дархост фиристода шуд."}
	return game.rural_life.eat_food(game.player)

func request_rural_talk(actor:Node3D,kind:StringName) -> void:
	if _client() and actor!=null and kind in [&"talk",&"observe"]:
		_request_rural_talk.rpc_id(1,str(actor.get("actor_id")),str(kind))

@rpc("any_peer","call_remote","reliable",2)
func _request_rural_talk(actor_id:String,kind:String) -> void:
	var sender:=multiplayer.get_remote_sender_id()
	if not lan.is_host() or not lan.peers.has(sender) or not remote_guests.has(sender) or not _rpc_allowed(sender,"rural_talk",1400):return
	if actor_id.length()>32 or kind not in ["talk","observe"] or game.get("rural_life")==null:return
	var actor:=_owner_by_id(actor_id)
	if actor==null or not game.rural_life.owns(actor):return
	var profile:=str(lan.peers[sender].get("profile",""))
	if profile.is_empty():return
	var result:Dictionary=game.rural_life.interact_for_peer(profile,actor,&"talk",remote_guests[sender])
	if not result.get("ok",false):return
	# Only authored output from the host. Never accept client-provided speech paths.
	_rural_talk_result.rpc_id(sender,actor_id,str(result.get("text","")).left(500),str(result.get("speaker","")).left(80),clampf(float(result.get("duration",4)),1,12),str(result.get("voice_path","")),clampf(float(result.get("pitch",1)),.7,1.4))

@rpc("authority","call_remote","reliable",2)
func _rural_talk_result(actor_id:String,text:String,speaker:String,duration:float,voice_path:String,pitch:float) -> void:
	if not _client() or actor_id.length()>32 or text.length()>500 or speaker.length()>80 or not is_finite(duration) or not is_finite(pitch):return
	game._show_subtitle(text,speaker,clampf(duration,1,12))
	var actor:=_owner_by_id(actor_id)
	if actor!=null and voice_path.begins_with("res://assets/audio/voices/tg/") and ResourceLoader.exists(voice_path):_play_voice(voice_path,actor.global_position+Vector3.UP*1.4,clampf(pitch,.7,1.4))

func prepare_world_restore() -> void:
	# Restoration is a deliberate world replacement, including the local camera
	# and capsule; do not leave a stale seat transition running in the old world.
	for car in fleet:
		var index:int=car.seat_of(game.player)
		if index>=0:car.assign_network_occupant(null,index)
		car.reset_controls()
	seat=-1;transition=false;_exiting=false;_awaiting_exit=false;_phone_focus_pending=false
	_clear_pending_hand()
	if phone!=null:phone.put_away()
	game.player.collision_shape.set_deferred("disabled",false)
	game.player.avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
	game.player.avatar.position=Vector3.ZERO;game.player.sitting=false
	game.player.camera.make_current();game.player.reset_motion();game.controls.reset_input()
