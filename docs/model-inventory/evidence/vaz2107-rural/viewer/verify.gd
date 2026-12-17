extends SceneTree
## View the same authored geometry that the LR-127 attachment uses.
var car:Node3D
var camera:Camera3D
var cabin:Node3D
var near:Node3D
var far:Node3D
var far_wheels:Array[Node3D]=[]
var near_wheels:Array[Node3D]=[]

func _initialize():run.call_deferred()
func scene(path:String) -> Node3D:return (load(path) as PackedScene).instantiate() as Node3D
func cap(title:String, at:Vector3, look:Vector3, fov:float)->void:
	camera.position=at;camera.look_at(look,Vector3.UP);camera.fov=fov
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var p:="res://evidence/"+title+".png"
	var im:=root.get_texture().get_image()
	assert(not im.is_empty() and im.save_png(p)==OK)
	print("VAZ_STOCK_2107 ",title," ",im.get_size()," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func run():
	root.size=Vector2i(1280,720)
	var w:=Node3D.new();root.add_child(w)
	var envn:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("8ca5ab")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("e7e1cf");env.ambient_light_energy=.49
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC;envn.environment=env;w.add_child(envn)
	var k:=DirectionalLight3D.new();k.rotation_degrees=Vector3(-36,-40,0);k.light_energy=1.19;k.light_color=Color("fff0d6");k.shadow_enabled=true;w.add_child(k)
	var k2:=DirectionalLight3D.new();k2.rotation_degrees=Vector3(-31,142,5);k2.light_energy=.35;k2.light_color=Color("b7d7dc");w.add_child(k2)
	var land:=MeshInstance3D.new();var p:=PlaneMesh.new();p.size=Vector2(200,200);land.mesh=p
	var m:=StandardMaterial3D.new();m.albedo_color=Color("827963");m.roughness=.91;land.material_override=m;w.add_child(land)
	car=Node3D.new();w.add_child(car)
	near=scene("res://assets/body_near.glb");car.add_child(near)
	far=scene("res://assets/body_far.glb");car.add_child(far);far.hide()
	if ResourceLoader.exists("res://assets/interior_near.glb"):
		cabin=scene("res://assets/interior_near.glb");car.add_child(cabin)
	for local in [Vector3(-.6825,.286,-1.212),Vector3(.6825,.286,-1.212),Vector3(-.6605,.286,1.212),Vector3(.6605,.286,1.212)]:
		var n:=scene("res://assets/wheel_near.glb");n.position=local;car.add_child(n);near_wheels.append(n)
		var f:=scene("res://assets/wheel_far.glb");f.position=local;car.add_child(f);f.hide();far_wheels.append(f)
	camera=Camera3D.new();camera.near=.027;w.add_child(camera);camera.make_current()
	await cap("front",Vector3(-4.25,2.13,-5.79),Vector3(0,.74,.11),42.)
	await cap("side",Vector3(-5.18,1.32,.19),Vector3(0,.74,.14),47.)
	await cap("rear",Vector3(4.05,2.20,5.3),Vector3(0,.77,.31),46.)
	if cabin:
		await cap("driver",Vector3(-.387,1.155,-.069),Vector3(-.045,1.011,-1.10),72.)
		await cap("passenger",Vector3(.429,1.049,-.222),Vector3(-.332,.825,-.67),75.)
		cabin.hide()
	near.hide();far.show()
	for a in near_wheels:a.hide()
	for a in far_wheels:a.show()
	await cap("far",Vector3(-4.25,2.13,-5.79),Vector3(0,.74,.11),42.)
	quit(0)
