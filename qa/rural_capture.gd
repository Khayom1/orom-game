extends SceneTree
## Disclosed inspection cuts in the actual assembled playable native world.
const Scene=preload("res://game/main.tscn")
const Layout=preload("res://game/rural_layout.gd")
var game:Node3D
var lens:Camera3D
var evidence:Array[Dictionary]=[]
func _initialize() -> void:_run.call_deferred()
func frames(count:int) -> void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw
func capture(title:String,eye:Vector3,target:Vector3,hour:float,site:="") -> void:
	game.climate.elapsed_seconds=(hour-game.Climate.START_HOUR)*60;game._update_climate(0)
	game.player.global_position=Vector3(eye.x,game._walk_height(eye.x,eye.z)+.05,eye.z)
	game._update_rural_observers()
	lens.global_position=eye;lens.look_at(target);lens.make_current()
	var until:=Time.get_ticks_msec()+28000
	while Time.get_ticks_msec()<until:
		if game.world_stream.is_area_ready(game.player.position,8) and (site.is_empty() or game.rural_world.sites.has(site)):break
		await frames(1)
	await frames(24)
	var photo:=root.get_texture().get_image()
	if photo==null or photo.is_empty() or photo.save_png("res://build/rural-"+title+".png")!=OK:push_error("Cannot capture "+title);quit(2);return
	evidence.append({"view":title,"eye":eye,"target":target,"hour":hour,"arranged_inspection_cut":true,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"stream":game.world_stream.diagnostics(),"population":game.rural_life.diagnostics()})
func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Rural capture requires actual rendering");quit(2);return
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings()
	game.controls.hud_visible=false;game.frame_sampling_active=false
	game.player.enabled=false;game.player.set_physics_process(false);game.player.avatar.visible=false
	lens=Camera3D.new();lens.fov=66;lens.far=850;game.add_child(lens)
	await capture("bogiston",Vector3(-250,36.3,755),Vector3(-252,36,808),10.1,"bogiston")
	var bakery:Node3D=game.rural_world.sites.bogiston.buildings[3]
	await capture("bakery",bakery.to_global(Vector3(-2.6,1.65,-4.7)),bakery.to_global(Vector3(-2.0,1.2,3.2)),10.1,"bogiston")
	var house:Node3D=game.rural_world.sites.bogiston.buildings[0]
	await capture("rural-home",house.to_global(Vector3(-.8,1.65,-4.4)),house.to_global(Vector3(1.5,1.0,.3)),10.1,"bogiston")
	await capture("orchard",Vector3(-389,32.7,681),Vector3(-400,31,731),16.0)
	await capture("bridge",Vector3(-130,44,981),Layout.BRIDGE_CENTER+Vector3.UP,16.2)
	await capture("chashmasor",Vector3(280,94.3,1485),Vector3(279,94.0,1543),16.4,"chashmasor")
	await capture("spring",Vector3(497,112,1756),Vector3(505,109.8,1770),16.4)
	await capture("rural-night",Vector3(273,94.0,1500),Vector3(251,93.7,1506),23.0,"chashmasor")
	game.player.avatar.visible=true;game.player.set_physics_process(true)
	game.products.phone.toggle();game.products.phone.set_focus(true);game.products.phone.open_app("maps")
	await frames(15)
	root.get_texture().get_image().save_png("res://build/rural-phone-map.png")
	var report:={"passed":evidence.size()==8,"views":evidence,"engine":Engine.get_version_info().string,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"scope":"Actual full native main scene; arranged inspection cuts, not continuous gameplay or A35 proof"}
	var file:=FileAccess.open("res://build/rural-render.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"\t"));file.close()
	game.queue_free();await frames(12);print("OROM_RURAL_RENDER_OK");quit(0)
