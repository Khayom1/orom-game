extends "res://qa/room_civic_code_peer.gd"
## WSS room, two Godot avatars. For a short reproducible test, move BOTH
## readers by the same fixed calendar offset; the actual host clock, packets,
## rain, road shaders, phone app and camera remain untouched. The full calendar
## and transition ranges have separate independent tests.
func compare()->void:
	var w=game.lan._civic
	if not check(await wait_for(func()->bool:return (w.features()&32)!=0 and is_instance_valid(w.services.weather),28.),"both runtime versions support shared district rain"):return
	var weather:Node3D=w.services.weather
	check(is_instance_valid(weather) and s._local_weather==null and is_zero_approx(map.district_pavement_wetness),"no second client-side weather scheduler; new room dry")
	weather.amounts(float(weather.START))
	var current:float=w.minutes()
	var delta_m:=0.
	if role=="host":
		delta_m=float(weather.START)+float(weather.begins)+20.-current
		mark("qa-weather-offset",delta_m)
	else:
		if not check(await wait_for(func()->bool:return seen("qa-weather-offset"),10.),"same bounded test window selected by host"):return
		delta_m=float(JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("qa-weather-offset"))))
	weather.clock=func()->float:return w.minutes()+delta_m
	if not check(await wait_for(func()->bool:return map.district_rain_amount>.65 and map.district_pavement_wetness>.65,18.),"visible shower reaches actual district material on this client"):return
	var weather_state:float=map.district_pavement_wetness
	check(is_equal_approx(float(map.corridor.road_mat.get_shader_parameter(&"district_pavement_wetness")),weather_state),"real shared road shader reflects present moisture")
	s.handset.toggle();await phys(8)
	var phone:Node3D=s.handset.phone
	if not check(is_instance_valid(phone),"original pocket phone available without new permanent control"):return
	phone.open_app("weather");phone.ui._refresh_live()
	var label:Label=phone.ui.find_child("DistrictDryWeather",true,false)
	check(is_instance_valid(label) and label.text=="Борони сабук","same in-game Tajik forecast says it is raining")
	var m:int=posmod(floori(w.minutes()),1440)
	check(phone.world_time()=="%02d:%02d"%[floori(float(m)/60.),posmod(m,60)],"phone shows actual host district time, not device time")
	s.handset.toggle();await phys(4)
	mark(role+"-rain",[map.district_rain_amount,map.district_pavement_wetness])
	var other:="guest" if role=="host" else "host"
	if not check(await wait_for(func()->bool:return seen(other+"-rain"),18.),"other real player sampled the same shower"):return
	var data:Array=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(other+"-rain")))
	check(absf(float(data[0])-map.district_rain_amount)<.04 and absf(float(data[1])-weather_state)<.04,"both peers agree on actual roof-independent precipitation and road moisture")
	var limit:=Time.get_ticks_msec()+88000
	var next_print:=-1
	while not (map.district_rain_amount<.001 and map.district_pavement_wetness>.3) and Time.get_ticks_msec()<limit:
		if next_print<Time.get_ticks_msec():
			next_print=Time.get_ticks_msec()+5000
			print("ROOM_RAIN_STEP ",role," frame=",Engine.get_physics_frames()," clock=",w.minutes()," continuous=",weather.scaled_age if is_instance_valid(weather) else -9.," span=",weather._span if is_instance_valid(weather) else -1.," range=",Vector2(map.district_rain_amount,map.district_pavement_wetness)," active=",s.active()," fresh=",weather==w.services.weather," focused=",s._app_focused)
		await sleep_real(.12)
	if not check(map.district_rain_amount<.001 and map.district_pavement_wetness>.3,"rain stops naturally before road film dries"):return
	check(not is_instance_valid(weather._drops) or not weather._drops.visible,"rain drawing hidden during road drying; no extra pass")
	mark(role+"-drying",true);await wait_for(func()->bool:return seen(other+"-drying"),12.)
	# Jump only the QA reader into the following verified dry interval.
	weather.clock=func()->float:return w.minutes()+delta_m+float(weather._drying)+40.
	if not check(await wait_for(func()->bool:return map.district_rain_amount==0. and map.district_pavement_wetness==0.,8.),"both real road owners return to exact dry state"):return
	check(s.fleet.cars.size()==4 and game.lan.room_player_count()==2 and not game.lan.voice._capturing,"four car authorities untouched; no microphones or extra sessions")
	mark(role+"-clear",true);await wait_for(func()->bool:return seen(other+"-clear"),10.)
