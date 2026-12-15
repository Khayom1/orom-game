extends SceneTree
## Real Player/input/skin capture; only the starting locations and inspection
## camera are staged. Frames use fixed60Hz simulation, not a performance claim.
const Scene=preload("res://game/main.tscn")
var game:Node3D
var lens:Camera3D
var label:="current"
var output:=""
var frame_number:=0
var standing_only:=false
var clear_views:=true
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--label="):label=arg.trim_prefix("--label=").get_file()
		if arg=="--standing-only":standing_only=true
	_run.call_deferred()

func key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func check(title:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))

func frame() -> void:
	await physics_frame
	lens.global_position=game.player.global_position+Vector3(3.25,1.32,-3.3)
	lens.look_at(game.player.global_position+Vector3.UP*.9)
	var target:Vector3=game.player.global_position+Vector3.UP*.9
	var hit:=game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(lens.global_position,target,1|16))
	clear_views=clear_views and hit.is_empty()
	await process_frame
	await RenderingServer.frame_post_draw

func sample(kind:String,tick:int) -> bool:
	var player:CharacterBody3D=game.player
	var rig:Skeleton3D=player.avatar.skeleton
	var joints:Dictionary={}
	for name:String in ["Pelvis","L Thigh","L Calf","L Foot","R Thigh","R Calf","R Foot","R Hand","L Hand"]:
		var index:=rig.find_bone("Bip01 "+name)
		var at:=rig.global_transform*rig.get_bone_global_pose(index).origin
		joints[name]=[at.x,at.y,at.z]
	var phase:Variant=player.avatar.get("jump_phase")
	samples.append({"kind":kind,"tick":tick,"position":[player.position.x,player.position.y,player.position.z],"velocity":[player.velocity.x,player.velocity.y,player.velocity.z],"grounded":player.is_on_floor(),"phase":str(phase) if phase!=null else "legacy_air_pose","joints":joints})
	if tick%3!=0:return true
	var photo:=root.get_texture().get_image()
	var ok:=photo!=null and not photo.is_empty() and photo.save_png(output+"/frame-%04d.png"%frame_number)==OK
	frame_number+=1
	if tick in [0,3,9,18,30,42,60,90]:
		ok=ok and photo.save_png("res://build/jump-"+label+"-"+kind+"-%03d.png"%tick)==OK
	return ok

func trial(kind:String,running:bool) -> void:
	game.player.reset_motion();game.player.position=Vector3(4,game._walk_height(4,7)+.025,7)
	game.player.yaw=0;game.player.first_person=false
	for i in 20:await frame()
	if running:
		key(KEY_W,true);key(KEY_SHIFT,true)
		for i in 18:await frame()
	var start:Vector3=game.player.position
	var before:int=game.player.jump_count
	var peak:=start.y
	var saved:=true
	for tick in 108:
		if tick==6:key(KEY_SPACE,true)
		if tick==7:key(KEY_SPACE,false)
		if running and tick==62:key(KEY_W,false);key(KEY_SHIFT,false)
		await frame()
		peak=maxf(peak,game.player.position.y)
		saved=await sample(kind,tick) and saved
	key(KEY_W,false);key(KEY_SHIFT,false);key(KEY_SPACE,false)
	check(kind+" performs one real input-driven jump and returns to supported ground",game.player.jump_count==before+1 and peak-start.y>.55 and game.player.is_on_floor(),{"rise_m":peak-start.y,"count":game.player.jump_count-before,"final":game.player.position})
	check(kind+" saves actual rendered skinned frames",saved)

func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Jump inspection requires native rendering");quit(2);return
	output="res://build/jump-"+label
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings()
	game.frame_sampling_active=false;game.controls.hud_visible=false
	lens=Camera3D.new();lens.fov=38;lens.far=640;game.add_child(lens);lens.make_current()
	Engine.max_fps=0
	for i in 20:await frame()
	await trial("standing",false)
	if not standing_only:await trial("running",true)
	check("inspection camera has an unobstructed physical view of the body",clear_views)
	var ok:=checks.all(func(row):return row.passed)
	var report:={"passed":ok,"checks":checks,"label":label,"frames":frame_number,"sample_hz":60,"frame_image_hz":20,"samples":samples,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"character_sha256":FileAccess.get_sha256("res://game/character_visual.gd"),"player_sha256":FileAccess.get_sha256("res://game/player.gd"),"main_sha256":FileAccess.get_sha256("res://game/main.gd"),"scope":"Actual full scene, InputEventKey, Player physics and Rocketbox skin. One disclosed initial cut per trial, no later position/velocity edits. Inspection camera follows the moving body. Fixed simulation frames, no audio/performance claim."}
	FileAccess.open("res://build/jump-"+label+"-render.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	game.queue_free()
	for i in 14:await physics_frame
	print("OROM_JUMP_RENDER_OK" if ok else "OROM_JUMP_RENDER_FAILED")
	quit(0 if ok else 1)
