extends SceneTree
## Godot 4: --headless --path . --script qa/district_start_menu_test.gd
## Use an isolated XDG_DATA_HOME: this test exercises native audio/quality persistence.
const Menu = preload("res://game/yozgand/district_start_menu.gd")
var screen: Control
var results: Array[String] = []
var failures: Array[String] = []
var seen := {"solo": 0, "host": 0, "join": "", "back": 0, "start": 0}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, name_: String) -> void:
	if not ok:
		failures.append(name_)
		push_error(name_)
	else:
		results.append(name_)

func _frame() -> void:
	await process_frame
	await process_frame
	await process_frame

func _tap(key: String) -> void:
	await _frame()
	var button := screen.find_child(key, true, false) as Button
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		_check(false, "missing visible target " + key)
		return
	var pos := button.get_global_rect().get_center()
	var viewport_bounds := screen.get_viewport_rect()
	_check(viewport_bounds.has_point(pos), "tap lies in viewport " + key)
	for down: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = pos
		touch.index = 0
		touch.pressed = down
		Input.parse_input_event(touch)
		Input.flush_buffered_events()
		await _frame()

func _capture(label: String) -> void:
	if DisplayServer.get_name() != "headless" and OS.has_environment("OROM_MENU_EVIDENCE_DIR"):
		await RenderingServer.frame_post_draw
		var file := OS.get_environment("OROM_MENU_EVIDENCE_DIR").path_join(label + ".png")
		_check(root.get_texture().get_image().save_png(file) == OK, "native render " + label)

func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	screen = Menu.new()
	screen.solo_requested.connect(func(): seen.solo += 1)
	screen.host_requested.connect(func(): seen.host += 1)
	screen.join_requested.connect(func(address: String): seen.join = address)
	screen.back_requested.connect(func(): seen.back += 1)
	screen.lobby_start_requested.connect(func(): seen.start += 1)
	root.add_child(screen)
	await _frame()
	for key in ["SoloButton", "FriendButton", "SettingsButton"]:
		var button := screen.find_child(key, true, false) as Button
		_check(is_instance_valid(button) and button.is_visible_in_tree() and button.size.y >= 48, "launch button visible " + key)
	await _capture("01-title")
	await _tap("SoloButton")
	_check(seen.solo == 1, "solo tap emitted once")
	await _tap("SettingsButton")
	if screen.page != "settings":
		_check(false, "settings tap")
		quit(1)
		return
	var original: Dictionary = screen.get_settings()
	await _tap("AudioButton")
	_check(AudioServer.is_bus_mute(0) == (not bool(screen.get_settings().audio_enabled) or float(original.master_volume) <= 0.0), "mute changes real bus")
	await _tap("QualityButton")
	_check(screen.get_settings().quality == (int(original.quality) + 1) % 3, "quality changes")
	screen.set_settings(original)
	await _tap("MenuBack")
	_check(screen.page == "home" and seen.back == 0, "settings back stays offline")
	await _tap("FriendButton")
	if screen.page != "friends":
		_check(false, "friend button opens friend controls")
		quit(1)
		return
	_check(seen.host == 0 and seen.join == "", "friend button does not silently connect")
	await _capture("02-friends")
	var address := screen.find_child("HostAddress", true, false) as LineEdit
	for bad in ["", "999.12.0.3", "8.8.8.8", "example.org", "127.0.0.2", "172.32.0.4"]:
		address.text = bad
		await _tap("JoinButton")
		_check(seen.join == "" and screen.find_child("MenuStatus", true, false).visible, "bad address not submitted " + bad)
	address.text = "192.168.1.24"
	await _tap("JoinButton")
	_check(seen.join == "192.168.1.24", "valid Wi-Fi address emitted")
	_check(not address.editable and screen.find_child("JoinButton", true, false).disabled, "duplicate connection suppressed")
	screen.show_status("Пайваст қатъ шуд.", true)
	_check(address.editable and not screen.find_child("JoinButton", true, false).disabled, "disconnect allows retry")
	await _tap("HostButton")
	_check(seen.host == 1, "host request emitted once")
	screen.show_lobby("192.168.1.24")
	_check(screen.find_child("LobbyAddress", true, false).text == "192.168.1.24", "usable LAN address shown to host")
	await _capture("03-lobby")
	var start_button := screen.find_child("LobbyStartButton", true, false) as Button
	_check(start_button.text == "Ҳозир оғоз кардан" and not start_button.disabled, "host can launch while waiting for late arrivals")
	await _tap("LobbyStartButton")
	_check(seen.start == 1, "empty host lobby can launch by native tap")
	screen.set_lobby_start_available(false)
	await _tap("LobbyStartButton")
	_check(seen.start == 1, "disabled lobby cannot submit launch")
	screen.set_lobby_start_available(true)
	screen.set_lobby_peer_present(true)
	_check(start_button.text == "Якҷоя оғоз кардан", "ready peer changes the launch label")
	await _tap("LobbyStartButton")
	_check(seen.start == 2, "ready lobby launches by native tap")
	await _tap("MenuBack")
	_check(seen.back == 1 and screen.page == "home", "back closes listener")
	root.size = Vector2i(390, 700)
	await _frame()
	await _tap("FriendButton")
	_check(screen.page == "friends", "narrow screen controls reached")
	await _capture("04-narrow-friends")
	print("District launch menu: %d passing; %d failed. %s" % [results.size(), failures.size(), str(failures)])
	quit(0 if failures.is_empty() else 1)
