extends SceneTree
## Actual isolated Phone module/world-camera rendering; no substitute screenshots.
const Phone=preload("res://game/phone.gd")
const Player=preload("res://game/player.gd")
const Climate=preload("res://game/climate.gd")
const Video=preload("res://game/phone_video.gd")
const SOURCES := ["game/phone.gd","game/phone_model.gd","game/phone_ui.gd","game/phone_store.gd","game/phone_video.gd","game/player.gd","game/character_visual.gd","qa/phone_lifecycle_capture.gd"]
var stage:Node3D
var phone:Node3D
var checks:Array[Dictionary]=[]
var sources:Dictionary={}
var files:Array[String]=[]
func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes()->Dictionary:
	var out:Dictionary={}
	for path in SOURCES:out[path]=FileAccess.get_sha256("res://"+path)
	return out
func draws(count:int)->void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw
func notify_app(what:int)->void:root.propagate_notification(what)
func solid(mesh:Mesh,at:Vector3,color:Color)->void:
	var node:=MeshInstance3D.new();node.mesh=mesh;node.position=at
	var material:=StandardMaterial3D.new();material.albedo_color=color;material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override=material;stage.add_child(node)
func ready_camera()->void:
	phone.open_app("camera");phone.set_camera_mode("photo")
	if phone.selfie:phone.switch_lens()
	await draws(3)
func jpg_valid(item:Dictionary)->bool:
	var image:=Image.load_from_file(phone.store.media_path(item))
	if image==null or image.is_empty():return false
	if image.get_size()!=Phone.CAMERA_SIZE:return false
	var minimum:=1.0;var maximum:=0.0
	for y in range(0,image.get_height(),16):
		for x in range(0,image.get_width(),16):
			var c:=image.get_pixel(x,y);var value:float=maxf(c.r,maxf(c.g,c.b))
			minimum=minf(minimum,value);maximum=maxf(maximum,value)
	return maximum-minimum>.12
func avi_valid(item:Dictionary)->bool:
	var video:=Video.new()
	if video.open(phone.store.media_path(item))!=OK:return false
	return video.frame_count()==int(item.get("frames",0)) and video.frame_count()>=2 and video.width==Phone.CAMERA_SIZE.x and video.height==Phone.CAMERA_SIZE.y and is_finite(video.frame_rate) and video.frame_rate>0.0
func export_media(item:Dictionary,name:String)->void:
	var path:="res://build/"+name
	check("saved "+name+" copies from the actual gallery file",DirAccess.copy_absolute(phone.store.media_path(item),ProjectSettings.globalize_path(path))==OK)
	files.append(path)

