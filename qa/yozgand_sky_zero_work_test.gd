extends SceneTree
## Paired actual Vulkan sky readback. Optional PNG directory: OROM_CAPTURE.
## Pass a frozen stock region_sky.gdshader path after --.
const Atmo = preload("res://game/yozgand/region_atmosphere.gd")
const CURRENT = preload("res://game/yozgand/region_sky.gdshader")
const PARAMS := ["valley_horizon","sky_zenith","sky_in_mist","soil_horizon","cloud_lit","cloud_under","sun_tint","sun_position","cloud_strength","sun_strength","clear_day","ultra_ridge_relief","ridge_relief"]
var old_shader:Shader
const DRAW_SIZE:=Vector2i(640,360)
var vp:SubViewport
var cam:Camera3D
var sun:DirectionalLight3D
var env:Environment
var palette:ProceduralSkyMaterial
var atmosphere
var out:String
var failure:=0

func _initialize()->void: run.call_deferred()
func _wait(n:int)->void:
	for i in n: await RenderingServer.frame_post_draw

func _mode(i:int)->void:
	palette.ground_horizon_color = [Color("#ced8dc"),Color("#9b8991"),Color("#243254")][i]
	sun.rotation_degrees=[Vector3(-54.,115.,0.),Vector3(-9.,115.,0.),Vector3(-39.,-64.,0.)][i]
	sun.light_color=[Color(1.,.968,.901),Color("#ffddb9"),Color("#bacbef")][i]
	palette.sky_top_color=[Color("#397bb3"),Color("#2a4161"),Color("#0a1429")][i]
	palette.sky_horizon_color=[Color("#bdcfd9"),Color("#b37663"),Color("#253148")][i]
	atmosphere.apply(env,palette,sun,i)

func _frame(file:String)->PackedByteArray:
	await _wait(2)
	var im:=vp.get_texture().get_image()
	if im==null or im.get_size()!=DRAW_SIZE:
		failure+=1
		return PackedByteArray()
	if not out.is_empty() and im.save_png(out.path_join(file))!=OK:failure+=1
	return im.get_data()

func _pose(index:int)->void:
	# Representative district camera origins/headings from the mapped route
	# reviews. The fixture renders only their shared production sky.
	var eye:Vector3=[Vector3(27.67807,2.592005,89.125),Vector3(1207.2,11.44369,3533.387),Vector3(2878.629,15.22167,5591.175)][index]
	var heading:Vector3=[Vector3(.794, .16,.607),Vector3(.673,.15,.740),Vector3(.602,.18,.798)][index]
	cam.global_position=eye
	cam.look_at(eye+heading)

func _set_path(m:ShaderMaterial, fast:bool)->void:
	var params:Dictionary={}
	for key in PARAMS:params[key]=m.get_shader_parameter(key)
	m.shader=CURRENT if fast else old_shader
	for key in PARAMS:m.set_shader_parameter(key,params[key])

func run()->void:
	out=OS.get_environment("OROM_CAPTURE")
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless":
		printerr("Provide a stock shader after -- and a real rendering driver.")
		quit(2);return
	old_shader=Shader.new()
	old_shader.code=FileAccess.get_file_as_string(args[0])
	if old_shader.code.is_empty():
		printerr("Stock shader unreadable")
		quit(2);return
	root.size=DRAW_SIZE
	vp=SubViewport.new()
	vp.name="FullPixelDistrictSky"
	vp.own_world_3d=true
	vp.size=DRAW_SIZE
	vp.scaling_3d_scale=1.
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(),true)
	cam=Camera3D.new()
	cam.fov=68.
	vp.add_child(cam)
	cam.current=true
	var layer:=WorldEnvironment.new()
	env=Environment.new()
	env.background_mode=Environment.BG_SKY
	palette=ProceduralSkyMaterial.new()
	env.sky=Sky.new()
	env.sky.sky_material=palette
	layer.environment=env
	vp.add_child(layer)
	sun=DirectionalLight3D.new()
	sun.shadow_enabled=false
	vp.add_child(sun)
	atmosphere=Atmo.new()
	_mode(0)
	var m:ShaderMaterial=env.sky.sky_material
	for mode in 3:
		_mode(mode)
		for i in 3:
			_pose(i)
			_set_path(m,false)
			await _wait(4)
			var stock:=await _frame("%d-%d-stock.png"%[mode,i])
			_set_path(m,true)
			await _wait(4)
			var candidate:=await _frame("%d-%d-guard.png"%[mode,i])
			var exact:=not stock.is_empty() and stock==candidate
			if not exact: failure+=1
			print("SKY_ZERO_GUARD_CAPTURE mode=",mode," location=",i," pixels=",vp.size," exact=",exact)
	print("SKY_ZERO_GUARD_DONE ",failure)
	quit(0 if failure==0 else 1)
