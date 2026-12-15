extends SceneTree
## Actual main-scene before/after, identical cameras. No painted evidence.
const Scene=preload("res://game/main.tscn")
const Banks=preload("res://game/rural_banks.gd")
const Rural=preload("res://game/rural_layout.gd")
var game:Node3D
var banks:Node3D
var lens:Camera3D
var checks:Array[Dictionary]=[]
var views:Array[Dictionary]=[]
func _initialize() -> void:run.call_deferred()
func check(ok:bool,label:String,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(count:int) -> void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw
func stage(at:Vector3,eye:Vector3,target:Vector3) -> bool:
	RenderingServer.set_render_loop_enabled(false)
	game.player.set_physics_process(false);game.player.global_position=at;game.player.reset_motion()
	game._update_rural_observers();lens.global_position=eye;lens.look_at(target);lens.make_current()
	banks.clear()
	var deadline:=Time.get_ticks_msec()+45000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if game.world_stream.is_area_ready(at,42) and not banks._job.is_empty():continue
		if game.world_stream.is_area_ready(at,42) and banks.diagnostics().instances>15 and banks._active.size()>=mini(4,banks._wanted.size()) and not banks.diagnostics().building:break
	RenderingServer.set_render_loop_enabled(true)
	game.climate.elapsed_seconds=(15.8-game.Climate.START_HOUR)*60;game._update_climate(0)
	banks.update_climate(game.climate.conditions)
	await frames(3)
	return game.world_stream.is_area_ready(at,10) and banks.diagnostics().instances>15
func capture(id:String,enabled:bool) -> Dictionary:
	banks.visible=enabled
	await frames(2)
	var image:=root.get_texture().get_image();var path:="res://build/rural-banks-"+id+("-after" if enabled else "-before")+".png"
	var ok:=image!=null and not image.is_empty() and image.save_png(path)==OK
	check(ok,"Actual unchanged-camera capture: "+id+(" after" if enabled else " before"))
	return {"path":path,"sha256":FileAccess.get_sha256(path),"width":image.get_width(),"height":image.get_height(),"draw_calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
func run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Bank inspection requires real rendering");quit(2);return
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings();game.controls.hud_visible=false;game.frame_sampling_active=false;game.player.visible=false
	lens=Camera3D.new();lens.fov=61;lens.far=850;game.add_child(lens)
	var existing:=get_first_node_in_group("orom_rural_banks")
	if existing!=null:banks=existing
	else:banks=Banks.new();game.add_child(banks);banks.setup(game.player,game.rural_world.is_ground_ready)
	for view:Dictionary in [
		{"id":"creek","at":Vector3(420,84.5,1472.5),"eye":Vector3(425,87.5,1477),"target":Vector3(419,84.5,1470)},
		{"id":"mouth","at":Vector3(249,.8,26),"eye":Vector3(255,4.0,12),"target":Vector3(245,.2,38)}]:
		var ready:=await stage(view.at,view.eye,view.target)
		check(ready,"Real streamed terrain and bank geometry settle: "+str(view.id),banks.diagnostics())
		# Freeze simulation/streaming during the pair so unrelated trees/actors
		# cannot appear between the two otherwise identical native views.
		paused=true
		var before:=await capture(view.id,false);var after:=await capture(view.id,true)
		paused=false
		check(before.sha256!=after.sha256,"Native framebuffer changes with cosmetic detail: "+str(view.id))
		views.append({"id":view.id,"eye":view.eye,"target":view.target,"before":before,"after":after,"diagnostics":banks.diagnostics()})
	var ok:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/rural-banks-render.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"views":views,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"physical_A35":false,"scope":"Actual main scene, staged observer/camera; same scene and camera before/after toggling only new cosmetic banks. Counts are illustrative frame observations, not device performance."},"\t"))
	game.queue_free();await frames(14)
	print("OROM_RURAL_BANKS_RENDER_"+("OK " if ok else "FAILED ")+str(checks.size()));quit(0 if ok else 1)
