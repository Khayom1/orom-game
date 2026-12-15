extends Node
## Binds the vehicle, physical handset and LAN world to the existing lakeshore.
## All normal input still passes through the original movement/interaction system.
const Vehicle = preload("res://game/vehicle.gd")
const Lan = preload("res://game/lan_session.gd")
const Visual = preload("res://game/character_visual.gd")
const ResidentActivity = preload("res://game/resident_activity.gd")
const SharedObjects = preload("res://game/shared_objects.gd")
var game
var vehicle: RigidBody3D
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
var _last_world_publish := -1000
var _last_state := "offline"
var _saved_player_camera := false
var _boarding_start := Vector3.ZERO
var _boarding_clock := 0.0
var _exiting := false
var _exit_point := Vector3.ZERO
var _paused := false
var _ready_complete := false
var _awaiting_exit := false
var _phone_focus_pending := false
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
	vehicle.board_requested.connect(_board_requested)
	vehicle.exit_requested.connect(_exit_requested)
	car_camera = Camera3D.new()
	car_camera.name = "VehicleCamera"
	car_camera.near = 0.06
	car_camera.far = 240.0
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
	# Phone is a real 3D object, built only by its module. Its preview shares this World3D.
	var script: Script = load("res://game/phone.gd")
	if script != null:
		phone = script.new()
		if game.inspection or game.smoke_test or game.android_test: phone.save_directory="user://OROM-qa-phone"
		game.add_child(phone)
		phone.setup(game.player,game.climate,game.soundscape,game.life,game.lodges)
		phone.set_lan(lan)
		phone.state_changed.connect(_phone_state)
		phone.connect("notification_requested",func(text: String): game._show_subtitle(text,"",3.3))
	game.controls.context_pressed.connect(game.interaction.capture_context_target)
	game.life.voice_requested.disconnect(game.soundscape.voice)
	game.life.voice_requested.connect(_play_voice)
	for resident in game.life.humans:
		var activity:=ResidentActivity.new()
		resident.add_child(activity)
		activity.setup(resident,game.player)
		resident_activities.append(activity)
	objects=SharedObjects.new()
	objects.name="SharedObjects"
	add_child(objects)
	objects.setup(game,self)
	_ready_complete = true

func handle_action(action: StringName) -> bool:
	if not _ready_complete: return false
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
				if target != null and target in vehicle.doors:
					_request_panel.rpc_id(1,"vehicle",vehicle.doors.find(target))
			else:
				game.interaction.execute_vehicle_press(action==&"vehicle_hold")
			return true
		&"door_open", &"door_close":
			if _client():
				game.interaction.refresh_context()
				var target = game.interaction.target
				if target in vehicle.doors:
					_request_panel.rpc_id(1,"vehicle",vehicle.doors.find(target))
				elif target in game.lodges.doors:
					_request_panel.rpc_id(1,"lodge",game.lodges.doors.find(target))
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
	game.controls.phone_focus=focused
	game.controls.reset_input()
	if focused:
		game.player.avatar.set_first_person(false)
		game.player.reset_motion()
		vehicle.reset_controls()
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
	game.controls.queue_redraw()

func _board_requested(actor: Node3D, index: int) -> void:
	if actor!=game.player or transition or seat>=0: return
	if phone!=null: phone.put_away()
	if lan.is_connected_session():
		_publish_player()
		lan.request_seat(index)
	else:
		_start_board(index)

func _start_board(index: int) -> void:
	if not vehicle.board(game.player,index):
		game._show_subtitle("Курсӣ дастрас нест.","",2.5)
		return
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
			player.avatar.set_driving_pose(grips[0],grips[1],1.0 if seat==0 and not (phone!=null and phone.is_open) else 0.0)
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
		player.avatar.set_phone_pose(phone.hand_target(),phone.hold_weight if phone.is_open else 0.0,phone.model.global_basis)
		game.camera=phone.focus_camera if phone.focus_mode else (car_camera if seat>=0 else player.camera)
	else: game.camera=car_camera if seat>=0 else player.camera
	if active_speaker!=null and is_instance_valid(active_speaker):
		active_speaker.set_speech_energy(game.soundscape.speech_energy)
	_update_remote(delta)
	_sync_world()
	if lan.is_host() and int(lan.seat_owners.get(0,0))>1 and Time.get_ticks_msec()-_last_remote_control>550:
		vehicle.reset_controls()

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
	lan.publish_player_state({"position":game.player.global_position,"velocity":game.player.velocity,"yaw":game.player.yaw,"pose":_pose()})

