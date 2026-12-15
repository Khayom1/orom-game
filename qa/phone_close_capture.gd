extends SceneTree
## Same-angle real Mobile close views of the shipped hand and interactive phone.
## --before records the unchanged source; neither mode replaces any skin/pose.
const Scene=preload("res://game/main.tscn")
const HandSkin=preload("res://qa/hand_skin.gd")
const SOURCES := ["game/character_visual.gd","game/phone.gd","game/phone_model.gd","game/player.gd","game/product_world.gd","game/main.gd","qa/hand_skin.gd","qa/phone_close_capture.gd"]
const ASSETS := ["assets/characters/player.glb","assets/characters/player_arms.glb","assets/characters/textures/player_m017_body_normal.png","assets/characters/textures/player_m017_body_color.png"]
var game:Node3D
var phone:Node3D
var phase:="after"
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var sources:Dictionary={}
var assets:Dictionary={}

func _initialize()->void:run.call_deferred()
func ticks(count:int)->void:
	for i in count:await physics_frame;await process_frame
func press(code:Key)->void:
	for down in [true,false]:
		var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=down
		Input.parse_input_event(event);Input.flush_buffered_events()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes(paths:Array)->Dictionary:
	var result:Dictionary={}
	for path in paths:result[path]=FileAccess.get_sha256("res://"+path)
	return result

func actual_hand()->Dictionary:
	var avatar:Node3D=game.player.avatar
	var rig:Skeleton3D=avatar.skeleton
	var points:Array[Dictionary]=HandSkin.points(avatar,"R")
	var skin:Dictionary=HandSkin.phone_contacts(avatar,phone.model.global_transform,points)
	var joints:Array[Vector3]=[]
	for suffix in ["","1","2"]:
		joints.append(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Finger0"+suffix)).origin)
	var first:Vector3=joints[1]-joints[0];var second:Vector3=joints[2]-joints[1]
	var thumb_top:=-INF
	for point in points:
		if str(point.label).begins_with("Bip01 R Finger0"):
			thumb_top=maxf(thumb_top,phone.model.to_local(HandSkin.world_point(rig,point)).y)
	return {"skin":skin,"middle_joint_bend_degrees":rad_to_deg(acos(clampf(first.normalized().dot(second.normalized()),-1,1))),"segment_lengths_m":[first.length(),second.length()],"thumb_top_handset_y":thumb_top,"wrist_gap_m":(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin).distance_to(phone.hand_target()),"contact_ready":avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform)}

func capture(label:String)->void:
	game.climate.elapsed_seconds=(9.0-game.Climate.START_HOUR)*60.0
	game._update_climate(0)
	RenderingServer.set_render_loop_enabled(true)
	# Both live SubViewports need completed draws before the composed window
	# is sampled; disabled-render physics ticks cannot stand in for a preview.
	for i in 3:await process_frame;await RenderingServer.frame_post_draw
	var path:="res://build/phone-close-"+phase+"-"+label+".png"
	var picture:=root.get_texture().get_image()
	var saved:=picture!=null and not picture.is_empty() and picture.save_png(path)==OK
	var state:=actual_hand()
	state.merge({"view":label,"path":path,"sha256":FileAccess.get_sha256(path) if saved else "","saved":saved,"size":[picture.get_width(),picture.get_height()] if picture!=null else [],"camera_transform":str(root.get_camera_3d().global_transform),"phone_transform":str(phone.model.global_transform),"first_person_skin":game.player.avatar._first_person})
	samples.append(state)
	RenderingServer.set_render_loop_enabled(false)

