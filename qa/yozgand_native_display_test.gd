extends "res://qa/yozgand_cold_start_test.gd"
## Exercises actual menu and World3D, native viewport sizing and phone/map
## contract in a fresh headless local input journey, not Android GPU timing.

func native_size(label: String, expected_samples: Viewport.MSAA) -> bool:
	var s: CanvasLayer = game.session
	var v: SubViewport = s.viewport
	var window: Vector2i = root.size
	var logical: Vector2i = s.layer_ui.size.round()
	var container := v.get_parent() as SubViewportContainer
	print("NATIVE_DISPLAY ", label, " physical=", window, " actual=", v.size,
		" scale=", v.scaling_3d_scale, " logical=", logical, " msaa=", v.msaa_3d)
	return check(v.size==window and is_equal_approx(v.scaling_3d_scale,1.0)
		and is_equal_approx(root.scaling_3d_scale,1.0) and v.msaa_3d==expected_samples
		and v.size_2d_override==logical and v.size_2d_override_stretch
		and Vector2(v.size).distance_to(container.size)<.1
		and (container.size*container.scale).distance_to(Vector2(logical))<1.5
		and container.visible and not is_instance_valid(s._native_surface_notice), label)

func check_contacts(s: CanvasLayer, label: String) -> void:
	await physics_frame
	var actor: CharacterBody3D = s.visitor
	var from := actor.global_position+Vector3.UP*2.
	var query := PhysicsRayQueryParameters3D.create(from,from-Vector3.UP*4.,1,[actor.get_rid()])
	var floor_hit: Dictionary = s.world.get_world_3d().direct_space_state.intersect_ray(query)
	check(actor.is_on_floor() and not floor_hit.is_empty(), label)

func touch_hud(s: CanvasLayer, action: StringName, finger: int) -> void:
	var controls: Control = s.visit_controls
	var p: Vector2 = controls.action_centers()[action] / Vector2(s.viewport.size_2d_override) * Vector2(root.size)
	# Input.parse_input_event consumes physical surface coordinates; no direct
	# calls to the camera toggle or the phone button's action signal.
	input_at(p,true,finger)
	await frames(2)
	input_at(p,false,finger)
	await frames(2)

func native_input_touch(s: CanvasLayer) -> bool:
	var before: bool = s.visitor.first_person
	await touch_hud(s,&"camera",3)
	return s.visitor.first_person!=before

func local_input(session: CanvasLayer) -> bool:
	var actor: CharacterBody3D = session.visitor
	if not await wait_for(func() -> bool: return actor.is_on_floor(), 12.): return false
	var start := actor.global_position
	for pressed: bool in [true,false]:
		var key := InputEventKey.new()
		key.physical_keycode=KEY_W
		key.keycode=KEY_W
		key.pressed=pressed
		session.viewport.push_input(key,true)
		for _i: int in (60 if pressed else 4): await physics_frame
	return actor.global_position.distance_to(start)>.22

