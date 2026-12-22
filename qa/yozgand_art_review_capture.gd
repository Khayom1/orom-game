extends SceneTree
## Matched art views of the actual district with its private visit light controller.
## A separate QA camera is not an uninterrupted playthrough or device benchmark.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const NATIVE_LIGHT=preload("res://game/yozgand/visit_lighting.gd")
const SITES=preload("res://world/yozgand/family_sites.json")
var view:SubViewport
var area:Node3D
var cue:Node3D

class ViewActor extends Node3D:
	var camera:=Camera3D.new()
	func _ready()->void:add_child(camera)

func _initialize()->void:call_deferred("run")
func _tick(n:int)->void:
	for _i in n:await physics_frame
func run()->void:
	view=SubViewport.new();view.own_world_3d=true;view.size=Vector2i(800,500)
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if OS.get_environment("OROM_ART_HIGH")=="1":
		view.scaling_3d_scale=1.0
		view.msaa_3d=Viewport.MSAA_4X
		view.anisotropic_filtering_level=Viewport.ANISOTROPY_8X
	root.add_child(view)
	area=AREA.instantiate();view.add_child(area)
	var spawn:Vector3=area.arrival_marker()
	area.set_visit_focus(spawn)
	await _tick(6)
	cue=area.get_node("AuthoredGateNightCues")
	if not area.build_ok or not is_instance_valid(cue.mesh_node) or cue.placements.size()!=2:
		printerr("Night cue mounting failed");quit(1);return
	var folder:=OS.get_environment("OROM_CAPTURE")
	if folder.is_empty():
		printerr("Create an output directory and set OROM_CAPTURE")
		quit(64)
		return
	await pictures(folder)

func pictures(folder:String)->void:
	# Same native private-visit light controller, no changes to its night or torch setup.
	var env:=WorldEnvironment.new();var e:=Environment.new();var sky:=Sky.new();var sm:=ProceduralSkyMaterial.new()
	sky.sky_material=sm;e.sky=sky;e.background_mode=Environment.BG_SKY;env.environment=e;view.add_child(env)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-54.,115.,0.);sun.light_energy=1.0;sun.light_color=Color(1.0,.93,.80);sun.shadow_enabled=true;sun.directional_shadow_max_distance=42.0;view.add_child(sun)
	var avatar:=ViewActor.new();view.add_child(avatar)
	var cam:=avatar.camera;cam.fov=69.;cam.current=true;cam.far=5200.
	var ui:=Control.new();root.add_child(ui)
	var light:=NATIVE_LIGHT.new();ui.add_child(light)
	if not light.setup(view,ui,avatar):
		printerr("Native night controls not available");quit(1);return
	var samples: Array = [
		["day-lane",Vector3(-148,1.68,-17),Vector3(-61,2.05,-21),0.0,0],
		["day-mosque",Vector3(42,2.50,34),Vector3(-5,2.1,0),0.0,0],
		["day-orchard",Vector3(258,10.,-43),Vector3(158,2.2,-95),0.0,0],
		["day-east-valley",Vector3(10.,2.4,-9.),Vector3(265.,8.0,-102.),0.0,0],
		["day-fields",Vector3(85,580,523),Vector3(80,0,-12),850.0,0],
		["night-control",Vector3(-148,1.68,-17),Vector3(-61,2.05,-21),0.0,2],
	]
	var only:=OS.get_environment("OROM_ART_VIEWS").split(",",false)
	for sample: Array in samples:
		if not only.is_empty() and str(sample[0]) not in only:continue
		var pos:Vector3=sample[1]
		var target:Vector3=sample[2]
		var overview:float=sample[3]
		cam.projection=Camera3D.PROJECTION_ORTHOGONAL if overview>0.0 else Camera3D.PROJECTION_PERSPECTIVE
		if overview>0.0: cam.size=overview
		if overview==0.0:
			pos.y+=area.height_local(pos.x,pos.z)
			target.y+=area.height_local(target.x,target.z)
		if not pos.is_finite() or not target.is_finite(): quit(7);return
		area.set_visit_focus(pos)
		cam.global_position=pos
		cam.look_at(target)
		light.set_mode(sample[4])
		await _tick(5)
		for _i in 2:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame
			await RenderingServer.frame_post_draw
		var key:String=sample[0]
		var err:=view.get_texture().get_image().save_png(folder.path_join(key+".png"))
		if err!=OK:printerr("Capture failed ",err);quit(1);return
		print("YOZGAND_ART_CAPTURE ",key," camera=",pos," fov=",cam.fov," size=",view.size)
	quit()
