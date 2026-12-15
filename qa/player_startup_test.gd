extends SceneTree
## Cold main-scene observation. No camera/skin pose is staged before the first
## rendered frame; inspection only disables saved-world/settings restoration.
const Scene=preload("res://game/main.tscn")
const SOURCES:=["game/player.gd","game/character_visual.gd","game/product_world.gd","game/main.gd","qa/player_startup_test.gd"]
var game:Node3D
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var views:Array[Dictionary]=[]
var source_before:Dictionary={}
var before:=false
var rendered:=false
var tracing:=false
var physics_events:=0
var process_events:=0
var draw_events:=0
var phase:="startup"

func _initialize()->void:
	before="--observe-before" in OS.get_cmdline_user_args()
	rendered=DisplayServer.get_name()!="headless"
	run.call_deferred()

func sources()->Dictionary:
	var result:Dictionary={}
	for path in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result

func check(title:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))

func observed(event:String)->Dictionary:
	var player:CharacterBody3D=game.player
	var skin:Node3D=player.avatar
	var shadows:Array[int]=[]
	for mesh:MeshInstance3D in skin._meshes:shadows.append(mesh.cast_shadow)
	return {"phase":phase,"event":event,"physics_events":physics_events,"process_events":process_events,"draw_events":draw_events,"engine_physics_frame":Engine.get_physics_frames(),"engine_render_frame":Engine.get_frames_drawn(),"first_person_intent":player.first_person,"first_person_arms":skin._first_person,"arms_visible":skin.arms.visible,"body_shadow_modes":shadows,"camera_is_current":get_root().get_camera_3d()==player.camera,"camera_local":player.camera.position,"camera_global":player.camera.global_position,"pivot_global":player.pivot.global_position,"camera_distance":player.camera.global_position.distance_to(player.pivot.global_position),"spring_length":player.spring_arm.spring_length,"hit_length":player.spring_arm.get_hit_length(),"collision_layer":player.collision_layer,"collision_mask":player.collision_mask,"spring_mask":player.spring_arm.collision_mask}

func trace(event:String)->void:
	if not tracing or game==null or not is_instance_valid(game):return
	if observations.size()<180:observations.append(observed(event))

func physics_tick()->void:
	physics_events+=1;trace("physics_frame_before_nodes")
func process_tick()->void:
	process_events+=1;trace("process_frame_before_nodes")
func pre_draw()->void:
	draw_events+=1;trace("frame_pre_draw")

func next_frame()->void:
	if rendered:await RenderingServer.frame_post_draw
	else:
		await physics_frame
		await process_frame

func picture(label:String)->void:
	if not rendered:return
	var path:="res://build/player-startup-"+("before" if before else "after")+"-"+label+".png"
	var image:=root.get_texture().get_image()
	var row:=observed("captured_post_draw")
	row.path=path;row.saved=image!=null and not image.is_empty() and image.save_png(path)==OK
	views.append(row)

func press_camera()->void:
	for pressed in [true,false]:
		var event:=InputEventKey.new();event.physical_keycode=KEY_C;event.pressed=pressed
		Input.parse_input_event(event);Input.flush_buffered_events()

func wait_camera(first:bool)->bool:
	for i in 90:
		await next_frame()
		var row:=observed("camera_transition")
		if row.first_person_intent==first and row.first_person_arms==first and row.arms_visible==first and (row.camera_distance<.38 if first else row.camera_distance>.75):
			return true
	return false

func run()->void:
	source_before=sources();root.size=Vector2i(1280,720)
	physics_frame.connect(physics_tick);process_frame.connect(process_tick)
	if rendered:RenderingServer.frame_pre_draw.connect(pre_draw)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	tracing=true
	var created:=observed("main_ready_before_first_draw")
	observations.append(created)
	check("cold main scene starts with the actual player camera and third-person intent",created.camera_is_current and not created.first_person_intent and not created.first_person_arms and not created.arms_visible,created)
	if before:check("before observation retains the uninitialized camera offset",created.camera_distance<.01,created)
	else:check("third-person camera has its actual initial spring offset before any draw",absf(float(created.camera_distance)-float(created.spring_length))<.001 and created.spring_length>3.0,created)
	await next_frame()
	var first:=observed("first_completed_frame")
	observations.append(first);picture("first-frame")
	var bad_first:bool=first.camera_distance<.38 or (first.camera_distance>.75 and first.arms_visible)
	if before:
		check("actual first frame reproduces the premature close camera or detached proxies",bad_first,first)
	else:
		check("actual first frame retains full body visibility from outside the body",not bad_first and not first.first_person_arms and first.body_shadow_modes.all(func(mode):return mode==GeometryInstance3D.SHADOW_CASTING_SETTING_ON),first)
	for i in 3:await next_frame()
	picture("settled")
	var settled:=observed("settled_third_person")
	check("ordinary spring processing settles a complete third-person body",settled.camera_distance>.75 and not settled.arms_visible and not settled.first_person_arms,settled)
	tracing=false;phase="first_person"
	press_camera()
	var entered:=await wait_camera(true)
	check("real camera input still enters First Person with the evaluated arm skin",entered,observed("first_person_ready"))
	picture("first-person")
	phase="third_person";press_camera()
	var returned:=await wait_camera(false)
	check("real camera input restores the complete body and third-person camera",returned,observed("third_person_ready"))
	picture("returned")
	var final:=observed("final")
	check("camera initialization leaves body and spring collision masks unchanged",final.collision_layer==2 and final.collision_mask==21 and final.spring_mask==21,final)
	check("all relevant source files remain unchanged through the observation",source_before==sources())
	if rendered:check("all four actual viewport captures were saved",views.size()==4 and views.all(func(row):return row.saved),views)
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"phase":"before" if before else "after","rendered":rendered,"first_frame_defect_observed":bad_first,"observations":observations,"views":views,"source_before":source_before,"source_after":sources(),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"scope":"Actual cold main-scene camera/skin notification order and explicit camera input. No staged startup pose; before evidence records a defect, not a release pass. Renderer cadence is not device performance."}
	var output:="res://build/player-startup-"+("before-" if before else "")+("render" if rendered else "native")+".json"
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	physics_frame.disconnect(physics_tick);process_frame.disconnect(process_tick)
	if rendered:RenderingServer.frame_pre_draw.disconnect(pre_draw)
	game.queue_free()
	for i in 8:await process_frame
	print(("OROM_PLAYER_STARTUP_BEFORE_CAPTURED" if before else "OROM_PLAYER_STARTUP_OK") if passed else "OROM_PLAYER_STARTUP_FAILED")
	quit(0 if passed else 1)