func run() -> void:
	safe_profile="--android-safe-profile" in OS.get_cmdline_user_args()
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	check(int(game.quality)==(1 if safe_profile else 2), "normal title defaults profile quality")
	if not await enter_solo(): quit(2); return
	var s: CanvasLayer = game.session
	var v: SubViewport = s.viewport
	var expected: Viewport.MSAA = Viewport.MSAA_DISABLED if safe_profile else Viewport.MSAA_4X
	native_size("fresh Solo is display-native",expected)
	for pixels: Vector2i in [Vector2i(2340,1080),Vector2i(1280,960),Vector2i(1080,2340)]:
		root.size=pixels
		await frames(6)
		native_size("resize/orientation retains exact pixels, logical HUD and bounded samples",expected)
	root.size=Vector2i(2340,1080)
	await frames(6)
	await check_contacts(s, "real grounded support unchanged by repeated window rotations")
	check(await native_input_touch(s),"physical touch at Android-shaped window switches stock camera")
	check(s.handset.phone==null, "ordinary gameplay still creates no phone viewport")
	await touch_hud(s,&"phone",4)
	if not check(await wait_for(func() -> bool: return is_instance_valid(s.handset.phone) and s.handset.is_out(),12.),
		"physical HUD touch takes out actual lazily mounted phone"):
		quit(2)
		return
	var phone: Node = s.handset.phone
	phone.open_app("camera")
	check(phone.camera_viewport.size==Vector2i(360,640) and not phone.camera_viewport.disable_3d
		and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS
		and phone.camera_viewport.world_3d==v.world_3d, "separate active phone photograph viewport unchanged")
	var map: Control = s.district_map
	map.open_map()
	root.size=Vector2i(2160,1080)
	await frames(6)
	native_size("exact active-window resolution while the map covers 3D",expected)
	check(map.large and v.disable_3d and not phone.camera_viewport.disable_3d,
		"full map retires hidden world drawing only, even during a resize")
	s.handle_system_back()
	check(not map.large and not v.disable_3d, "Back restores world after map-window resize")
	var container := v.get_parent() as SubViewportContainer
	var supported_limit: int = s._native_surface_limit
	var last_target := v.size
	s._native_surface_limit=256 # test unsupported physical display limit without allocating it
	s._fit_native_surface(container)
	check(not container.visible and s._native_surface_notice.visible and v.size==last_target,
		"unsupported surface displays warning and never renders hidden smaller pixels")
	s._native_surface_limit=supported_limit
	s._fit_native_surface(container)
	check(container.visible and not s._native_surface_notice.visible and v.size==root.size
		and is_equal_approx(v.scaling_3d_scale,1.0), "resizing back restores actual pixels without restarting")
	check(not s._native_surface_supported(Vector2i(131072,131072))
		and s._native_surface_samples(2_592_000)==Viewport.MSAA_4X
		and s._native_surface_samples(3_686_400)==Viewport.MSAA_2X
		and s._native_surface_samples(3_686_401)==Viewport.MSAA_DISABLED,
		"native dimension refusal and AA safety limits independent of resolution")
	if safe_profile:
		var guard: RefCounted=s._frame_guard
		guard._set_level(2)
		check(v.size==root.size and is_equal_approx(v.scaling_3d_scale,1.)
			and v.mesh_lod_threshold>1., "maximum overload guard adapts LOD not pixel dimensions")
		guard._set_level(0)
	root.size=Vector2i(1280,720)
	await frames(6)
	if not await close_world("native Solo"): quit(2); return
	if "--solo-only" in OS.get_cmdline_user_args():
		print("NATIVE_DISPLAY_RESULT ",checks-failures,"/",checks," android_safe=",safe_profile," physical_mobile=false")
		quit(0 if failures==0 else 1)
		return
	if safe_profile:
		check(await tap("SettingsButton") and await tap("QualityButton") and await tap("QualityButton")
			and game.quality==3, "stock Android menu opts into Ultra")
		# On short windows the settings footer can be below the visible scroll
		# region. Use the actual Android Back notification, not an offscreen tap.
		game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await frames(5)
		if not check(game.menu.page=="home", "native system Back returns settings to title"):
			quit(2)
			return
	game.lan.bind_address="127.0.0.1"
	game.lan.session_port=27889
	if not await enter_host("native resolution Host",false): quit(2); return
	expected=Viewport.MSAA_4X
	native_size("real Host uses display-native 3D, independent of network role",expected)
	if safe_profile:
		s=game.session
		v=s.viewport
		root.size=Vector2i(2560,1440)
		await frames(5)
		native_size("Ultra QHD retains all pixels and reduces only multisamples",Viewport.MSAA_2X)
		root.size=Vector2i(3200,1800)
		await frames(5)
		native_size("Ultra overload window retains all pixels and disables MSAA",Viewport.MSAA_DISABLED)
		root.size=Vector2i(1280,720)
		await frames(5)
		native_size("Ultra returning to smaller window restores allowed samples",Viewport.MSAA_4X)
	await close_world("native Host")
	print("NATIVE_DISPLAY_RESULT ", checks-failures,"/",checks, " android_safe=",safe_profile," physical_mobile=false")
	quit(0 if failures==0 else 1)
