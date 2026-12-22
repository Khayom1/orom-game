extends SceneTree
## Stock OROM settings/frozen main >> independent lighting preview >> safe return.
var count:=0
var failed:=0
func _initialize()->void:
	call_deferred("_run")
func check(ok:bool, why:String)->void:
	count+=1
	if not ok:
		failed+=1
		printerr("FAIL ",why)
func _run()->void:
	var game:Node3D=load("res://game/main.tscn").instantiate()
	game.inspection=true
	root.add_child(game)
	for i in 10:await physics_frame
	var key:=InputEventKey.new()
	key.physical_keycode=KEY_ESCAPE
	key.pressed=true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await process_frame
	var visit:CanvasLayer=game.yozgand_visit
	check(game.settings_panel.visible,"stock GUI")
	visit.start_button.pressed.emit()
	for i in 1400:
		if visit.active():break
		await process_frame
	check(visit.active(),"actual visit")
	if not visit.active():quit(1);return
	var before:float=game.clock_seconds
	var setup:Node=visit.layer_ui.get_node_or_null("DistrictLightingPreview")
	if setup==null: check(false,"lighting UI");quit(1);return
	check(setup.mode==0 and not setup.torch.visible,"original daylight, no torch by default")
	check(visit.menu_button.visible and not visit.options_panel.visible and not setup.mode_button.is_visible_in_tree() and not setup.torch_button.is_visible_in_tree(),"ordinary play starts without preview controls")
	check(not visit.waypoint_panel.visible,"guidance off until the user asks")
	visit.menu_button.pressed.emit()
	check(visit.options_panel.visible and setup.mode_button.is_visible_in_tree() and setup.torch_button.is_visible_in_tree(),"preview controls available inside the menu")
	visit.navigation_button.set_pressed(true)
	var sun:DirectionalLight3D=setup._sun
	var env:Environment=setup._env
	var day_energy:=sun.light_energy
	var day_specular:=sun.light_specular
	var day_sky:Color=setup._sky.sky_top_color
	var day_ambient:=env.ambient_light_energy
	var district_sky := env.sky.sky_material as ShaderMaterial
	check(bool(district_sky.get_shader_parameter("clear_day")), "daytime uses the layered valley sky")
	check(env.fog_mode == Environment.FOG_MODE_DEPTH and env.fog_depth_begin > 30.0 and env.fog_depth_end > 600.0, "valley haze does not cover the near houses")
	var pos:Vector3=game.player.global_position
	setup.mode_button.pressed.emit()
	check(setup.mode==1 and is_equal_approx(sun.light_specular,day_specular) and sun.light_energy<day_energy and env.ambient_light_energy<day_ambient,"dusk changes only private lighting")
	setup.mode_button.pressed.emit()
	check(setup.mode==2 and sun.light_energy<.1 and not sun.shadow_enabled,"dark night, no directional shadows")
	check(not bool(district_sky.get_shader_parameter("clear_day")) and env.fog_mode == Environment.FOG_MODE_EXPONENTIAL and is_equal_approx(env.fog_density, .00067), "night keeps its original shader and fog")
	check(day_specular > 0. and is_equal_approx(sun.light_specular,day_specular*.12),"night suppresses shadowless directional glints only")
	setup.torch_button.set_pressed(true)
	check(setup.torch.visible and not setup.torch.shadow_enabled and setup.torch.spot_range<=55.0,"one local projector only")
	check(setup.torch.get_parent()==visit.visitor.camera,"torch follows live camera")
	setup.torch_button.set_pressed(false)
	check(not setup.torch.visible,"torch turns fully off")
	setup.mode_button.pressed.emit()
	check(setup.mode==0 and is_equal_approx(sun.light_specular,day_specular) and is_equal_approx(sun.light_energy,day_energy) and setup._sky.sky_top_color==day_sky and is_equal_approx(env.ambient_light_energy,day_ambient),"exact daylight restoration")
	check(bool(district_sky.get_shader_parameter("clear_day")) and env.fog_mode == Environment.FOG_MODE_DEPTH, "daytime haze and sky restore after night")
	visit.options_rows.get_node("ResumeVisit").pressed.emit()
	check(not visit.options_panel.visible and not visit.visit_controls.menu_open and visit.waypoint_panel.visible and not visit.waypoint_panel.caption.visible,"optional guide is compact and the controls return")
	visit._action(&"photo")
	check(not visit.menu_button.visible and not visit.waypoint_panel.visible and not visit.visit_controls.hud_visible,"full clean view hides even the menu and guide")
	visit._action(&"photo")
	check(visit.menu_button.visible and visit.waypoint_panel.visible and visit.visit_controls.hud_visible,"ordinary clean-view exit restores only opted-in controls")
	for i in 6:await physics_frame
	check(is_equal_approx(game.clock_seconds,before) and game.player.global_position.is_equal_approx(pos),"no main position or clock effects")
	var actual:SpotLight3D=setup.torch
	visit.close_visit()
	for i in 3:await process_frame
	check(not visit.active() and not is_instance_valid(actual) and game.visible,"isolated lighting freed on return")
	print("YOZGAND_LIGHTING_PREVIEW ",count-failed,"/",count)
	quit(0 if failed==0 else 1)
