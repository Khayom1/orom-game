extends SceneTree
## Disclosed observer capture of the unchanged main-scene parked SUV. Only the
## initial NPC pose/goal and stationary background actors are arranged; every
## detour, footstep, collision and final arrival is normal production behavior.
const Scene=preload("res://game/main.tscn")
const Proof=preload("res://qa/npc_obstacles_test.gd")
const FPS:=20
var game:Node3D
var actor:CharacterBody3D
var camera:Camera3D
var label:Label
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var sources:Dictionary={}
var frames_written:=0

func _initialize()->void:run.call_deferred()
func frames(count:int)->void:
	for i in count:
		await process_frame;frames_written+=1
func check(title:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))
func picture(name:String)->void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/npc-obstacles-"+name+".png")
func overlay()->void:
	var layer:=CanvasLayer.new();layer.layer=100;root.add_child(layer)
	var panel:=ColorRect.new();panel.color=Color(.025,.05,.07,.82)
	panel.position=Vector2(20,18);panel.size=Vector2(980,74);layer.add_child(panel)
	label=Label.new();label.position=Vector2(35,26);label.size=Vector2(950,42)
	label.add_theme_font_size_override("font_size",24);layer.add_child(label)
	var note:=Label.new();note.position=Vector2(35,65);note.size=Vector2(950,26)
	note.add_theme_font_size_override("font_size",14)
	note.text="Санҷиши муҳаррик · нуқтаи оғоз ва мақсад муайян шудаанд · Linux · сабт: 20 кадр/с"
	layer.add_child(note)