func run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	sources=hashes()
	if DisplayServer.get_name()=="headless":
		push_error("Phone lifecycle capture requires an actual renderer");quit(2);return
	if RenderingServer.get_current_rendering_method()!="mobile":
		push_error("Phone lifecycle capture requires the actual Mobile renderer");quit(2);return
	root.size=Vector2i(1280,720)
	stage=Node3D.new();root.add_child(stage)
	var environment:=WorldEnvironment.new();var setup:=Environment.new()
	setup.background_mode=Environment.BG_COLOR;setup.background_color=Color(.06,.10,.15)
	environment.environment=setup;stage.add_child(environment)
	var box:=BoxMesh.new();box.size=Vector3(1.0,1.8,.4);solid(box,Vector3(-.65,1.0,-3),Color(.82,.13,.06))
	var sphere:=SphereMesh.new();sphere.radius=.48;sphere.height=.96;solid(sphere,Vector3(.65,1.25,-2.8),Color(.06,.35,.85))
	var floor:=PlaneMesh.new();floor.size=Vector2(14,14);solid(floor,Vector3.ZERO,Color(.15,.26,.14))
	var body:=Player.new();stage.add_child(body);body.enabled=false
	var camera:=Camera3D.new();camera.position=Vector3(1.1,1.6,.8);stage.add_child(camera);camera.look_at(Vector3(.16,1.3,-.33));camera.current=true
	phone=Phone.new();phone.save_directory="user://phone-lifecycle-render-"+str(Time.get_ticks_usec());stage.add_child(phone);phone.setup(body,Climate.new())
	await ready_camera()
	phone.shutter();await draws(4)
	check("ordinary foreground shutter saves a nonblank actual camera JPEG",phone.store.media.size()==1 and jpg_valid(phone.store.media[0]))
	if not phone.store.media.is_empty():export_media(phone.store.media[0],"phone-lifecycle-foreground.jpg")
	for boundary in ["pause","focus","screen","app","pocket","lens","mode"]:
		await ready_camera()
		var count:int=phone.store.media.size()
		phone.shutter();await RenderingServer.frame_post_draw
		check(boundary+" begins with a real suspended photo request",phone._photo_pending)
		match boundary:
			"pause":notify_app(Node.NOTIFICATION_APPLICATION_PAUSED)
			"focus":notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"screen":phone.set_screen(false)
			"app":phone.open_app("notes")
			"pocket":phone.put_away()
			"lens":phone.switch_lens()
			"mode":phone.set_camera_mode("video")
		await draws(3)
		check(boundary+" cancels the suspended request without saving stale pixels",not phone._photo_pending and phone.store.media.size()==count)
		if boundary=="pause":notify_app(Node.NOTIFICATION_APPLICATION_RESUMED)
		if boundary=="focus":notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await ready_camera()
	var count:int=phone.store.media.size()
	phone.shutter();await RenderingServer.frame_post_draw
	var cancelled_generation:int=phone._photo_generation
	phone.put_away();phone.open_app("camera");phone.shutter()
	var replacement_generation:int=phone._photo_generation
	await RenderingServer.frame_post_draw
	check("cancelled old coroutine cannot consume the replacement shutter",replacement_generation>cancelled_generation and phone._photo_pending and phone.store.media.size()==count)
	await RenderingServer.frame_post_draw
	check("replacement request retains its own two real draws and saves exactly once",not phone._photo_pending and phone.store.media.size()==count+1 and jpg_valid(phone.store.media[0]))
	await draws(2)
	check("cancelled coroutine cannot create a duplicate later",phone.store.media.size()==count+1)
	export_media(phone.store.media[0],"phone-lifecycle-replacement.jpg")
	phone.set_camera_mode("video");phone.start_recording()
	var deadline:=Time.get_ticks_msec()+10000
	while phone.recording and phone._video.frames.size()<2 and Time.get_ticks_msec()<deadline:await draws(1)
	check("video records at least two actual viewport frames before focus loss",phone.recording and phone._video.frames.size()>=2)
	notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var after_video:int=phone.store.media.size()
	var item:Dictionary=phone.store.media[0] if after_video>0 else {}
	check("focus loss stops and saves the real bounded silent video",not phone.recording and phone._video==null and item.get("type","")=="video" and int(item.get("frames",0))>=2 and not bool(item.get("audio",true)) and avi_valid(item))
	await draws(3)
	check("pending video completion cannot append or restart after focus loss",not phone.recording and not phone._capture_busy and phone.store.media.size()==after_video and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	if item.get("type","")=="video":export_media(item,"phone-lifecycle-background-stop.avi")
	notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check("foreground does not silently restart recording",not phone.recording)
	await ready_camera()
	phone.set_camera_mode("video");phone.start_recording()
	# Submit through the production asynchronous frame function. Every frame
	# below still comes from the real shared World3D viewport at post-draw.
	phone._capture_video_frame(.1);await RenderingServer.frame_post_draw
	phone._capture_video_frame(.1);await RenderingServer.frame_post_draw
	phone._capture_video_frame(.1)
	var previous_recorder:RefCounted=phone._video
	check("old video frame owns the pending latch before restart",phone._capture_busy and previous_recorder.frames.size()>=2)
	phone.stop_recording();phone.start_recording()
	var replacement_recorder:RefCounted=phone._video
	phone._capture_video_frame(.1)
	check("restart cannot schedule a second frame while old completion owns the latch",phone._capture_busy and replacement_recorder!=previous_recorder and replacement_recorder.frames.is_empty())
	await RenderingServer.frame_post_draw
	check("old completion discards its pixels before releasing the shared latch",not phone._capture_busy and replacement_recorder.frames.is_empty())
	phone._capture_video_frame(.1);await RenderingServer.frame_post_draw
	check("new recorder subsequently captures exactly its own first frame",not phone._capture_busy and replacement_recorder.frames.size()==1)
	phone._capture_video_frame(.1);await RenderingServer.frame_post_draw
	phone.stop_recording()
	var restarted_item:Dictionary=phone.store.media[0]
	check("restarted recorder writes a separate valid actual AVI",restarted_item.get("type","")=="video" and avi_valid(restarted_item))
	export_media(restarted_item,"phone-lifecycle-video-restart.avi")
	previous_recorder=null;replacement_recorder=null
	await ready_camera()
	var output:="res://build/phone-lifecycle-world.png"
	phone.camera_viewport.get_texture().get_image().save_png(output);files.append(output)
	check("all actual render-source bytes remained unchanged",hashes()==sources)
	var passed:bool=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"source_hashes":sources,"source_unchanged":hashes()==sources,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"files":files,"scope":"Actual isolated 3D Phone module, imported Player and rendered colored world. Tests asynchronous capture identity and cancellation, not whole-game visual art, physical Android lifecycle or performance."}
	var file:=FileAccess.open("res://build/phone-lifecycle-render.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"\t"));file.close()
	phone.put_away();await draws(3);stage.queue_free();await draws(4)
	if passed:print("OROM_PHONE_LIFECYCLE_RENDER_OK: ",checks.size())
	quit(0 if passed else 1)
