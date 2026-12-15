extends SceneTree
## Native shader/HLOD inspection fixture; the full product has separate captures.
const Stream=preload("res://game/world_stream.gd")
const Shore=preload("res://game/shore.gd")
const Rural=preload("res://game/rural_layout.gd")
var world:Node3D
var stream:Node3D
var checks:Array[Dictionary]=[]
func _initialize() -> void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func run() -> void:
	root.size=Vector2i(960,540);Engine.max_fps=30
	world=Node3D.new();root.add_child(world)
	var environment:=WorldEnvironment.new();var settings:=Environment.new()
	settings.background_mode=Environment.BG_SKY
	var sky:=Sky.new();var sky_material:=ProceduralSkyMaterial.new()
	sky_material.sky_top_color=Color("4d8bb8");sky_material.sky_horizon_color=Color("bdccce")
	sky_material.ground_horizon_color=Color("bdccce");sky_material.ground_bottom_color=Color("747e6c")
	sky.sky_material=sky_material;settings.sky=sky
	settings.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;settings.ambient_light_color=Color("b2c4d1");settings.ambient_light_energy=.5
	settings.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	environment.environment=settings;world.add_child(environment)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-34,-38,0);sun.light_energy=1.35;world.add_child(sun)
	var material:=Stream.create_material()
	Shore.build_land(world,material)
	stream=Stream.new();world.add_child(stream);stream.configure(material)
	stream.set_observers([Vector3(-45,11,345)])
	var camera:=Camera3D.new();camera.far=3200;camera.fov=63;world.add_child(camera);camera.make_current()
	camera.position=Vector3(70,Rural.height(70,305)+38,305);camera.look_at(Vector3(-90,Rural.height(-90,650)+6,650))
	var deadline:=Time.get_ticks_msec()+75000
	while Time.get_ticks_msec()<deadline and (not stream.diagnostics().backdrop_ready or stream.diagnostics().physics_cells<9):await process_frame
	check("native capture has completed coarse horizon and loaded real near collision",stream.diagnostics().backdrop_ready and stream.diagnostics().physics_cells>=9,stream.diagnostics())
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://build")
	var first:=root.get_texture().get_image()
	check("actual daylight terrain shader frame saves",first!=null and first.save_png("res://build/world-stream-day.png")==OK)
	stream.update_climate({"wetness":.88})
	material.set_shader_parameter("rain_wetness",.88)
	var eye:=Vector3(-18,Rural.height(-18,303)+1.8,303)
	camera.position=eye;camera.look_at(Vector3(-40,Rural.height(-40,340)+.7,340))
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var second:=root.get_texture().get_image()
	check("actual wet ground close view saves",second!=null and second.save_png("res://build/world-stream-wet.png")==OK)
	var passed:=checks.all(func(c):return c.passed)
	FileAccess.open("res://build/world-stream-capture.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"scope":"Native isolated terrain shader and whole-world HLOD, not full product or device FPS"},"\t"))
	world.queue_free();await process_frame;await process_frame
	print("OROM_WORLD_STREAM_CAPTURE_OK" if passed else "OROM_WORLD_STREAM_CAPTURE_FAILED")
	quit(0 if passed else 1)