func _sync_world() -> void:
	if not lan.is_connected_session(): return
	_publish_player()
	if not lan.is_host(): return
	# Collect the sizeable rigid-body/bird snapshot only when it can be sent.
	# LAN retains its own limit for callers outside this integration module.
	var now:=Time.get_ticks_msec()
	if now-_last_world_publish<Lan.STATE_INTERVAL_MS: return
	_last_world_publish=now
	var positions: Array[Vector3]=[]
	for i in 4: positions.append(vehicle.get_seat_position(i))
	lan.configure_vehicle_access(positions,vehicle.linear_velocity.length())
	var residents: Array=[]
	for human in game.life.humans:
		residents.append({"position":human.global_position,"velocity":human.velocity,"yaw":human.facing,"state":human.state,"seated":human.seated,"swimming":human.swimming})
	var doors: Array=[]
	for door in game.lodges.doors: doors.append(door.is_open)
	lan.publish_world_state({"clock":game.climate.elapsed_seconds,"vehicle":vehicle.get_network_state(),"residents":residents,"doors":doors,"objects":objects.capture_state() if objects!=null else {}})

func _world_state(snapshot: Dictionary) -> void:
	if not _client(): return
	var value: float=float(snapshot.get("clock",game.climate.elapsed_seconds))
	if is_finite(value) and value>=0: game.climate.elapsed_seconds=value
	if snapshot.get("vehicle") is Dictionary: vehicle.apply_network_state(snapshot.vehicle)
	if objects!=null and snapshot.get("objects") is Dictionary: objects.receive_state(snapshot.objects)
	world_target=snapshot

func _peer_state(id: int, state: Dictionary) -> void:
	if not remote_guests.has(id):
		var actor := preload("res://game/remote_guest.gd").new()
		actor.name="Guest_%d"%id
		game.add_child(actor)
		actor.global_position=state.position
		# Interpolated network avatars must never inject teleport impulses into
		# host-authoritative rigid suspension, even just after a seat release.
		vehicle.add_collision_exception_with(actor)
		for panel in vehicle.doors: panel.leaf.add_collision_exception_with(actor)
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
		var index: int=vehicle.seat_of(actor)
		if index>=0:
			vehicle.assign_network_occupant(null,index)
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
		var remote_seat: int=vehicle.seat_of(actor)
		var target: Vector3=vehicle.seat_transform(remote_seat).origin if remote_seat>=0 else state.position
		actor.global_position=actor.global_position.lerp(target,1.0-exp(-delta*13.0))
		var seated:bool=remote_seat>=0 or state.pose in ["sit","drive"]
		var facing:float=vehicle.global_rotation.y if remote_seat>=0 else state.yaw
		actor.state="phone" if state.pose=="phone" else "walk"
		actor.velocity=state.velocity
		actor.facing=facing
		actor.seated=seated
		visual.position=Vector3.ZERO
		if remote_seat>=0:
			# Rigid visual attachment avoids network interpolation dragging seated
			# shoulders behind their cabin. The excluded proxy collider still lerps.
			visual.global_position=target+vehicle.global_basis*Vehicle.SEAT_ANIMATION_OFFSET
			var grips:Array[Vector3]=vehicle.steering_hand_targets()
			visual.set_driving_pose(grips[0],grips[1],1.0 if remote_seat==0 else 0.0)
		else:
			visual.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
		visual.set_swimming(state.pose=="swim" and remote_seat<0)
		visual.update_motion(delta,Vector3.ZERO if remote_seat>=0 else state.velocity,seated,state.pose=="swim" and remote_seat<0,state.pose!="jump",facing,false)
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
			human.swimming=bool(state.get("swimming",false))
			if human.avatar!=null:
				human.avatar.set_swimming(bool(state.get("swimming",false)))
				human.avatar.update_motion(delta,state.get("velocity",Vector3.ZERO),bool(state.get("seated",false)),bool(state.get("swimming",false)),true,human.facing,false)
		var panels: Array=world_target.get("doors",[])
		for i in mini(panels.size(),game.lodges.doors.size()):
			game.lodges.doors[i]._set_open(bool(panels[i]),1000.0)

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
		if accepted: _start_board(index)
		else: game._show_subtitle(reason,"",3.0)
	elif index>=0 and accepted and remote_guests.has(id):
		vehicle.assign_network_occupant(remote_guests[id],index)

