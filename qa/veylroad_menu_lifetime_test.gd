extends SceneTree
## Bounded native lifecycle regression. Tiny in-memory colored textures are
## test-only sentinels for slideshow state; they are never exported as pictures.
const Menu = preload("res://game/yozgand/district_start_menu.gd")
var screen: Control
var checks := 0
var failures: Array[String] = []
func _initialize() -> void:
	run.call_deferred()
func ck(value: bool, name_: String) -> void:
	if value: checks += 1
	else:
		failures.append(name_)
		push_error(name_)
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1560,720)
	screen = Menu.new()
	root.add_child(screen)
	await frames(3)
	screen._music_focused = true
	var audio := is_instance_valid(screen._menu_music)
	if audio:
		var stream: AudioStream = screen._menu_music.stream
		ck(stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop,"native OGG continuous loop flag")
		ck(stream.get_length()>0,"native imported duration")
		screen.set_settings({"audio_enabled":true,"master_volume":1.0})
		ck(screen._menu_music.playing,"native menu music playing")
		screen.show_friends()
		ck(screen._menu_music.playing and screen._menu_music.stream == stream,"friends doesn't replace or stop current stream")
		screen.show_loading()
		ck(screen._menu_music.playing and screen._menu_music.stream == stream,"loading doesn't interrupt stream")
		screen.show_home()
		ck(screen._menu_music.playing,"return from loading remains on same playback")
		screen.hide()
		ck(not screen._menu_music.playing,"actual visibility release stops menu audio")
		screen.show_home()
		ck(screen._menu_music.playing,"new menu visit starts one playback")
		screen.show_loading()
		await create_timer(.55).timeout
		var before:float = screen._menu_music.volume_db
		var started := Time.get_ticks_msec()
		await screen.fade_menu_music_for_world()
		ck(Time.get_ticks_msec()-started >= 300 and screen._menu_music.volume_db < before-20.,"native readiness fade gradually attenuates the actual authorized stream")
		ck(not screen._menu_music.playing,"world handoff stops the actual track before input release")
		screen.hide()
		screen.show_home()
		ck(screen._menu_music.playing and screen._menu_music.stream == stream,"fresh title visit restores one looping stream after handoff")
	else:
		print("PRIVATE_AUDIO_NOT_SUPPLIED")
	if screen._native_slides.size() < 2:
		screen._native_slides.clear()
		screen._slide_names.clear()
		for i in range(4):
			var im := Image.create(4,4,false,Image.FORMAT_RGB8)
			im.fill(Color(float(i)/4.0,0.25,0.72))
			screen._native_slides.append(ImageTexture.create_from_image(im))
			screen._slide_names.append("TEST SENTINEL "+str(i))
		if not is_instance_valid(screen._slide_back):screen._slide_back = screen._art_layer("TestOnlyCurrent")
		if not is_instance_valid(screen._slide_caption):
			screen._slide_caption = Label.new()
			screen.add_child(screen._slide_caption)
	screen._shuffle_slide_order()
	screen._slide_index = screen._slide_order[0]
	screen._slide_time = 0.0
	screen._slide_fade = -1.0
	screen._slide_back.texture = screen._native_slides[screen._slide_index]
	screen._slide_back.modulate = Color.WHITE
	var start_count := screen.get_child_count()
	var all_continued := true
	var bag_seen: Dictionary = {screen._slide_index:true}
	# 4,800 complete four-second intervals correspond to 5 h 20 min of
	# menu time. This is a deterministic state-duration simulation, not a
	# claim that the app was physically left open for ten hours.
	for i in range(4800):
		var former: int = screen._slide_index
		screen._process(2.75)
		if screen._slide_fade >= 0.0 or screen._slide_index != former:all_continued=false
		screen._process(.25)
		if screen._slide_fade != 0.0:all_continued=false
		var expected: int = screen._pending_slide_index
		if former == expected: all_continued=false
		if bag_seen.size() == screen._native_slides.size(): bag_seen.clear()
		if bag_seen.has(expected): all_continued=false
		bag_seen[expected]=true
		screen._process(.25)
		if screen._slide_back.texture != screen._native_slides[former] or not is_equal_approx(screen._slide_back.modulate.r,.5) or screen._slide_back.modulate.a!=1.:all_continued=false
		screen._process(.25)
		if screen._slide_index != expected or screen._slide_back.texture != screen._native_slides[expected] or screen._slide_back.modulate!=Color.BLACK:all_continued=false
		screen._process(.25)
		if screen._slide_back.texture != screen._native_slides[expected] or not is_equal_approx(screen._slide_back.modulate.r,.5) or screen._slide_back.modulate.a!=1.:all_continued=false
		screen._process(.25)
		if screen._slide_index != expected or screen._slide_back.texture != screen._native_slides[expected] or screen._slide_back.modulate != Color.WHITE:
			all_continued=false
	ck(all_continued,"4800 native slideshow transition intervals wrap forever")
	ck(screen.get_child_count()==start_count and screen.find_child("CinematicArtworkNext",true,false)==null,"single artwork layer remains stable over simulated hours")
	screen.show_loading()
	var previous: int = screen._slide_index
	screen._process(4.9)
	var next: int = screen._pending_slide_index
	screen._process(1.05)
	ck(screen._slide_index == next and next != previous,"loading continues slideshow")
	if audio: ck(screen._menu_music.playing,"slideshow intervals never stop user loop")
	ck(screen._showcase == null,"title no longer creates a live showroom")
	var showcase: Control = preload("res://game/yozgand/menu_showcase.gd").new()
	root.add_child(showcase)
	ck(not showcase.has_live_model(),"isolated legacy showroom unit starts unloaded")
	var car_path: String = showcase.CAR_PATH
	var has_model := ResourceLoader.exists(car_path,"PackedScene")
	if has_model:
		var packed := load(car_path) as PackedScene
		for i in range(4):
			showcase._active = true
			showcase._make_view(packed)
			ck(showcase.has_live_model(),"actual authored model native node structure "+str(i))
			if showcase.has_live_model():
				ck(showcase._viewport.own_world_3d and showcase._viewport.size == showcase.VIEW_SIZE,"isolated fixed-size viewport")
				ck(showcase._viewport.find_children("*","MeshInstance3D",true,false).size() > 10,"detailed actual imported car mesh nodes")
				var pre: int = showcase._updates
				for j in range(120):showcase._process(1.0/120.0)
				ck(showcase._updates-pre <= 13,"visible preview bounded to about 12 updates per simulated second")
			showcase.set_active(false,true)
			await frames(2)
			ck(not showcase.has_live_model() and showcase.find_children("*","SubViewport",true,false).is_empty(),"game/loading releases studio render nodes")
	else:
		print("AUTHORED_CAR_IMPORT_NOT_SUPPLIED")
	showcase.queue_free()
	print("VEYLROAD_LIFETIME ",checks," passed, ",failures.size()," failed; 4800 transitions; audio imported=",audio,"; real model imported=",has_model)
	screen.hide()
	await frames(4)
	await create_timer(0.15).timeout
	screen.queue_free()
	await frames(4)
	quit(0 if failures.is_empty() else 1)
