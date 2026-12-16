extends SceneTree

const Model = preload("res://phone_model.gd")
const Shell = preload("res://phone_shell.tscn")
var _count := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, name: String) -> void:
	_count += 1
	if not condition:
		_failures += 1
		push_error(name)


func _run() -> void:
	_model_cases()
	await _scene_cases()
	if _failures > 0:
		print("LR121_B_FAIL checks=%d failures=%d" % [_count, _failures])
	else:
		print("LR121_B_PASS checks=%d engine=%s" % [_count, Engine.get_version_info().string])
	quit(1 if _failures else 0)


func _model_cases() -> void:
	var home := Model.initial()
	_check(Model.page(home) == "home", "initial home")
	_check(Model.transition(home, "open_folder", "missing") == home, "unknown folder rejected")
	_check(Model.transition(home, "open_app", "gallery") == home, "folder app not in dock")
	_check(Model.transition(home, "set_volume", 99) == home, "no hidden quick shortcut")
	_check(Model.transition(home, "back") == home, "back is no-op from home")
	_check(Model.transition(home, "open_app", ["camera"]) == home, "nonstring app rejected")
	var folder := Model.transition(home, "open_folder", "media")
	_check(Model.page(folder) == "folder" and home.folder == "", "pure folder transition")
	_check(Model.transition(folder, "open_app", "clock") == folder, "cross-folder app rejected")
	var app := Model.transition(folder, "open_app", "gallery")
	_check(Model.page(app) == "app" and app.folder == "media", "app retains folder path")
	var quick := Model.transition(app, "quick")
	_check(Model.page(quick) == "quick" and quick.app == "gallery", "quick keeps invoking app")
	_check(Model.transition(quick, "open_app", "map") == quick, "open denied while quick is active")
	_check(Model.transition(quick, "quick") == quick, "repeat quick is not a new navigation layer")
	for invalid in [null, -1, 101, 1.0, "50", false]:
		_check(Model.transition(quick, "set_volume", invalid) == quick, "strict volume reject %s" % [invalid])
	_check(Model.transition(quick, "set_quiet", 1) == quick, "strict bool flag")
	var chosen := Model.transition(quick, "set_volume", 0)
	chosen = Model.transition(chosen, "set_volume", 100)
	chosen = Model.transition(chosen, "set_quiet", true)
	chosen = Model.transition(chosen, "set_motion", true)
	_check(chosen.volume == 100 and chosen.quiet and chosen.reduce_motion, "all quick preferences applied")
	var app_again := Model.transition(chosen, "back")
	_check(Model.page(app_again) == "app" and app_again.app == "gallery", "quick back restores app")
	var folder_again := Model.transition(app_again, "back")
	_check(Model.page(folder_again) == "folder" and folder_again.folder == "media", "app back restores folder")
	_check(Model.page(Model.transition(folder_again, "back")) == "home", "folder back restores home")
	_check(Model.transition(chosen, "home").volume == 100, "home retains session preferences")
	_check(Model.initial().volume == 50 and not Model.initial().quiet, "fresh session never inherits prefs")
	var data := Model.preferences(chosen)
	var parsed := Model.parse_preferences_fixture(data)
	_check(parsed.ok and parsed.preferences == data, "valid exact schema")
	data.volume = 12
	_check(parsed.preferences.volume == 100 and chosen.volume == 100, "canonical snapshot independence")
	for invalid in [
		null, [], {}, {"version": 1},
		{"version": 2, "volume": 50, "quiet": false, "reduce_motion": false},
		{"version": 1.0, "volume": 50, "quiet": false, "reduce_motion": false},
		{"version": 1, "volume": 100.0, "quiet": false, "reduce_motion": false},
		{"version": 1, "volume": 101, "quiet": false, "reduce_motion": false},
		{"version": 1, "volume": 50, "quiet": 0, "reduce_motion": false},
		{"version": 1, "volume": 50, "quiet": false, "reduce_motion": false, "extra": "mock"},
	]:
		_check(not Model.parse_preferences_fixture(invalid).ok, "strict preferences schema rejects %s" % [invalid])


func _child(shell: Node, node_name: String) -> Node:
	return shell.find_child(node_name, true, false)


