extends SceneTree
## Actual full-scene shoreline route and input. Traversal is simulated without
## drawing between named views; each stroke segment is then rendered live.
const Scene=preload("res://game/main.tscn")
var game:Node3D
var lens:Camera3D
var label:="before"
var corrected:=false
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var source_before:Dictionary={}
var was_swimming:=false
var transitions:=0
var tick:=0
var clear_views:=true

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--label="):label=arg.trim_prefix("--label=").get_file()
		if arg=="--expect-corrected":corrected=true
	_run.call_deferred()
func key(code:Key,pressed:bool) -> void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.pressed=pressed
	Input.parse_input_event(e);Input.flush_buffered_events()
func look(angle:float) -> void:
	var button:=InputEventMouseButton.new();button.button_index=MOUSE_BUTTON_RIGHT;button.pressed=true
	Input.parse_input_event(button);Input.flush_buffered_events()
	var event:=InputEventMouseMotion.new();event.relative=Vector2(-angle/.0028,0)
	Input.parse_input_event(event);Input.flush_buffered_events()
	button=InputEventMouseButton.new();button.button_index=MOUSE_BUTTON_RIGHT;button.pressed=false
	Input.parse_input_event(button);Input.flush_buffered_events()
func check(title:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))
func observed() -> Dictionary:
	var p:CharacterBody3D=game.player
	var rig:Skeleton3D=p.avatar.skeleton
	var head:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 Head")).origin
	return {"tick":tick,"position":p.position,"velocity":p.velocity,"swimming":p.swimming,"in_water":p.in_water,"grounded":p.is_on_floor(),"depth":p.water_level-game._shore_height(p.position.x,p.position.z),"water":p.water_level,"head_above_water":head.y-p.water_level,"body_pitch":acos(clampf(p.avatar.body.global_basis.y.normalized().dot(Vector3.UP),-1,1)),"animation":p.avatar.active_clip,"camera_yaw":p.yaw}
func frame() -> void:
	await physics_frame
	await process_frame
	tick+=1
	if game.player.swimming!=was_swimming:transitions+=1;was_swimming=game.player.swimming
	if tick%6==0:samples.append(observed())
func travel(until:Callable,limit:int) -> bool:
	RenderingServer.render_loop_enabled=false
	for i in limit:
		await frame()
		if bool(until.call()):RenderingServer.render_loop_enabled=true;return true
	RenderingServer.render_loop_enabled=true;return false
func view(name:String,frames:int=12) -> void:
	RenderingServer.render_loop_enabled=true
	for i in frames:
		await frame()
		var p:Vector3=game.player.position
		lens.global_position=p+Vector3(3.3,1.8,-3.2)
		lens.global_position.y=maxf(lens.global_position.y,.75)
		lens.look_at(p+Vector3.UP*1.10)
		var hit:=game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(lens.global_position,p+Vector3.UP*1.10,1|16))
		clear_views=clear_views and hit.is_empty()
		await RenderingServer.frame_post_draw
		if i in [0,frames/2,frames-1]:
			var path:="res://build/swim-"+label+"-"+name+"-%02d.png"%i
			var photo:=root.get_texture().get_image()
			var row:=observed();row.view=name;row.path=path
			row.saved=photo!=null and not photo.is_empty() and photo.save_png(path)==OK
			observations.append(row)
func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Swimming inspection requires renderer");quit(2);return
	for source:String in ["game/player.gd","game/character_visual.gd","game/swim_motion.gd","game/swim_pose.gd","game/main.gd","game/shore.gd"]:
		if FileAccess.file_exists("res://"+source):source_before[source]=FileAccess.get_sha256("res://"+source)
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings()
	game.frame_sampling_active=false;game.controls.hud_visible=false
	lens=Camera3D.new();lens.fov=43;lens.far=640;game.add_child(lens);lens.make_current();Engine.max_fps=0
	game.player.position=Vector3(0,game._shore_height(0,3)+.025,3)
	game.player.reset_motion();game.player.yaw=0;game.player.first_person=false
	await travel(func():return game.player.is_on_floor(),50)
	await view("shore",8)
	key(KEY_W,true)
	var reached:=await travel(func():return game.player.in_water and game.player.position.y<-.35,220)
	check("real forward input reaches supported shallow wading",reached and not game.player.swimming and game.player.is_on_floor(),observed())
	await view("wading",10)
	reached=await travel(func():return game.player.swimming,440)
	check("shore entry automatically selects swimming",reached,observed())
	await view("entry",12)
	reached=await travel(func():return game.player.position.z< -11.5,500)
	check("input swims out over genuinely deep lake bed",reached and game.player.swimming and not game.player.is_on_floor(),observed())
	await view("stroke",32)
	var moving:=observed()
	var before:Vector3=game.player.position
	look(PI*.5);await travel(func():return game.player.position.distance_to(before)>1.2,100)
	check("independent look input turns actual swimming movement",game.player.position.x<before.x-.8 and game.player.swimming,{"start":before,"end":game.player.position})
	await view("turn",12)
	key(KEY_W,false)
	await travel(func():return Vector2(game.player.velocity.x,game.player.velocity.z).length()<.02,100)
	RenderingServer.render_loop_enabled=false
	for i in 90:await frame()
	RenderingServer.render_loop_enabled=true
	await view("treading",28)
	var resting:=observed()
	check("releasing input floats without walking along the bed",game.player.swimming and not game.player.is_on_floor() and Vector2(game.player.velocity.x,game.player.velocity.z).length()<.03,resting)
	look(PI*.5);key(KEY_W,true)
	reached=await travel(func():return not game.player.swimming and game.player.in_water,650)
	check("return toward shore automatically resumes wading",reached,observed())
	await view("return",10)
	reached=await travel(func():return not game.player.in_water and game.player.is_on_floor(),400)
	key(KEY_W,false)
	check("shore exit returns to supported dry walking",reached,observed())
	await travel(func():return game.player.velocity.length()<.03,80)
	await view("land",12)
	check("continuous route avoids boundary mode flicker",transitions==2,transitions)
	check("all saved rendered inspections have a clear physical view",clear_views and observations.all(func(row):return row.saved))
	if corrected:
		check("moving swimmer is inclined with head at the local water surface",moving.body_pitch>.72 and moving.head_above_water>.04 and moving.head_above_water<.48 and moving.animation not in ["walk","run","stroll"],moving)
		check("idle swimmer treads upright with natural head immersion",resting.body_pitch<.16 and resting.head_above_water>.08 and resting.head_above_water<.42 and resting.animation not in ["walk","run","stroll"],resting)
	var source_after:Dictionary={}
	for source:String in source_before:source_after[source]=FileAccess.get_sha256("res://"+source)
	var passed:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/swim-"+label+"-render.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"observations":observations,"samples":samples,"source_before":source_before,"source_after":source_after,"source_stable":source_before==source_after,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Full main scene; one disclosed shoreline spawn, then only real forward/release/look input. No post-spawn body position/velocity changes. Intermediate route simulated with drawing temporarily disabled; named stroke/tread segments rendered live. Fixed simulation, silent visual evidence, not A35 performance."},"\t"))
	RenderingServer.render_loop_enabled=true;game.queue_free()
	for i in 12:await physics_frame
	print("OROM_SWIMMING_RENDER_OK" if passed else "OROM_SWIMMING_RENDER_FAILED")
	quit(0 if passed else 1)
