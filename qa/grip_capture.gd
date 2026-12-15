extends SceneTree
## LR-002: actual input, imported skin and original finite stone. Inspection
## cameras and staged initial positions are explicit; no hidden/replaced body.
const Scene=preload("res://game/main.tscn")
var game:Node3D
var phone:Node3D
var camera:Camera3D
var title:Label
var rows:Array[Dictionary]=[]
var checks:Array[Dictionary]=[]
var phase:="before"
var source:Dictionary={}
var clear_views:=true
func _initialize() -> void:run.call_deferred()
func frames(count:int) -> void:
	for i in count:await process_frame
func key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed;Input.parse_input_event(event);Input.flush_buffered_events()
func press(code:Key) -> void:key(code,true);key(code,false)
func check(ok:bool,label:String) -> void:
	checks.append({"test":label,"passed":ok});print(("PASS " if ok else "FAIL ")+label)
func inspect(eye:Vector3,target:Vector3) -> void:
	camera.global_position=game.player.global_position+eye;camera.look_at(game.player.global_position+target);camera.make_current()
	var ray:=PhysicsRayQueryParameters3D.create(camera.global_position,game.player.global_position+target,1|16)
	var hit:=game.get_world_3d().direct_space_state.intersect_ray(ray)
	clear_views=clear_views and hit.is_empty()
	if not hit.is_empty(): print("GRIP_OCCLUSION ",hit)
func hand_state() -> Dictionary:
	var rig:Skeleton3D=game.player.avatar.skeleton
	var wrist:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin
	return {"wrist":wrist,"phone_target":phone.hand_target(),"phone_gap_m":wrist.distance_to(phone.hand_target()),"phone_weight":phone.hold_weight,"grip_weight":phone.grip_weight,"pose_weight":game.player.avatar._phone_weight,"phone_contact":game.player.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform),"phone_transform":str(phone.model.global_transform),"body_yaw":game.player.avatar.rotation.y,"camera_yaw":game.player.yaw,"player_position":game.player.global_position,"velocity":game.player.velocity,"action":game.player.avatar.action_name,"progress":game.player.avatar.action_progress,"held_stone":is_instance_valid(game.interaction.held),"hand_attachment":game.interaction.hand_transform().origin}
func capture(id:String,caption:String,inspection:=true) -> void:
	if inspection:
		if game.player.avatar.action_name in ["pickup","place"]:
			inspect(Vector3(.95,1.0,-1.60),Vector3(.05,.43,-.35))
		else:inspect(Vector3(.68,1.52,-1.22),Vector3(.05,1.16,-.19))
	title.text="LR-002 · "+("Пеш аз ислоҳ" if phase=="before" else "Баъди ислоҳ")+" · "+caption
	RenderingServer.set_render_loop_enabled(true)
	await process_frame;await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image();var path:="res://build/grip-"+phase+"-"+id+".png"
	var saved:=picture!=null and not picture.is_empty() and picture.save_png(path)==OK
	var state:=hand_state();state.merge({"id":id,"path":path,"saved":saved,"sha256":FileAccess.get_sha256(path),"inspection_camera":inspection,"first_person_skin":game.player.avatar._first_person})
	rows.append(state);print("GRIP_CAPTURE "+JSON.stringify(state))
	RenderingServer.set_render_loop_enabled(false)
