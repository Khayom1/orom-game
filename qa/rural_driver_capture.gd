extends SceneTree
## Staged actual native scene: the authored NPC walks, boards, physically drives
## and exits. The small fixture is labelled QA and is not a shipping-world view.
const Pickup=preload("res://game/rural_pickup.gd")
const Resident=preload("res://game/village_resident.gd")
const Driver=preload("res://game/rural_driver.gd")
var world: Node3D
var car: RigidBody3D
var actor: CharacterBody3D
var control: Node
var camera: Camera3D
var captured: Array[String]=[]

func _initialize() -> void:_run.call_deferred()
func frames(count: int) -> void:
	for i in count:await physics_frame

func shot(title: String, offset: Vector3, local_target: Vector3, fov:=52.0) -> void:
	camera.position=offset
	camera.look_at(car.global_transform*local_target,Vector3.UP);camera.fov=fov
	RenderingServer.set_render_loop_enabled(true)
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var result:=root.get_texture().get_image().save_png("res://build/rural-driver-"+title+".png")
	if result==OK:captured.append(title)
	RenderingServer.set_render_loop_enabled(false)

func _run() -> void:
	root.size=Vector2i(1280,720);Engine.max_fps=0
	RenderingServer.set_render_loop_enabled(false)
	world=Node3D.new();root.add_child(world)
	var env_node:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("9ebcc7")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_energy=.5
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC;env_node.environment=env;world.add_child(env_node)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-36,-28,0);sun.light_energy=1.3;sun.shadow_enabled=true;world.add_child(sun)
	var ground:=MeshInstance3D.new();ground.position=Vector3(-280,34,700)
	var plane:=PlaneMesh.new();plane.size=Vector2(180,180);ground.mesh=plane
	var material:=StandardMaterial3D.new();material.albedo_color=Color(.35,.39,.28);material.roughness=.95;ground.material_override=material
	world.add_child(ground);ground.create_trimesh_collision()
	var ui:=CanvasLayer.new();world.add_child(ui)
	var label:=Label.new();label.text="Санҷиши муҳаррик • ронанда ва pickup";label.position=Vector2(24,20);label.add_theme_font_size_override("font_size",22);ui.add_child(label)
	car=Pickup.new();car.configure_owned({"id":"capture_pickup","owner":"bog_aziz","home":"bog_home_03","color":Color(.60,.34,.13)},func(_x,_z):return 34.0)
	car.position=Vector3(-300,34.74,720);car.audio_enabled=false;world.add_child(car);car.set_observer(car.position)
	actor=Resident.new();actor.actor_id="bog_aziz";actor.home_id="bog_home_03";actor.model_index=6;actor.position=Vector3(-306,34.045,723);world.add_child(actor)
	control=Driver.new();control.configure(func(_x,_z):return 34.0);world.add_child(control)
	camera=Camera3D.new();camera.near=.03;car.add_child(camera);camera.make_current()
	await frames(150)
	var path: Array[Vector3]=[Vector3(-300,34,720),Vector3(-300,34,700),Vector3(-292,34,684),Vector3(-277,34,674)]
	if not control.begin_trip(actor,car,path):push_error("Capture driver could not begin a real trip");quit(1);return
	await frames(65)
	await shot("walking",Vector3(-7,3,6),Vector3(-1.0,.5,1.2),56)
	for i in 700:
		await physics_frame
		if control.state=="drive":break
	await frames(150)
	await shot("driving",Vector3(-4.1,2.4,-4.7),Vector3(-.15,.60,-.1),51)
	# The camera is beside the passenger eye; both actual wrists and steering
	# wheel remain visible without hiding either hand or the owner's body.
	await shot("hands",Vector3(.57,.99,.18),Vector3(-.42,.55,-.44),73)
	var avatar: Node3D=actor.avatar
	var bone_data: Array=[]
	if avatar!=null and avatar.skeleton!=null:
		for side in ["R","L"]:
			var index: int=avatar.skeleton.find_bone("Bip01_"+side+"_Hand")
			if index<0:
				for b in avatar.skeleton.get_bone_count():
					var title: String=avatar.skeleton.get_bone_name(b)
					if title.ends_with(side+"_Hand") or title.ends_with(side+" Hand"):index=b;break
			if index>=0:bone_data.append({"side":side,"wrist":avatar.skeleton.global_transform*avatar.skeleton.get_bone_global_pose(index).origin})
	for i in 2500:
		await physics_frame
		if control.state=="idle":break
	await shot("parked",Vector3(-5.5,2.7,5.1),Vector3(-.4,.6,.5),58)
	var result:={"captures":captured,"controller":control.diagnostics(),"hand_bones":bone_data,"scope":"Native staged QA fixture with actual authored skinned resident; Compatibility software renderer, not an A35 performance or main-world art claim."}
	var file:=FileAccess.open("res://build/rural-driver-capture.json",FileAccess.WRITE);file.store_string(JSON.stringify(result,"\t"));file.close()
	print("OROM_RURAL_DRIVER_VISUAL_"+("OK" if captured.size()==4 and control.state=="idle" else "FAIL")+" "+JSON.stringify(result))
	var passed: bool=captured.size()==4 and control.state=="idle"
	world.queue_free();await frames(16)
	quit(0 if passed else 1)
