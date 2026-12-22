extends SceneTree
## LR-002 in the actual main scene: initial parking, contextual boarding,
## native drive/coast/brake input, supported exit and parked observation.
## The player is staged once beside the door; the vehicle is never repositioned.
const Main=preload("res://game/main.tscn")
var game: Node3D
var checks: Array[Dictionary]=[]
var capture:=false

func _initialize() -> void:_run.call_deferred()
func frames(count: int) -> void:
	for i in count:await physics_frame
func check(label: String,ok: bool,detail: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func key(code: Key,pressed: bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func parked(car: RigidBody3D,seconds: float) -> Dictionary:
	var from:=car.global_position
	var peak_speed:=0.0
	var loaded:=0
	var locked:=false
	var count:=int(seconds*Engine.physics_ticks_per_second)
	for i in count:
		await physics_frame
		peak_speed=maxf(peak_speed,car.movement_speed())
		loaded+=int(car.wheel_contacts.all(func(value):return value))
		locked=locked or car.freeze or car.sleeping
	return {"displacement_m":from.distance_to(car.position),"start":from,"end":car.position,"peak_speed_mps":peak_speed,"four_contact_fraction":float(loaded)/count,"frozen_or_asleep":locked,"engine_running":car.engine_running,"throttle":car.throttle,"brake":car.brake_input}

func save_view(name: String,car: RigidBody3D) -> void:
	if not capture:return
	# An external QA observer must see the full ordinary third-person avatar,
	# not the first-person-only arm mesh left over from the driver's view.
	if game.player.first_person:game.products.handle_action(&"camera")
	await frames(3)
	RenderingServer.render_loop_enabled=true
	var view:=Camera3D.new();game.add_child(view)
	view.global_position=car.global_transform*Vector3(-6.5,3.2,-5.0)
	view.look_at(car.global_position+Vector3.UP*.7)
	view.fov=58;view.make_current()
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("res://build/vehicle-parking-"+name+".png")
	view.queue_free();game.player.camera.make_current()
	await process_frame
	RenderingServer.render_loop_enabled=false

func _run() -> void:
	capture=OS.get_cmdline_user_args().has("--capture")
	# Physics/input remain live; only present the two inspected still views.
	# This fixture is not a continuous gameplay video or a frame-rate benchmark.
	if capture:RenderingServer.render_loop_enabled=false
	root.size=Vector2i(1280,720)
	game=Main.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false
	Engine.max_fps=0
	await frames(240)
	var car: RigidBody3D=game.products.fleet[0]
	var initial:=await parked(car,10.0)
	check("actual unattended beach SUV remains parked on uneven shipping terrain",initial.displacement_m<.015 and initial.peak_speed_mps<.01 and initial.four_contact_fraction>.99 and not initial.frozen_or_asleep and not initial.engine_running,initial)
	await save_view("initial",car)
	var point: Vector3=car.global_transform*Vector3(-1.7,0,.1)
	point.y=game._shore_height(point.x,point.z)+.04
	game.player.global_position=point;game.player.reset_motion();game.player.first_person=true
	await frames(12)
	var direction: Vector3=car.doors[0].interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=clampf(asin(direction.normalized().y),-1.18,.68)
	await frames(15)
	game.interaction.refresh_context()
	check("actual near door context offers the driver seat",game.interaction.target==car.doors[0] and game.interaction.action==&"vehicle_enter")
	game.interaction.capture_context_target();game.products.handle_action(&"vehicle_enter")
	await frames(90)
	check("context entry completes the ordinary driver animation and seat",game.products.seat==0 and not game.products.transition and car.seat_of(game.player)==0 and car.engine_running)
	if game.products.seat!=0:await finish();return
	var start:=car.position
	key(KEY_W,true);await frames(130);key(KEY_W,false)
	var powered: float=car.movement_speed()
	check("native accelerator input drives the unfrozen main scene SUV",start.distance_to(car.position)>2.0 and powered>1.2 and not car.freeze,{"travel_m":start.distance_to(car.position),"speed_mps":powered})
	await frames(30)
	check("lifting the pedal keeps actual inertia",car.movement_speed()>powered*.5,{"before_mps":powered,"after_mps":car.movement_speed()})
	game.products.handle_action(&"camera");await frames(5);await process_frame
	var eye_error: float=game.products.car_camera.global_position.distance_to(car.camera_transform(true,0).origin)
	check("moving interior eye remains fixed to the real cabin",game.products.interior and eye_error<.035,{"interior":game.products.interior,"eye_error_m":eye_error})
	key(KEY_SPACE,true);await frames(180);key(KEY_SPACE,false)
	check("native brake input stops on the actual uneven road",car.movement_speed()<.08,car.telemetry())
	game.products.handle_action(&"exit_vehicle");await frames(100)
	check("ordinary exit restores supported player physics and parking brake",game.products.seat==-1 and car.seat_of(game.player)==-1 and not game.player.collision_shape.disabled and game.player.enabled and not car.engine_running and car.brake_input==1.0,game.player.global_position)
	await frames(120)
	var after_exit:=await parked(car,10.0)
	check("exited SUV stays parked instead of creeping away from its owner",after_exit.displacement_m<.015 and after_exit.peak_speed_mps<.01 and after_exit.four_contact_fraction>.99 and not after_exit.frozen_or_asleep,after_exit)
	await save_view("after-exit",car)
	await finish()

func finish() -> void:
	var ok:=checks.all(func(value):return value.passed)
	FileAccess.open("res://build/vehicle-parking-world.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"scope":"Actual main scene native input and physics; one staged player approach, no car relocation/velocity lock; optional live rendered views are software renderer evidence."},"\t"))
	game.queue_free();await frames(16)
	print("OROM_VEHICLE_PARKING_WORLD_"+("OK" if ok else "FAILED")+" checks="+str(checks.size()))
	quit(0 if ok else 1)
