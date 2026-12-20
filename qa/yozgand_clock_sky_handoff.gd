extends SceneTree
## Native fixed camera A/B fixture. Run this identical external script on R2
## and R3; the stock district lighting scene and DEM sky are real, the foreground
## blocks are static controls rather than an in-game neighborhood.
const Lighting = preload("res://game/yozgand/visit_lighting.gd")
const Clock = preload("res://game/yozgand/market_day.gd")
var view: SubViewport
var light: Node
var clock: RefCounted
var output: String
var failures:=0
var total:=0
var capture:=false

class Avatar extends Node3D:
	var camera: Camera3D

func _initialize()->void: run.call_deferred()

func check(ok:bool,label:String)->void:
	total+=1
	if not ok:
		failures+=1
		printerr("SKY_HANDOFF_FAIL ",label)
	else:print("SKY_HANDOFF_PASS ",label)

func seek(minute:int)->void:
	clock.elapsed=float(minute-Clock.START)
	light._physics_process(0.)

func _box(at:Vector3,dimensions:Vector3,paint:Color)->void:
	var block:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=dimensions
	block.mesh=mesh
	var paint_mat:=StandardMaterial3D.new()
	paint_mat.albedo_color=paint
	paint_mat.roughness=.84
	block.material_override=paint_mat
	view.add_child(block)
	block.position=at

func _snap(minute:int)->void:
	seek(minute)
	for i in 3:await RenderingServer.frame_post_draw
	var img:=view.get_texture().get_image()
	check(img!=null and img.get_size()==view.size and img.save_png(output.path_join("%04d.png"%minute))==OK,"native frame "+str(minute))

func run()->void:
	output=OS.get_environment("OROM_CAPTURE")
	capture=not output.is_empty() and DisplayServer.get_name()!="headless"
	root.size=Vector2i(480,270)
	view=SubViewport.new()
	view.own_world_3d=true
	view.size=root.size
	view.scaling_3d_scale=1.
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var layer:=WorldEnvironment.new()
	layer.environment=Environment.new()
	layer.environment.background_mode=Environment.BG_SKY
	layer.environment.sky=Sky.new()
	layer.environment.sky.sky_material=ProceduralSkyMaterial.new()
	view.add_child(layer)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-54.,115.,0.)
	sun.shadow_enabled=true
	view.add_child(sun)
	var player:=Avatar.new()
	player.camera=Camera3D.new()
	player.add_child(player.camera)
	view.add_child(player)
	player.camera.current=true
	player.camera.position=Vector3(0.,2.65,7.)
	player.camera.look_at(Vector3(.85,3.60,-4.0))
	var ui:=Control.new()
	root.add_child(ui)
	light=Lighting.new()
	ui.add_child(light)
	check(light.setup(view,ui,player,null),"authored environment is mounted")
	clock=Clock.new()
	light.bind_district_clock(clock)
	light.set_physics_process(false)
	for d:int in [1,2]:
		var base:=d*1440
		for m in range(300,421):
			# 07:00 exact endpoint included. Rising sun shadows start at 05:30.
			seek(base+m)
			if m==329 and not capture:check(not sun.shadow_enabled and sun.shadow_opacity==0.,"no new dawn shadow-map frames")
			if m==330 and not capture:check(sun.shadow_enabled and sun.shadow_opacity==0.,"dawn old shadow switch now begins at zero opacity")
			if m==360 and not capture:check(sun.shadow_enabled and sun.shadow_opacity==1.,"dawn established twilight shadows remain exact")
		for m in range(1050,1201):
			seek(base+m)
			if m==1169 and not capture:check(sun.shadow_enabled and sun.shadow_opacity<.01,"dusk shadow opacity near zero before old cutoff")
			if m==1170 and not capture:check(not sun.shadow_enabled and sun.shadow_opacity==0.,"dusk cutoff unchanged with zero opacity")
			if m==1200 and not capture:check(not sun.shadow_enabled and is_equal_approx(sun.light_energy,.085),"deep night retained")
	if not capture:
		var mat:ShaderMaterial=light.atmosphere._material
		for t:int in [1830,1908,2160,2520,2610,2910,3490]:
			seek(t)
			var b:float=mat.get_shader_parameter("clock_sky_bridge")
			var active:bool=t%1440==1080 or t%1440==390
			check(is_equal_approx(b,1. if active else 0.),"clock bridge is localized to sky handoff "+str(t))
	else:
		_box(Vector3(0.,-.32,-53.),Vector3(260.,.6,180.),Color("#8a8379"))
		_box(Vector3(-1.1,1.25,-4.),Vector3(1.5,2.5,1.5),Color("#b2a87c"))
		_box(Vector3(4.1,.75,-8.),Vector3(3.,1.5,2.4),Color("#7f6f5d"))
		_box(Vector3(-22.,1.8,-78.),Vector3(3.5,3.6,3.6),Color("#a88670"))
		for _i in 8:await RenderingServer.frame_post_draw
		# Absolute minutes on day 1; collect pairs bracketing each branch switch.
		for t:int in [0,720,390,389,391,1076,1077,1078,1079,1080,1081,1082,1083,1084,1168,1169,1170,1171]:
			await _snap(1440+t)
	print("SKY_HANDOFF ",total-failures,"/",total)
	quit(1 if failures else 0)
