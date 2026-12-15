extends SceneTree
## Actual full main-scene views; camera positions/time are disclosed arranged
## inspection cuts. No generated images or fixed-FPS performance claim.
const Scene=preload("res://game/main.tscn")
var game: Node3D
var lens: Camera3D
var evidence: Array[Dictionary]=[]

func _initialize() -> void: _run.call_deferred()
func frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw

func capture(title: String, eye: Vector3, target: Vector3, hour: float) -> void:
	game.climate.elapsed_seconds=(hour-game.Climate.START_HOUR)*60.0
	game._update_climate(0)
	game.player.global_position=Vector3(eye.x,game._walk_height(eye.x,eye.z)+.04,eye.z)
	game.player.reset_motion()
	lens.global_position=eye;lens.look_at(target)
	lens.make_current()
	await frames(12)
	var photo:=root.get_texture().get_image()
	if photo==null or photo.is_empty() or photo.save_png("res://build/village-"+title+".png")!=OK:
		push_error("Cannot capture actual village view "+title);quit(2);return
	evidence.append({"view":title,"camera_position":eye,"target":target,"game_hour":hour,"arranged_inspection_cut":true,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"settlement":game.settlement.diagnostics()})

func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Village capture requires rendering");quit(2);return
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings()
	game.controls.hud_visible=false;game.frame_sampling_active=false
	game.player.enabled=false
	lens=Camera3D.new();lens.fov=65;game.add_child(lens)
	await frames(5)
	await capture("street",Vector3(5,9.2,116),Vector3(-8,8.0,151),9.8)
	var house: Node3D=game.settlement.buildings[0]
	await capture("home",house.to_global(Vector3(-.8,1.65,-4.4)),house.to_global(Vector3(1.5,1.0,.3)),9.8)
	var tea: Node3D=game.settlement.buildings[3]
	await capture("teahouse",tea.to_global(Vector3(-3.8,1.65,-4.1)),tea.to_global(Vector3(1.8,1.05,1.8)),16.5)
	await capture("night",Vector3(-6,8.3,125),Vector3(-26,8.0,132),23.0)
	await capture("approach",Vector3(0,game._shore_height(0,91)+2.5,91),Vector3(0,7.4,120),9.8)
	var report:={"passed":evidence.size()==5,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"scope":"Five arranged inspection cameras in actual full playable world; no A35 performance claim","views":evidence}
	FileAccess.open("res://build/village-render.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("OROM_VILLAGE_RENDER_OK")
	game.queue_free();await process_frame;await process_frame;quit(0)