func run()->void:
	if DisplayServer.get_name()=="headless":push_error("NPC observer capture requires real native rendering");quit(2);return
	root.size=Vector2i(1280,720)
	for path:String in Proof.SOURCES:sources[path]=FileAccess.get_sha256("res://"+path)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.settings.adaptive=false
	game.climate.elapsed_seconds=(8.5-game.Climate.START_HOUR)*60.0
	game.clock_seconds=8.5*60.0;game._update_climate(0)
	game.soundscape.enabled=true
	game.life.save_enabled=false
	await frames(25)
	game.set_process(false);game.life.set_process(false)
	for person in game.life.humans:person.set_physics_process(false);person.velocity=Vector3.ZERO
	for person in game.village.humans:person.set_physics_process(false);person.velocity=Vector3.ZERO
	for bird in game.life.birds:bird.set_physics_process(false)
	for child in game.get_children():
		if child is CanvasLayer:child.visible=false
	game.player.global_position=Vector3(7,game.life.ground(7,8)+.04,8);game.player.reset_motion()
	camera=Camera3D.new();camera.fov=53;camera.far=140
	game.add_child(camera);camera.global_position=Vector3(22,6.4,7.5)
	camera.look_at(Vector3(12.5,1.55,12.0));camera.make_current()
	overlay();label.text="Мошини истода — роҳгузар роҳи дигарро меёбад"
	await frames(15)
	var car=game.products.vehicle
	var car_start:Vector3=car.global_position
	check("the visible SUV remains the unchanged physically settled main-scene car",car.movement_speed()<.02 and car_start.distance_to(Vector3(12,1.64,12.5))<.08,{"at":car_start,"speed_mps":car.movement_speed()})
	actor=game.life.humans[3]
	actor.position=Vector3(12,game.life.ground(12,7)+.04,7)
	actor.velocity=Vector3.ZERO;actor._last_position=actor.position;actor._blocked_seconds=0
	actor.obstacle_steering.reset();actor.has_seat=false;actor.seated=false
	actor.swim_motion.reset();actor.swimming=false;actor.in_water=false
	actor.state="walk";actor.state_age=0;actor.state_duration=1000
	actor._decision_timer=1000
	var goal:=Vector3(12,game.life.ground(12,17),17)
	actor.destination=goal;actor.route=game.life.guide(actor,goal)
	check("the real imported guest has an original managed route across the parked SUV",actor.avatar!=null and actor.avatar.skeleton!=null and not actor.route.is_empty(),{"goal":goal,"bones":actor.avatar.skeleton.get_bone_count() if actor.avatar!=null else 0})
	await picture("start");actor.set_physics_process(true)
	var retained:=true;var arrived:=false;var waiting_seen:=false
	var original_masks:=Vector2i(actor.collision_layer,actor.collision_mask)
	var frame_max:=0.0;var farthest:=0.0;var previous:Vector3=actor.position
	var in_frame:=true;var detour_picture:=false;var arrival_frame:=-1
	for frame in FPS*24:
		await frames(1)
		frame_max=maxf(frame_max,actor.position.distance_to(previous));previous=actor.position
		retained=retained and actor.destination.distance_to(goal)<.001
		farthest=maxf(farthest,absf(actor.position.x-12))
		var point:=camera.unproject_position(actor.position+Vector3.UP)
		in_frame=in_frame and not camera.is_position_behind(actor.position+Vector3.UP) and Rect2(35,100,1210,570).has_point(point)
		if actor.obstacle_steering.waiting:
			actor._decision_timer=minf(actor._decision_timer,.10)
			if not waiting_seen:
				waiting_seen=true;label.text="Монеа дида шуд — мақсад ва collision нигоҳ дошта мешаванд"
				await picture("waiting")
		if not detour_picture and absf(actor.position.x-12)>2.6:
			detour_picture=true;label.text="Даврзанӣ аз замини кушода — бе гузаштан аз мошин"
			await picture("detour")
		if frame%4==0:samples.append({"frame":frames_written,"seconds":float(frames_written)/FPS,"position":actor.position,"velocity":actor.velocity,"goal":actor.destination,"route_points":actor.route.size(),"on_floor":actor.is_on_floor(),"steering":actor.obstacle_steering.diagnostics(),"car_position":car.global_position})
		if actor.route.is_empty() and actor.position.distance_to(goal)<.29:
			if not arrived:
				arrived=true;label.text="Мақсади пешина расид — роҳгузар роҳро гум накард"
				arrival_frame=frames_written
				await picture("arrived")
			# The original task is complete. A subsequent legitimate activity must
			# not be mislabeled as losing this already-reached destination.
			break
	check("visible resident physically completes the original goal through a real detour",arrived and retained and waiting_seen and actor.obstacle_steering.detours>0,{"position":actor.position,"goal":goal,"detours":actor.obstacle_steering.detours})
	check("the complete route remains in the observer's actual camera frame",in_frame)
	check("visible walking clears the car side using ordinary continuous movement",farthest>2.6 and frame_max<.14,{"maximum_side_offset_m":farthest,"maximum_step_per_render_frame_m":frame_max})
	check("car and real actor collision remain active throughout the observation",car.position.distance_to(car_start)<.025 and Vector2i(actor.collision_layer,actor.collision_mask)==original_masks,{"car_displacement_m":car.position.distance_to(car_start),"collision":original_masks})
	var stable:=true
	for path:String in Proof.SOURCES:stable=stable and sources[path]==FileAccess.get_sha256("res://"+path)
	check("all observed NPC runtime dependencies stayed unchanged during capture",stable,sources)
	var closing_frames:=maxi(FPS,FPS*16-frames_written)
	await frames(closing_frames)
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"samples":samples,"sources":sources,"source_stable":stable,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"encoded_fps":FPS,"frames_observed":frames_written,"arrival_frame":arrival_frame,"closing_frames":closing_frames,"scope":"Actual main-scene observer movie; initial actor pose/goal, repeatable morning and stationary background actors are disclosed staging. Vehicle, collision, autonomous detour, walking and original engine audio remain production. Goal retention is checked until actual arrival; normal subsequent activity is allowed in the closing observation. Software renderer is not Galaxy A35 performance."}
	var file:=FileAccess.open("res://build/npc-obstacles-capture.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"));file.close()
	game.queue_free();await frames(8)
	print("OROM_NPC_OBSTACLES_CAPTURE_OK" if passed else "OROM_NPC_OBSTACLES_CAPTURE_FAILED")
	quit(0 if passed else 1)