func _press(shell: Node, node_name: String) -> void:
	var button := _child(shell, node_name) as Button
	_check(button != null and not button.disabled, "available button: " + node_name)
	if button != null and not button.disabled:
		button.pressed.emit()


func _scene_cases() -> void:
	var shell := Shell.instantiate()
	root.add_child(shell)
	await process_frame
	var heading := _child(shell, "ScreenHeading") as Label
	_check(heading.text == "Асосӣ" and heading.accessibility_name == "Асосӣ", "native Tajik home heading")
	var rendered_font := heading.get_theme_font("font")
	for character in "ҒғӢӣҚқӮӯҲҳҶҷ":
		_check(rendered_font.has_char(character.unicode_at(0)), "selected engine font covers " + character)
	_check(_child(shell, "Dock").get_child_count() == 4, "native dock consists of four applications")
	_check(_child(shell, "Folders").get_child_count() == 2, "native home shows two folders")
	_check(_child(shell, "BackButton").disabled, "home back disabled")
	_check(_child(shell, "QuickButton").custom_minimum_size.y >= 48, "quick button has mobile minimum")
	_press(shell, "Folder_media")
	_check(heading.text == "Расонаҳо" and _child(shell, "App_gallery") != null, "media navigation")
	_press(shell, "App_gallery")
	_check(heading.text == "Галерея", "native gallery placeholder opened")
	_check("дастрас нест" in _child(shell, "MockAppNote").text, "unsupported app state made explicit")
	_press(shell, "QuickButton")
	_check(heading.text == "Танзимоти зуд", "quick covers the app")
	var volume := _child(shell, "VolumeSlider") as HSlider
	var label := _child(shell, "VolumeLabel") as Label
	var amount := _child(shell, "VolumeValue") as Label
	_check(volume.accessibility_name == "Садои намунавӣ", "stable Tajik accessible range name")
	_check(volume.get_node(volume.accessibility_labeled_by_nodes[0]) == label, "native label relation")
	_check(label != amount and amount.text == "50%", "visible amount is independent")
	_check(volume.min_value == 0 and volume.max_value == 100 and volume.step == 1, "native range constraints")
	volume.grab_focus()
	volume.value = 0
	_check(amount.text == "0%", "native value_changed lower bound")
	volume.value = 100
	_check(amount.text == "100%" and label.text == "Садои намунавӣ", "upper bound with stable label")
	_check(root.gui_get_focus_owner() == volume and _child(shell, "VolumeSlider") == volume,
		"setting change keeps same focused control")
	var quiet := _child(shell, "QuietToggle") as CheckButton
	var motion := _child(shell, "MotionToggle") as CheckButton
	quiet.button_pressed = true
	motion.button_pressed = true
	_check(shell.get_preview_snapshot().quiet and shell.get_preview_snapshot().reduce_motion,
		"native check button state reached the model")
	_press(shell, "BackButton")
	_check(heading.text == "Галерея" and root.gui_get_focus_owner() == _child(shell, "QuickButton"),
		"closing quick panel restores invoking toolbar focus")
	_press(shell, "QuickButton")
	volume.value_changed.emit(13.0)
	_check(shell.get_preview_snapshot().volume == 100, "queued signal from detached slider ignored")
	_press(shell, "BackButton")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	_check(heading.text == "Расонаҳо", "Escape dispatch navigates back")
	_check(root.gui_get_focus_owner() == _child(shell, "App_gallery"), "back restores launch focus")
	_press(shell, "BackButton")
	_check(root.gui_get_focus_owner() == _child(shell, "Folder_media"), "folder restores launch focus")
	_press(shell, "App_settings")
	_press(shell, "AppQuickButton")
	_check(_child(shell, "VolumeValue").text == "100%", "preview setting survives navigation")
	_press(shell, "BackButton")
	_check(root.gui_get_focus_owner() == _child(shell, "AppQuickButton"), "app-local quick origin restored")
	var other := Shell.instantiate()
	root.add_child(other)
	await process_frame
	_check(other.get_preview_snapshot().volume == 50 and not other.get_preview_snapshot().quiet,
		"second scene does not read first scene state")
	other.queue_free()
	shell.queue_free()
	await process_frame