func run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":
		push_error("Phone close comparison requires actual Mobile rendering");quit(2);return
	if "--before" in OS.get_cmdline_user_args():phase="before"
	sources=hashes(SOURCES);assets=hashes(ASSETS)
	DirAccess.make_dir_recursive_absolute("res://build")
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	phone=game.products.phone
	phone.store.setup("user://phone-close-"+phase+"-"+str(Time.get_ticks_usec()))
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	game.controls.hud_visible=false;game.frame_sampling_active=false
	game.player.global_position=Vector3(0,game._shore_height(0,7)+.05,7)
	game.player.yaw=0;game.player.pitch=-.18;game.player.first_person=false
	RenderingServer.set_render_loop_enabled(false)
	await ticks(30);press(KEY_P);await ticks(36);press(KEY_C);press(KEY_C);await ticks(12)
	check("native camera actions enter a clear real handset focus",phone.focus_mode and root.get_camera_3d()==phone.focus_camera and game.player.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	phone.ui.show_home(0);await ticks(4);await capture("home")
	phone.open_app("camera");await ticks(8);await capture("camera")
	var observer:=Camera3D.new();observer.fov=43;observer.near=.02;game.add_child(observer)
	observer.global_position=phone.model.to_global(Vector3(.26,.09,-.27))
	observer.look_at(phone.model.to_global(Vector3(.03,0,-.015)),phone.model.global_basis.y)
	observer.make_current();await capture("back-contact")
	phone.focus_camera.make_current();press(KEY_C);await ticks(35);press(KEY_C);await ticks(30)
	check("ordinary camera cycle reaches the same evaluated first-person skin",not phone.focus_mode and game.player.first_person and game.player.avatar._first_person)
	game.player.camera.make_current();await capture("first-person")
	check("every captured hand keeps five real contact surfaces outside the glass",samples.all(func(row):return row.skin.vertices>100 and row.skin.screen_intrusions==0 and row.skin.deep_case_intrusions==0 and row.skin.digits.size()==5 and row.skin.digits.values().all(func(distance):return distance<.008)),samples.map(func(row):return {"view":row.view,"skin":row.skin}))
	check("physical wrist contact and original thumb segment lengths stay bounded",samples.all(func(row):return row.wrist_gap_m<.025 and row.contact_ready and absf(row.segment_lengths_m[0]-.0282776)<.0002 and absf(row.segment_lengths_m[1]-.0310047)<.0002))
	if phase=="after":
		check("the player thumb no longer makes the observed sharp middle-joint fold",samples.all(func(row):return row.middle_joint_bend_degrees<95),samples.map(func(row):return {"view":row.view,"degrees":row.middle_joint_bend_degrees,"thumb_top_y":row.thumb_top_handset_y}))
	press(KEY_P);await ticks(40)
	check("normal pocket input releases the close-view hand and camera",not phone.is_open and not phone.focus_mode and not phone.model.visible and phone.grip_weight==0 and game.player.avatar._phone_weight==0)
	check("all four views are genuine nonempty native frames",samples.size()==4 and samples.all(func(row):return row.saved and row.size==[1280,720] and not row.sha256.is_empty()))
	var unchanged:=hashes(SOURCES)==sources and hashes(ASSETS)==assets
	check("runtime and original skin assets remain unchanged during capture",unchanged)
	var passed:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/phone-close-"+phase+".json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"phase":phase,"checks":checks,"samples":samples,"source_hashes":sources,"asset_hashes":assets,"source_unchanged":unchanged,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Real main scene with native phone/camera input, staged starting position and one declared back-of-hand observer. Original full and first-person skin retained. Physical checks do not replace visual review; no photo-realism, Android FPS or acoustic-quality claim."},"\t"))
	game.soundscape.shutdown();phone.music.stop();phone.music.stream=null
	var deadline:=Time.get_ticks_msec()+1000
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	game.queue_free();await process_frame;await process_frame
	RenderingServer.set_render_loop_enabled(true)
	print(("OROM_PHONE_CLOSE_BEFORE_CAPTURED" if phase=="before" else "OROM_PHONE_CLOSE_CAPTURE_OK") if passed else "OROM_PHONE_CLOSE_CAPTURE_FAILED")
	quit(0 if passed else 1)
