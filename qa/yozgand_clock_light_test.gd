extends "res://qa/yozgand_cold_start_test.gd"
## Use an unmodified stock Title -> Solo/Host flow. Only the QA clock is
## advanced to sample a day without waiting 24 wall minutes.
func ticks(n:int)->void:
	for i in n:await physics_frame

func run()->void:
	safe_profile = "--android-safe-profile" in OS.get_cmdline_user_args()
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	game.lan.bind_address="127.0.0.1"
	game.lan.session_port=27894
	if not check(await tap("SoloButton") and await wait_for(playing,85.),"stock Solo runs"):quit(1);return
	var visit:CanvasLayer=game.session
	var light:Node=visit.layer_ui.get_node("DistrictLightingPreview")
	var market:Node=visit.world.get_node("DistrictMarketLife")
	var clock:RefCounted=market.clock
	check(light._clock==clock and not light.mode_button.visible,"same simulation clock and no Solo lighting toggle")
	var initial_energy:float=light._sun.light_energy
	check(light.mode==0 and initial_energy>.85,"fresh morning retains day key")
	var max_step:=0.
	var previous:=initial_energy
	var fog_ok:=true
	var range_ok:=true
	var stages:={}
	for m in range(1049,1201):
		clock.elapsed=float(m-476)
		light._physics_process(0.)
		var energy:float=light._sun.light_energy
		max_step=maxf(max_step,absf(energy-previous))
		range_ok=range_ok and energy<=previous+.00003 and energy>=.08
		previous=energy
		stages[light.mode]=true
		fog_ok=fog_ok and (light._env.fog_mode!=Environment.FOG_MODE_EXPONENTIAL or light._env.fog_density<=.00117)
	check(range_ok and max_step<.022 and stages.size()==3,"day→dusk→night has three periods and bounded light per minute")
	check(fog_ok,"never passes depth-fog density to exponential fog")
	check(not light._sun.shadow_enabled and is_equal_approx(light._sun.light_energy,.085) and is_equal_approx(light._env.ambient_light_energy,.13),"authored night held")
	check(light._sun.light_specular<.2 and light.atmosphere._material.get_shader_parameter("sun_strength")==0.,"no daytime material glare or painted sun at night")
	clock.elapsed=float(1440+351-476)
	await ticks(3)
	check(light.mode==1 and light._sun.light_energy>.31,"next market morning advances world light without input")
	clock.elapsed=float(1440+430-476)
	await ticks(3)
	check(light.mode==0 and is_equal_approx(light._sun.light_energy,initial_energy),"new day restored exactly")
	var held:int=light._last_minute
	visit._app_paused=true
	await ticks(150)
	check(light._last_minute==held,"background freezes automatically with shared clock")
	visit._app_paused=false
	print("CLOCK_LIGHT_BOUNDS max_key_change=",max_step)
	if not await close_world("automatic light Solo"):quit(1);return
	if not await enter_host("unchanged local Host",false):quit(1);return
	var host:Node=game.session.layer_ui.get_node("DistrictLightingPreview")
	check(host._clock==null and not host.is_physics_processing() and host.mode_button.visible and host.mode==0,"Host untouched; no local sky clock")
	host.set_mode(1);await ticks(2);check(host.mode==1 and is_equal_approx(host._sun.light_energy,.42),"Host diagnostic dusk retains original strength")
	host.set_mode(2);await ticks(2);check(host.mode==2 and is_equal_approx(host._sun.light_energy,.085),"Host diagnostic night remains unchanged")
	if not await close_world("Host lighting proof"):quit(1);return
	print("DISTRICT_CLOCK_LIGHT ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
