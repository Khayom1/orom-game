extends SceneTree
## Runs the shipped main scene, exercising transitions between independent systems.
const Scene=preload("res://game/main.tscn")
var game: Node3D
var checks: Array[Dictionary]=[]

func _initialize() -> void: _run.call_deferred()
func frames(n: int) -> void:
	for i in n: await physics_frame
func check(title: String, passed: bool, detail: Variant="") -> void:
	checks.append({"test":title,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+title+" "+str(detail))
func key(code: Key, pressed: bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func stand_at_door(index: int) -> void:
	var vehicle=game.products.vehicle
	var point: Vector3=vehicle.global_transform*Vector3(-1.7 if index%2==0 else 1.7,0,0.1 if index<2 else 1.2)
	point.y=game._shore_height(point.x,point.z)+0.04
	game.player.global_position=point;game.player.reset_motion()
	game.player.first_person=true
	await frames(12)
	var difference: Vector3=vehicle.doors[index].interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-difference.x,-difference.z)
	game.player.pitch=clampf(asin(difference.normalized().y),-1.18,0.68)
	await frames(15)

func _run() -> void:
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	Engine.max_fps=60
	await frames(30)
	var product=game.products
	var phone=product.phone
	var vehicle=product.vehicle
	check("main scene initializes complete vehicle phone and LAN",game.initialized and phone!=null and vehicle.doors.size()==6 and product.lan.state=="offline")
	check("offline start opens no microphone or session",not product.lan.is_connected_session() and product.lan._mic_player==null and not product.lan.microphone_enabled and not product.lan._microphone_requested)
	check("music stays opt-in on cold start",not game.soundscape.music.playing and not phone.music.playing)
	# Reproduce the Android slow-frame case: close focus is requested before the
	# physical draw/contact blend is complete. Inspect actual evaluated fingers.
	game.player.first_person=false
	product.handle_action(&"phone");product.handle_action(&"camera");product.handle_action(&"camera")
	check("early focus request waits for evaluated hand contact",product._phone_focus_pending and not phone.focus_mode and phone.hold_weight<.999)
	await frames(50)
	check("pending focus automatically opens only with clear evaluated grip",phone.focus_mode and not product._phone_focus_pending and game.player.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	product.handle_action(&"camera");phone.put_away();await frames(35)
	for cancellation in ["pocket","pause","settings","camera"]:
		game.player.first_person=false
		product.handle_action(&"phone");product.handle_action(&"camera");product.handle_action(&"camera")
		var was_pending:bool=product._phone_focus_pending and not phone.focus_mode
		match cancellation:
			"pocket":phone.put_away()
			"pause":product.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			"settings":game._handle_action(&"settings")
			"camera":product.handle_action(&"camera")
		check(cancellation+" cancels unfinished focus without later camera takeover",was_pending and not product._phone_focus_pending and not phone.focus_mode)
		if cancellation=="pause":product.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		if cancellation=="settings":game._toggle_settings()
		phone.put_away();await frames(35)
	product.handle_action(&"phone")
	await frames(35)
	check("phone action draws real handset while walking remains available",phone.is_open and phone.hold_weight>0.95 and game.player.enabled)
	game.player.first_person=false
	product.handle_action(&"camera");await frames(5)
	check("first camera step selects first person",game.player.first_person and not phone.focus_mode)
	product.handle_action(&"camera");await frames(5)
	check("next camera step enters phone focus and blocks locomotion",phone.focus_mode and not game.player.enabled and root.get_camera_3d()==phone.focus_camera)
	var at: Vector3=game.player.global_position
	key(KEY_W,true);await frames(20);key(KEY_W,false)
	check("typing or touch focus cannot walk the body",game.player.global_position.distance_to(at)<0.03)
	game._handle_action(&"settings");await frames(4)
	check("settings closes phone focus without losing game menu",game.settings_panel.visible and not phone.focus_mode and not game.player.enabled)
	game._toggle_settings();phone.put_away();await frames(25)
	check("put-away restores normal camera and input",not phone.is_open and not phone.focus_mode and game.player.enabled and root.get_camera_3d()==game.player.camera)
	await stand_at_door(0)
	game.interaction.refresh_context()
	check("looking at driver door offers context entry",game.interaction.target==vehicle.doors[0] and game.interaction.action==&"vehicle_enter",str(game.interaction.target))
	game.interaction.capture_context_target()
	product.handle_action(&"vehicle_hold");await frames(36)
	check("integrated long press moves door but leaves player outside",vehicle.doors[0].is_open and product.seat==-1 and not game.player.collision_shape.disabled)
	# Aim again at its moved handle before the second deliberate action.
	await stand_at_door(0)
	game.interaction.capture_context_target();product.handle_action(&"vehicle_enter")
	await frames(85)
	check("short press completes entry into driver seat",product.seat==0 and not product.transition and vehicle.seat_of(game.player)==0)
	check("seated mode uses vehicle camera pedals and no body collision",game.controls.vehicle_mode and game.controls.driver_controls and game.player.collision_shape.disabled and root.get_camera_3d()==product.car_camera)
	check("host start is refused while occupying offline car",product.lan.host("Санҷиш",27361)==ERR_BUSY and product.lan.state=="offline")
	var start: Vector3=vehicle.global_position
	key(KEY_W,true);await frames(100);key(KEY_W,false)
	check("actual keyboard accelerates physical integrated car",vehicle.global_position.distance_to(start)>1.1 and vehicle.linear_velocity.length()>0.9,{"distance":vehicle.global_position.distance_to(start),"speed":vehicle.linear_velocity.length()})
	product.handle_action(&"camera");await frames(25);await process_frame
	var eye_error:float=product.car_camera.global_position.distance_to(vehicle.camera_transform(true,0).origin)
	check("moving cabin eye stays ahead of seat instead of chase-lagging",product.interior and vehicle.movement_speed()>0.9 and eye_error<0.035,{"eye_error_m":eye_error,"speed_mps":vehicle.movement_speed(),"local_eye":vehicle.to_local(product.car_camera.global_position)})
	var local_look:Vector3=vehicle.global_basis.inverse()*(-product.car_camera.global_basis.z)
	check("default cabin framing includes instruments while looking down road",is_equal_approx(product.car_camera.fov,78.0) and local_look.y<-.15 and local_look.y>-.21 and local_look.z<-.95,{"fov":product.car_camera.fov,"local_forward":local_look})
	var avatar=game.player.avatar
	var contacts:Array[Vector3]=vehicle.steering_hand_targets()
	for i in 2:
		var side:String=["R","L"][i]
		var wrist_bone:int=avatar.skeleton.find_bone("Bip01 "+side+" Hand")
		var wrist:Vector3=avatar.skeleton.global_transform*avatar.skeleton.get_bone_global_pose(wrist_bone).origin
		var fp_bone:int=avatar.arms_skeleton.find_bone("Bip01 "+side+" Hand")
		var fp:Vector3=avatar.arms_skeleton.global_transform*avatar.arms_skeleton.get_bone_global_pose(fp_bone).origin
		check("moving driver "+side+" full and first-person wrists reach wheel",wrist.distance_to(contacts[i])<0.035 and fp.distance_to(contacts[i])<0.035 and avatar._first_person and avatar.arms.visible and not product.car_camera.is_position_behind(fp),{"full_error_m":wrist.distance_to(contacts[i]),"fp_error_m":fp.distance_to(contacts[i]),"camera_local":product.car_camera.to_local(fp)})
	var pelvis_bone:int=avatar.skeleton.find_bone("Bip01 Pelvis")
	var pelvis:Vector3=vehicle.to_local(avatar.skeleton.global_transform*avatar.skeleton.get_bone_global_pose(pelvis_bone).origin)
	check("authored seated pelvis rests on actual driver cushion",absf(pelvis.z+.07)<.05 and absf(pelvis.y-.278)<.06,{"pelvis_local":pelvis,"cushion_top_local":Vector3(-.49,.278,-.07)})
	product.handle_action(&"camera");await frames(3)
	product.handle_action(&"exit_vehicle");await frames(4)
	check("moving vehicle rejects exit",product.seat==0 and not product.transition)
	key(KEY_SPACE,true);await frames(120);key(KEY_SPACE,false)
	check("actual brake stops integrated car",vehicle.linear_velocity.length()<1.2,vehicle.linear_velocity.length())
	product.handle_action(&"camera");await frames(5)
	check("car camera toggles to interior",product.interior)
	product.handle_action(&"phone");product.handle_action(&"camera");await frames(50)
	check("seated driver focus releases steering IK and reaches real handset",phone.focus_mode and game.player.avatar._drive_weight==0.0 and game.player.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	phone.put_away();await frames(30)
	check("pocketing from driver focus restores steering pose and cabin camera",game.player.avatar._drive_weight>.99 and root.get_camera_3d()==product.car_camera and not phone.focus_mode)
	product.handle_action(&"exit_vehicle");await frames(95)
	check("safe exit restores on-foot physics and HUD",product.seat==-1 and not game.player.collision_shape.disabled and not game.controls.vehicle_mode and game.player.enabled)
	check("offline exit clears vehicle occupancy",vehicle.occupants.is_empty())
	check("vehicle exit restores ordinary visual origin",game.player.avatar.position.length()<.001)
	# A host-side witness must use the same compensation while preserving its
	# authoritative actor root, including delayed pose packets during seat entry.
	var witness_state:={"position":vehicle.seat_transform(0).origin,"velocity":Vector3.ZERO,"yaw":vehicle.global_rotation.y,"pose":"drive"}
	product._peer_state(77,witness_state)
	var witness:Node3D=product.remote_guests[77]
	var witness_visual:Node3D=product.remote_targets[77]
	vehicle.assign_network_occupant(witness,0)
	await frames(130)
	var witness_ok:=true
	var witness_errors:Array[float]=[]
	for i in 2:
		var id:int=witness_visual.skeleton.find_bone("Bip01 "+["R","L"][i]+" Hand")
		var at_hand:Vector3=witness_visual.skeleton.global_transform*witness_visual.skeleton.get_bone_global_pose(id).origin
		var error:float=at_hand.distance_to(vehicle.steering_hand_targets()[i])
		witness_errors.append(error);witness_ok=witness_ok and error<.035
	check("remote occupied driver receives actual wheel contact pose",witness_ok,witness_errors)
	check("remote seat compensation preserves actor anchor",witness.global_position.distance_to(vehicle.seat_transform(0).origin)<.04)
	vehicle.assign_network_occupant(null,0)
	product.remote_states[77]={"position":witness.global_position,"velocity":Vector3.ZERO,"yaw":witness_state.yaw,"pose":"sit"}
	await frames(30)
	check("remote nonvehicle seated pose resets vehicle-only offset",witness_visual.position.length()<.001 and witness_visual._drive_weight<.01)
	product._peer_left(77)
	await stand_at_door(1)
	var hosted: int=product.lan.host("Меҳмони санҷишӣ",27361)
	await frames(10)
	check("LAN host starts inside actual game scene",hosted==OK and product.lan.is_host())
	vehicle.doors[1].use(game.player,&"vehicle_enter");await frames(85)
	check("host passenger seat is granted by shared authority",product.seat==1 and int(product.lan.seat_owners.get(1,0))==1)
	check("passenger has no accelerator or steering authority",not game.controls.driver_controls and not game.controls.action_centers().has(&"accelerate"))
	product.interior=false
	product.handle_action(&"phone");product.handle_action(&"camera");product.handle_action(&"camera");await frames(50)
	check("seated passenger focus completes with clear contact",phone.focus_mode and game.player.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform) and not game.controls.driver_controls)
	phone.put_away();await frames(25)
	product.handle_action(&"exit_vehicle");await frames(95)
	check("LAN release acknowledgement finishes local exit",product.seat==-1 and not product._awaiting_exit and product.lan.seat_owners.is_empty())
	product.lan.leave();await frames(4)
	check("leaving session resumes complete offline simulation",vehicle.network_authority and not vehicle.freeze and game.life.is_processing() and game.life.humans[0].is_physics_processing())
	game.controls.vehicle_mode=true;game.controls.driver_controls=true
	key(KEY_W,true)
	product.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.controls.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await frames(4)
	check("background transition clears drive and movement ownership",game.controls.keyboard_keys.is_empty() and not game.controls.enabled and vehicle.throttle==0)
	product.notification(Node.NOTIFICATION_APPLICATION_RESUMED);await frames(4)
	check("resume restores on-foot control mode",game.player.enabled and not game.controls.vehicle_mode)
	var passed:=true
	for row in checks:passed=passed and row.passed
	var file:=FileAccess.open("res://build/product.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"scope":"Actual main scene with native headless physics; no physical Android performance claim"},"\t"));file.close()
	game.queue_free();await process_frame;await process_frame
	if passed:print("OROM_PRODUCT_OK: ",checks.size()," integrated product checks")
	quit(0 if passed else 1)