func run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Grip inspection needs actual rendering");quit(2);return
	if "--after" in OS.get_cmdline_user_args():phase="after"
	for path in ["game/player.gd","game/character_visual.gd","game/phone.gd","game/product_world.gd","game/interaction.gd"]:source[path]=FileAccess.get_sha256("res://"+path)
	root.size=Vector2i(1280,720);Engine.max_fps=0
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	phone=game.products.phone;phone.store.setup("user://grip-inspection-"+phase+"-"+str(Time.get_ticks_usec()))
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings();game.frame_sampling_active=false
	game.climate.elapsed_seconds=(9.0-game.Climate.START_HOUR)*60;game._update_climate(0)
	game.player.global_position=Vector3(4,game._shore_height(4,7)+.04,7);game.player.yaw=0;game.player.pitch=-.13;game.player.first_person=false
	camera=Camera3D.new();camera.fov=43;camera.near=.04;game.add_child(camera)
	var canvas:=CanvasLayer.new();root.add_child(canvas);title=Label.new();title.position=Vector2(18,16);title.add_theme_font_size_override("font_size",19);title.add_theme_color_override("font_shadow_color",Color.BLACK);title.add_theme_constant_override("shadow_offset_x",2);title.add_theme_constant_override("shadow_offset_y",2);canvas.add_child(title)
	RenderingServer.set_render_loop_enabled(false);await frames(30)
	press(KEY_P);await frames(8);await capture("phone-opening","Баровардани телефон")
	await frames(42);await capture("phone-held","Нигоҳдорӣ аз наздик")
	key(KEY_D,true);await frames(28);await capture("phone-moving-right","Ҳаракати воқеӣ ба рост");key(KEY_D,false);await frames(22)
	key(KEY_S,true);await frames(28);await capture("phone-moving-back","Ҳаракати воқеӣ ба ақиб");key(KEY_S,false);await frames(22)
	press(KEY_C);await frames(35);game.player.camera.make_current();await capture("phone-first-person","Камераи якум",false)
	press(KEY_C)
	var until:=Time.get_ticks_msec()+10000
	while not phone.focus_mode and Time.get_ticks_msec()<until:await process_frame
	check(phone.focus_mode,"Actual camera input reaches Phone Focus after genuine contact")
	if phone.focus_mode:await capture("phone-focus","Phone Focus",false)
	# Use the ordinary camera action before an external pocket inspection. The
	# player correctly keeps FP arms while its real SpringArm is still near the
	# eye; an external QA camera must not photograph that transitional skin.
	press(KEY_C)
	until=Time.get_ticks_msec()+5000
	while game.player.camera.global_position.distance_to(game.player.pivot.global_position)<.60 and Time.get_ticks_msec()<until:await process_frame
	await frames(2)
	check(not phone.focus_mode and not game.player.first_person and not game.player.avatar._first_person,"Native camera transition reaches Third Person before external pocket inspection")
	press(KEY_P);await frames(7);await capture("phone-pocketing","Баргардонидан ба ҷайб")
	await frames(40)
	check(not phone.is_open and not phone.focus_mode,"Phone pocketing releases focus and input")
	# Move an existing finite pickup into an explicit inspection location, then
	# use its normal context/animation/physics path from this point onward.
	game.player.global_position=Vector3(4,game._shore_height(4,7)+.04,7);game.player.reset_motion();game.player.yaw=0;game.player.pitch=-1.10;game.player.first_person=true
	var stone:RigidBody3D=game.stones.get_child(12);stone.freeze=true;stone.linear_velocity=Vector3.ZERO;stone.angular_velocity=Vector3.ZERO
	stone.global_position=Vector3(4.12,game._shore_height(4.12,6.3)+.065,6.3)
	await frames(60)
	var direction:Vector3=stone.global_position-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z);game.player.pitch=clampf(asin(direction.normalized().y),-1.18,.68)
	await frames(24);game.interaction.refresh_context()
	check(game.interaction.target==stone and game.interaction.action==&"pickup","Original finite stone is selected through actual camera context")
	press(KEY_E);game.player.first_person=false;await frames(16);await capture("stone-reaching","Гирифтани санг")
	await frames(35);game.player.first_person=false;await frames(18);await capture("stone-held","Санги воқеӣ дар даст")
	check(game.interaction.held==stone and stone.held,"Normal authored contact attaches that same stone")
	key(KEY_D,true);await frames(24);await capture("stone-moving","Ҳаракат бо санг");key(KEY_D,false);await frames(18)
	game.player.first_person=true;game.player.pitch=-.18;await frames(30);game.player.camera.make_current();await capture("stone-first-person","Санг дар камераи якум",false)
	game.player.first_person=false;press(KEY_Q);await frames(18);await capture("stone-placing","Гузоштани санг")
	await frames(42)
	check(game.interaction.held==null and not stone.held and not stone.freeze,"Normal place contact restores finite-body physics")
	check(clear_views,"Every close inspection camera has a clear physical view of the actor")
	check(rows.filter(func(row):return row.inspection_camera).all(func(row):return not row.first_person_skin),"Every external inspection frame shows the existing full skinned body")
	var ok:=checks.all(func(row):return row.passed) and rows.all(func(row):return row.saved)
	FileAccess.open("res://build/grip-"+phase+"-render.json",FileAccess.WRITE).store_string(JSON.stringify({"completed":ok,"phase":phase,"source_files":source,"checks":checks,"views":rows,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"physical_A35":false,"scope":"Actual main scene/native input with staged starting positions and close inspection cameras. Completion verifies actions/captures, not artistic approval; inspect every image."},"\t"))
	game.soundscape.shutdown();phone.music.stop();phone.music.stream=null
	while not game.soundscape.playbacks_retired():await process_frame
	game.queue_free();canvas.queue_free();await frames(4);RenderingServer.set_render_loop_enabled(true)
	print("OROM_GRIP_CAPTURE_"+("OK" if ok else "FAILED"));quit(0 if ok else 1)