func _seats_changed(owners: Dictionary) -> void:
	for index in vehicle.occupants.keys():
		var actor=vehicle.occupants[index]
		if actor==game.player: continue
		var owner_id:=0
		for id in remote_guests:
			if remote_guests[id]==actor: owner_id=id
		if int(owners.get(index,0))!=owner_id:
			vehicle.assign_network_occupant(null,index)
	for index in owners:
		var id:=int(owners[index])
		if id!=lan.local_peer_id() and remote_guests.has(id) and vehicle.seat_of(remote_guests[id])<0:
			vehicle.assign_network_occupant(remote_guests[id],int(index))

func _remote_controls(_id: int, accelerator: float, steer: float, brake: float) -> void:
	_last_remote_control=Time.get_ticks_msec()
	vehicle.set_drive_input(accelerator,steer,brake)

func _session_changed(state: String, message: String) -> void:
	var previous:=_last_state
	_last_state=state
	var replica:=state=="connected"
	if state!=previous:
		_last_world_publish=-1000
		vehicle.set_network_authority(not replica)
		for human in game.life.humans: human.set_physics_process(not replica)
		game.life.set_process(not replica)
		if objects!=null: objects.role_changed(replica)
	if state in ["offline","failed","disconnected"]:
		for id in remote_guests.keys(): _peer_left(id)
		world_target={}
		# Losing a host leaves a safe, drivable local world, including an
		# existing local occupant. No frozen replica survives disconnection.
		if _awaiting_exit: _complete_exit()
	if state!=previous: game._show_subtitle(message,"",3.0)

func _can_start_session() -> String:
	if seat>=0 or transition:
		return "Барои оғоз ё пайвастани LAN аввал аз мошин фароед."
	if game.interaction.held!=null or game.interaction.busy:
		return "Аввал ашёи дар дастбударо гузоред."
	return ""

@rpc("any_peer","call_remote","reliable",2)
func _request_panel(kind: String,index: int) -> void:
	if not lan.is_host(): return
	var sender:=multiplayer.get_remote_sender_id()
	if not remote_guests.has(sender) or not _rpc_allowed(sender,"panel",240): return
	var panels: Array=vehicle.doors if kind=="vehicle" else game.lodges.doors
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
	if not lan.is_host() or int(lan.seat_owners.get(0,0))!=sender or not _rpc_allowed(sender,"equipment",350): return
	if kind=="lights": vehicle.toggle_lights()
	elif kind=="horn": vehicle.honk()

func _play_voice(path: String, at: Vector3, pitch: float) -> void:
	if active_speaker!=null and is_instance_valid(active_speaker): active_speaker.set_speech_energy(0.0)
	active_speaker=game.player.avatar
	var distance: float=game.player.global_position.distance_to(at)
	for human in game.life.humans:
		var d: float=(human.global_position+Vector3.UP*1.4).distance_to(at)
		if d<distance:
			distance=d
			active_speaker=human.avatar
	game.soundscape.voice(path,at,pitch)

func _notification(what: int) -> void:
	if not _ready_complete: return
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_paused=true
		_phone_focus_pending=false
		vehicle.reset_controls()
		if phone!=null: phone.set_focus(false)
		_update_input()
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]:
		_paused=false
		_update_input()

func _rpc_allowed(id: int,kind: String,interval: int) -> bool:
	var key := str(id)+":"+kind
	var now := Time.get_ticks_msec()
	if now-int(_rpc_times.get(key,-10000))<interval: return false
	_rpc_times[key]=now
	return true
