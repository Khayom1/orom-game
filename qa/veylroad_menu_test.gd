extends SceneTree
## Native UI QA for the new branding, responsive controls, genuine stage updates and slide state.
## Run with isolated user data; all events remain in the local test menu, never actual network.
const Menu = preload("res://game/yozgand/district_start_menu.gd")
var screen: Control
var passed := 0
var failed: Array[String] = []
var requested := 0
var continued := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if value: passed += 1
	else:
		failed.append(message)
		push_error(message)

func frames() -> void:
	await process_frame
	await process_frame

func tap(key: String) -> void:
	var b := screen.find_child(key, true, false) as Button
	check(is_instance_valid(b), "exists "+key)
	if b == null: return
	var at := b.get_global_rect().get_center()
	check(screen.get_viewport_rect().has_point(at), "in viewport "+key)
	check(b.size.y >= 48.0, "touch height "+key)
	for down in [true,false]:
		var evt := InputEventScreenTouch.new()
		evt.position = at
		evt.pressed = down
		evt.index = 0
		Input.parse_input_event(evt)
		Input.flush_buffered_events()
		await frames()

func capture(key: String) -> void:
	if DisplayServer.get_name() != "headless" and OS.has_environment("VEYLROAD_MENU_CAPTURE"):
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("VEYLROAD_MENU_CAPTURE").path_join(key+".png")
		check(root.get_texture().get_image().save_png(path) == OK,"native menu image "+key)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1560,720)
	screen = Menu.new()
	screen.solo_requested.connect(func(): requested += 1)
	screen.continue_requested.connect(func(): continued += 1)
	root.add_child(screen)
	await frames()
	check((screen.find_child("VisibleGameTitle", true, false) as Label).text == "VEYLROAD", "native display title")
	check(str(ProjectSettings.get_setting("application/config/name")) == "ОРОМ", "legacy save/application identity unchanged")
	check(screen.solo_start == &"panj", "Panj default")
	check(screen._showcase == null, "no live 3D showroom over art")
	check(screen._native_slides.size() == 10, "ten dedicated cinematic artwork textures")
	for tex: Texture2D in screen._native_slides:
		check(tex.resource_path.begins_with("res://assets/ui/cinema_art_") and tex.get_width() >= 1500, "original cinematic asset, not gameplay")
	check(screen._slide_caption.text.begins_with("Арт"), "art caption distinguishes promotional imagery")
	await capture("01-home")
	await tap("SpawnYozgand")
	check(screen.solo_start == &"yozgand", "Yozgand chosen by touch")
	await tap("SpawnPanj")
	check(screen.solo_start == &"panj", "Panj chosen by touch")
	await tap("SettingsButton")
	check(screen.page == "settings", "settings screen")
	await tap("MenuBack")
	await tap("FriendButton")
	check(screen.page == "friends" and requested == 0, "friends only opens options")
	await capture("02-friends")
	await tap("MenuBack")
	screen.show_loading()
	await frames()
	check(screen.page == "loading", "loading screen")
	for key in ["SoloButton","FriendButton","SettingsButton","SpawnPanj","SpawnYozgand","LobbyStartButton"]:
		check(screen.find_child(key,true,false) == null, "not clickable during loading "+key)
	screen.set_loading_stage("spawn_area","Сохтани хонаҳо")
	check(screen.loading_phase == "spawn_area", "actual reported spawn stage")
	check((screen.find_child("ActualLoadingPhase",true,false) as Label).text == "Марҳила 3 аз 5", "honest named phase, no timer percent")
	screen.set_loading_stage("spawn_view","Омодасозии тасвир")
	check((screen.find_child("ActualLoadingPhase",true,false) as Label).text == "Марҳила 5 аз 5", "real presentation gate")
	check((screen.find_child("MenuStatus",true,false) as Label).text == "Омодасозии тасвир","actual stage caption")
	await capture("03-loading-native-stage-qa")
	check(screen.find_child("CinematicArtworkCurrent",true,false) != null and screen._slide_caption.text.begins_with("Арт"), "loading uses explicitly labeled original artwork")
	var n: int = screen._native_slides.size()
	if n >= 2:
		var before: int = screen._slide_index
		screen._music_focused = true
		screen._slide_fade = -1.0
		screen._slide_time = 8.0
		screen._process(0.1)
		check(screen._slide_fade == 0.0, "start single-image dip to black")
		var next: int = screen._pending_slide_index
		check(next != before, "shuffle never immediately repeats")
		check(screen.find_child("CinematicArtworkNext",true,false)==null,"no second artwork layer")
		screen._process(.2625)
		check(screen._slide_back.texture==screen._native_slides[before] and is_equal_approx(screen._slide_back.modulate.r,.5) and screen._slide_back.modulate.a==1.,"only outgoing illustration darkens")
		screen._process(.2625)
		check(screen._slide_index == next and screen._slide_back.texture==screen._native_slides[next] and screen._slide_back.modulate==Color.BLACK,"source changes at black midpoint")
		check(screen._slide_caption.text.ends_with(screen._slide_names[next]),"caption changes with one source")
		screen._process(.2625)
		check(screen._slide_back.texture==screen._native_slides[next] and is_equal_approx(screen._slide_back.modulate.r,.5) and screen._slide_back.modulate.a==1.,"only incoming illustration brightens")
		screen._process(.2625)
		check(screen._slide_index == next and screen._slide_back.modulate==Color.WHITE,"next actual source image at full brightness")
	elif n == 0:
		check(screen.find_child("CinematicArtworkCurrent",true,false)==null,"honest no-image fallback")
	else:
		check(screen.find_child("CinematicArtworkCurrent",true,false)!=null,"one verified still only")
	screen.show_home()
	await frames()
	await tap("SoloButton")
	check(requested==1,"one native Solo activation")
	root.size = Vector2i(390,700)
	await frames()
	check((screen.find_child("CompactGameTitle", true, false) as Label).is_visible_in_tree(),"compact title")
	await tap("FriendButton")
	check(screen.page=="friends","narrow phone navigation")
	screen.show_home()
	root.size = Vector2i(1560,720)
	await frames()
	screen.set_continue_available(true)
	await frames()
	check(screen.find_child("ContinueButton",true,false)!=null and screen.find_child("SpawnPanj",true,false)==null,"valid save home has Continue and no inline start destination")
	var resume := screen.find_child("ContinueButton",true,false) as Button
	var fresh := screen.find_child("NewGameButton",true,false) as Button
	check(resume.text == "Идома" and fresh.text == "Оғози нав", "clear Tajik Continue/New Game labels")
	check(resume.icon != null and fresh.icon != null and resume.icon != fresh.icon, "distinct loaded play and plus-in-circle icons")
	check(resume.icon.resource_path.ends_with("menu_play.svg") and fresh.icon.resource_path.ends_with("menu_new.svg"), "standard play versus add-new visual semantics")
	await tap("ContinueButton")
	check(continued==1 and requested==1,"Continue signal separate from New")
	await tap("NewGameButton")
	check(screen.page=="new_game","New opens explicit destinations")
	await tap("SpawnYozgand")
	await tap("SoloButton")
	check(screen.page=="confirm_new" and requested==1,"new game confirmation before any owner signal")
	await tap("MenuBack")
	check(screen.page=="new_game" and requested==1,"cancel preserves old save contract")
	await tap("SoloButton")
	await tap("ConfirmNewGame")
	check(requested==2 and screen.solo_start==&"yozgand","confirmed New gets selected new destination")
	screen.set_continue_available(false)
	screen.show_home()
	check(screen.find_child("ContinueButton",true,false)==null,"invalid save hides Continue")
	for dims:Vector2i in [Vector2i(1560,720),Vector2i(1280,720),Vector2i(960,480),Vector2i(390,700)]:
		root.size=dims;screen.show_home();await frames()
		for exists:bool in [false,true]:
			screen.set_continue_available(exists);await frames()
			var keys:=["ContinueButton","NewGameButton","FriendButton","SettingsButton"] if exists else ["SpawnPanj","SpawnYozgand","SoloButton","FriendButton","SettingsButton"]
			var rects:Array[Rect2]=[]
			var bounds:=screen.get_viewport_rect()
			for key:String in keys:
				var control:=screen.find_child(key,true,false) as Button
				if control==null:check(false,str(dims)+" missing "+key);continue
				# Scroll the actual home panel to each row when the screen is short.
				screen._scroller.ensure_control_visible(control);await frames()
				var box:=control.get_global_rect()
				check(bounds.encloses(box) and box.size.y>=48.,str(dims)+" full touch bounds "+key)
			screen._scroller.scroll_vertical=0;await frames()
			for key:String in keys:
				var control:=screen.find_child(key,true,false) as Button
				if control!=null:rects.append(control.get_global_rect())
			for i in rects.size():
				for j in range(i+1,rects.size()):
					check(not rects[i].intersects(rects[j]),str(dims)+" non-overlapping action rows")
	screen.set_continue_available(false)


	screen.queue_free();await frames()
	print("VEYLROAD native UI: %d passed; %d failed. Original cinematic slides loaded: %d." % [passed, failed.size(), n])
	quit(0 if failed.is_empty() else 1)
