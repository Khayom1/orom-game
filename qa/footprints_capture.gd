extends SceneTree
## LR-003: real keyboard walk/run, followed by matched day/night views.
## Only the initial actor/camera placement and clock are staged. No painted marks.
const Scene=preload("res://game/main.tscn")
const Shore=preload("res://game/shore.gd")
var game:Node3D
var lens:Camera3D
var checks:Array[Dictionary]=[]
var views:Array[Dictionary]=[]
var label:="current"

func _initialize()->void:run.call_deferred()
func check(name:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":name,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name+" "+str(detail))
func frames(count:int)->void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw
func key(code:Key,down:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=down
	Input.parse_input_event(event);Input.flush_buffered_events()
func image(id:String)->Image:
	await frames(2)
	var value:=root.get_texture().get_image()
	var path:="res://build/footprints/"+label+"-"+id+".png"
	check("Native framebuffer saved: "+id,value!=null and not value.is_empty() and value.save_png(path)==OK)
	return value
func difference(ground:Image,marked:Image)->Dictionary:
	var changed:=0;var lighter:=0;var darker:=0;var mean_ground:=0.0;var mean_mark:=0.0;var total_change:=0.0
	var rect:=Rect2i(360,180,560,380)
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var a:=ground.get_pixel(x,y);var b:=marked.get_pixel(x,y)
			var la:=a.r*.2126+a.g*.7152+a.b*.0722;var lb:=b.r*.2126+b.g*.7152+b.b*.0722
			total_change+=absf(lb-la)
			if absf(lb-la)<2.0/255.0:continue
			changed+=1;mean_ground+=la;mean_mark+=lb
			lighter+=int(lb>la);darker+=int(lb<la)
	return {"changed_pixels":changed,"lighter_pixels":lighter,"darker_pixels":darker,"ground_luminance":mean_ground/maxi(changed,1),"mark_luminance":mean_mark/maxi(changed,1),"total_luminance_change":total_change,"rect":rect}
func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--footprint-label="):label=arg.trim_prefix("--footprint-label=").validate_filename()
	if DisplayServer.get_name()=="headless":push_error("Footprint inspection requires actual rendering");quit(2);return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/footprints"))
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.settings.adaptive=false;game.settings.quality=1;game._apply_settings()
	game.controls.hud_visible=false;game.set_process(false);Engine.max_fps=0
	game.player.position=Vector3(-6,Shore.height(-6,4.8)+.025,4.8)
	game.player.yaw=-PI/2;game.player.reset_motion()
	RenderingServer.set_render_loop_enabled(false)
	for i in 20:await physics_frame
	key(KEY_W,true)
	for i in 180:await physics_frame
	key(KEY_SHIFT,true)
	for i in 72:await physics_frame
	key(KEY_W,false);key(KEY_SHIFT,false)
	for i in 12:await physics_frame
	check("Actual keyboard walk and run leave a bounded track",game.player.position.x>6 and game.beach.total_stamps>=8 and game.beach.cursor<60,{"player":game.player.position,"total_stamps":game.beach.total_stamps,"cursor":game.beach.cursor})
	game.player.set_physics_process(false);game.player.visible=false
	lens=Camera3D.new();lens.fov=52;lens.far=100;game.add_child(lens)
	lens.global_position=Vector3(.1,3.4,8.2);lens.look_at(Vector3(.1,.43,4.8));lens.make_current()
	RenderingServer.set_render_loop_enabled(true)
	var print_batch:MultiMeshInstance3D
	for child in game.beach.get_children():
		if child is MultiMeshInstance3D and child.multimesh==game.beach.prints:print_batch=child;break
	check("Footprints remain one finite instanced pool",print_batch!=null and game.beach.prints.instance_count==60)
	var initial_night:Dictionary={}
	for sample in [["day",8.5],["night",22.6]]:
		game.climate.elapsed_seconds=(float(sample[1])-game.Climate.START_HOUR)*60.0;game._update_climate(0)
		paused=true
		# Changing the sky clock also updates native reflected lighting. Complete
		# its render work before interpreting small pixel changes as footprint fade.
		await frames(10)
		print_batch.visible=false;var plain:=await image(str(sample[0])+"-ground")
		print_batch.visible=true;var marked:=await image(str(sample[0])+"-marked")
		var change:=difference(plain,marked);views.append({"time":sample[0],"change":change})
		check("Surface impression darkens its real "+str(sample[0])+" background",change.changed_pixels>60 and change.lighter_pixels<=maxi(8,int(change.changed_pixels*.02)),change)
		if sample[0]=="night":initial_night=change
		paused=false
	paused=true;game.beach.advance(16,0)
	var half:=await image("night-half")
	print_batch.visible=false;var half_plain:=await image("night-half-ground");print_batch.visible=true
	var half_change:=difference(half_plain,half)
	check("Aging visibly softens the impression before expiry",half_change.total_luminance_change>initial_night.total_luminance_change*.10 and half_change.total_luminance_change<initial_night.total_luminance_change*.85,half_change)
	game.beach.advance(21,0)
	var faded:=await image("night-faded")
	print_batch.visible=false;var faded_plain:=await image("night-faded-ground");print_batch.visible=true
	var fade_change:=difference(faded_plain,faded)
	check("Expired tread disappears in the native framebuffer without hiding its mesh",fade_change.changed_pixels==0,fade_change)
	views.append({"time":"night16_seconds","change":half_change});views.append({"time":"night37_seconds","change":fade_change})
	paused=false
	var ok:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/footprints/"+label+"-render.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"views":views,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Actual main-scene keyboard walk/run and paired native framebuffer views. Clock/camera/initial position staged. Same paused scene within each pair; not physical Android performance."},"\t"))
	game.queue_free();await frames(14)
	print("OROM_FOOTPRINTS_RENDER_"+("OK" if ok else "FAILED"));quit(0 if ok else 1)
