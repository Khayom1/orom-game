extends SceneTree
## Disclosed posed art views of the actual imported skin, separate from AI QA.
const Goat=preload("res://game/rural_goat.gd")
const Fauna=preload("res://game/rural_fauna.gd")
var world:Node3D
var camera:Camera3D
var goats:Array=[]
var checks:Array=[]

func _initialize() -> void:_run.call_deferred()
func frames(count:int) -> void:
	for i in count:await process_frame
func capture(label:String,at:Vector3,target:Vector3,fov:=45.0) -> void:
	camera.position=at;camera.fov=fov;camera.look_at(target)
	await frames(4);await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var error:=image.save_png("res://build/rural-fauna-"+label+".png")
	checks.append({"test":label+" actual skinned image saved","passed":error==OK,"detail":image.get_size()})

func _run() -> void:
	root.size=Vector2i(1280,720);Engine.max_fps=30
	world=Node3D.new();root.add_child(world)
	var environment:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("99b3bf")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("d6e5ef");env.ambient_light_energy=.42
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC;environment.environment=env;world.add_child(environment)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42,-35,0);sun.light_energy=1.4;sun.light_color=Color("ffedce");sun.shadow_enabled=true;world.add_child(sun)
	var ground:=MeshInstance3D.new();var mesh:=PlaneMesh.new();mesh.size=Vector2(100,100);ground.mesh=mesh
	var material:=StandardMaterial3D.new();material.albedo_color=Color("737a48");material.roughness=.95;ground.material_override=material;world.add_child(ground)
	var observer:=Node3D.new();world.add_child(observer)
	var manager:=Fauna.new();world.add_child(manager);manager.setup(observer,null,null);manager.set_physics_process(false);manager.observers=[Vector3.ZERO]
	for i in 4:
		var row:Dictionary=manager.default_state().goats[i];row.position=Vector3((i%2)*2.5,0,floori(i/2.0)*2.4);row.goal=row.position;row.state="rest"
		var goat:=Goat.new();goat.manager=manager;goat.record=row;goat.position=row.position;goat.rotation.y=-.2+float(i)*.2
		world.add_child(goat);goat.set_physics_process(false);goats.append(goat)
	camera=Camera3D.new();camera.near=.05;world.add_child(camera);camera.make_current()
	await frames(6)
	await capture("herd",Vector3(-4.5,3.4,-6),Vector3(1,.65,1))
	await capture("portrait",Vector3(-2.25,1.55,-3.4),Vector3(0,.95,-.3),40)
	goats[0].record.state="graze";goats[0].record.arrived=true
	await frames(48)
	await capture("graze",Vector3(-2.5,1.2,-2.7),Vector3(0,.55,-.4),47)
	var muzzle:Vector3=goats[0].muzzle_position()
	checks.append({"test":"grazing skin retains all15 bones and finite muzzle","passed":goats[0].skeleton.get_bone_count()==15 and muzzle.is_finite(),"detail":muzzle})
	var bad:int=checks.filter(func(c):return not c.passed).size()
	var file:=FileAccess.open("res://build/rural-fauna-render.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failed":bad,"renderer":RenderingServer.get_current_rendering_method(),"scope":"Posed native art review, not gameplay or mobile performance","draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)},"  "));file.close()
	print("OROM_RURAL_FAUNA_RENDER_OK checks=",checks.size()," failures=",bad)
	world.queue_free();await frames(6);quit(0 if bad==0 else 1)
