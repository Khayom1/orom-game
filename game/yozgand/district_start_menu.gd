extends Control
## Offline district title screen. Only the owner creates peers or loads the world.
signal solo_requested
signal friends_requested
signal code_host_requested
signal code_join_requested(code:String)
signal host_requested
signal join_requested(address: String)
signal back_requested
signal lobby_start_requested
signal settings_changed(values: Dictionary)

const INK := Color("#f1eee4")
const SOFT := Color("#b6cbbf")
const GOLD := Color("#edd199")
const TEAL := Color("#223e38")
const CONFIG := "user://district-start.cfg"
const RoomProtocol=preload("res://game/yozgand/district_room_protocol.gd")

var page := "home"
# Each new installation starts at Panj; changing this selects a new Solo start, not a teleport.
var solo_start := &"panj"
var last_perf_sample := ""
var mobile_startup_profile := false
var recovering_startup := false
var _values := {"audio_enabled": true, "master_volume": 1.0, "quality": 2, "solo_handbrake": false}
var _card: PanelContainer
var _hero: VBoxContainer
var _body: VBoxContainer
var _scroller: ScrollContainer
var _status: Label
var _address: LineEdit
var _host: Button
var _join: Button
var _start: Button
var _last_ip := ""
var _busy := false
var _volume_dirty := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	if mobile_startup_profile:_values.quality=1
	var saved := ConfigFile.new()
	if saved.load(CONFIG) == OK:
		var persisted_quality: int = int(saved.get_value("menu", "quality", 1 if mobile_startup_profile else 2))
		# The prior Android build could write desktop High without an explicit
		# graphics choice. Migrate only that legacy Android graphics value.
		var version := int(saved.get_value("menu", "mobile_quality_version", 0))
		# Ultra did not exist in v1. An invalid/old file must not opt in.
		if mobile_startup_profile and (persisted_quality < 0 or persisted_quality > 3 or (persisted_quality == 3 and version < 2)):
			persisted_quality = 1
		if mobile_startup_profile and version < 1:
			persisted_quality = mini(persisted_quality, 1)
		set_settings({
			"audio_enabled": saved.get_value("menu", "audio_enabled", true),
			"master_volume": saved.get_value("menu", "master_volume", 1.0),
			"quality": persisted_quality,
			"solo_handbrake": saved.get_value("menu", "solo_handbrake", false),
		})
	# A cancelled/killed cold start does not imply unsupported graphics.
	# Keep the saved profile; the existing Settings screen remains available.
	_hero = VBoxContainer.new()
	_hero.mouse_filter = MOUSE_FILTER_IGNORE
	_hero.add_theme_constant_override("separation", 1)
	add_child(_hero)
	_label(_hero, "ОРОМ", 82, INK)
	_label(_hero, "Панҷ  ·  Ёзғанд", 22, SOFT)
	_card = PanelContainer.new()
	_card.name = "MenuCard"
	_card.add_theme_stylebox_override("panel", _style(Color("#152a27"), Color("#577062"), 20))
	add_child(_card)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	_card.add_child(pad)
	_scroller = ScrollContainer.new()
	_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroller.follow_focus = true
	pad.add_child(_scroller)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_body.add_theme_constant_override("separation", 10)
	_scroller.add_child(_body)
	show_home()
	_fit()
	_apply_audio()
	settings_changed.emit(get_settings())

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and _volume_dirty:
		_save()
	if what == NOTIFICATION_RESIZED and is_instance_valid(_card):
		_fit()

func _fit() -> void:
	var wide := size.x >= 860.0
	_hero.visible = wide
	var edge := minf(42.0, size.x * 0.045)
	var frame_w := minf(494.0, (size.x * 0.48 if wide else size.x - 2.0 * edge))
	var left := size.x - edge - frame_w if wide else (size.x - frame_w) * 0.5
	var page_height := 418.0
	match page:
		"friends": page_height = 590.0 if wide else 650.0
		"settings": page_height = 440.0
		"code", "code_lobby": page_height = 540.0
		"lobby": page_height = 510.0 if wide else 550.0
	var frame_h := minf(page_height, maxf(100.0, size.y - 2.0 * minf(edge, size.y * 0.04)))
	_card.position = Vector2(left, (size.y - frame_h) * 0.5)
	_card.size = Vector2(frame_w, frame_h)
	_hero.position = Vector2(edge * 1.55, size.y * 0.32)
	queue_redraw()

func _draw() -> void:
	# A vector landscape, not a splash texture; drawn only on resize/repaint.
	draw_rect(Rect2(Vector2.ZERO, size), Color("#183532"))
	var sun := Vector2(size.x * 0.20, size.y * 0.235)
	draw_circle(sun, minf(size.x, size.y) * 0.065, Color("#c6ad79"))
	_ridge([0.56, 0.43, 0.50, 0.34, 0.48, 0.38, 0.53, 0.42, 0.50], Color("#36564b"))
	_ridge([0.65, 0.56, 0.62, 0.52, 0.61, 0.47, 0.55, 0.52, 0.61], Color("#2b473e"))
	_ridge([0.73, 0.68, 0.77, 0.70, 0.65, 0.72, 0.66, 0.74, 0.66], Color("#1f3934"))
	var road := PackedVector2Array()
	for point in [Vector2(0.02,1.0),Vector2(0.19,0.88),Vector2(0.24,0.85),Vector2(0.18,0.82),Vector2(0.20,0.81),Vector2(0.30,0.775)]:
		road.append(point * size)
	draw_polyline(road, Color("#80907b"), 2.0, true)

func _ridge(levels: Array, tint: Color) -> void:
	var points := PackedVector2Array()
	for i in levels.size():
		points.append(Vector2(size.x * i / float(levels.size() - 1), size.y * float(levels[i])))
	points.append(Vector2(size.x, size.y))
	points.append(Vector2(0.0, size.y))
	draw_colored_polygon(points, tint)

func _style(fill: Color, outline: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = outline
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	return box

func _label(parent: Control, caption: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if parent == _body else TextServer.AUTOWRAP_OFF
	parent.add_child(label)
	return label

func _button(key: String, caption: String, action: Callable, primary := false, row:Container=null) -> Button:
	var button := Button.new()
	button.name = key
	button.text = caption
	button.custom_minimum_size.y = 55
	button.add_theme_font_size_override("font_size", 19)
	var bg := GOLD if primary else TEAL
	var fg := Color("#182b23") if primary else INK
	for state in ["normal", "hover", "pressed"]:
		var fill := bg if state == "normal" else (bg.lightened(0.10) if state == "hover" else bg.darkened(0.11))
		button.add_theme_stylebox_override(state, _style(fill, fill.lightened(0.18), 10))
		var color_key := "font_color" if state == "normal" else "font_" + str(state) + "_color"
		button.add_theme_color_override(color_key, fg)
	button.add_theme_color_override("font_focus_color", fg)
	button.add_theme_stylebox_override("disabled", _style(Color("#243531"), Color("#394a42"), 10))
	button.add_theme_color_override("font_disabled_color", Color("#9caaa0"))
	var focus := _style(Color.TRANSPARENT, Color("#f1ebd4"), 10)
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	if action.is_valid():button.pressed.connect(action, CONNECT_DEFERRED) # Finish dispatch before replacing focused controls.
	(row if row != null else _body).add_child(button)
	return button

func _begin(next: String, title: String) -> void:
	if page=="friends" and is_instance_valid(_address):
		_last_ip = _address.text
	page = next
	_busy = false
	_address = null
	_host = null
	_join = null
	_start = null
	_status = null
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_scroller.scroll_vertical = 0
	_fit()
	_label(_body, title, 30, INK)
	show()

func _feedback() -> void:
	_status = _label(_body, "", 17, SOFT)
	_status.name = "MenuStatus"
	_status.hide()

func show_home() -> void:
	_begin("home", "Оғози бозӣ")
	_label(_body,"Ҷойи оғози бозии танҳо",17,SOFT)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	_body.add_child(row)
	var group:=ButtonGroup.new()
	for choice:StringName in [&"panj",&"yozgand"]:
		var panj:=choice==&"panj"
		var b:=_button("SpawnPanj" if panj else "SpawnYozgand","Панҷ" if panj else "Ёзғанд",Callable(),false,row)
		b.toggle_mode=true
		b.button_group=group
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed",_style(GOLD,GOLD.lightened(.12),10))
		b.add_theme_stylebox_override("hover_pressed",_style(GOLD,GOLD.lightened(.12),10))
		b.add_theme_color_override("font_pressed_color",Color("#182b23"))
		b.add_theme_color_override("font_hover_pressed_color",Color("#182b23"))
		b.set_pressed_no_signal(choice==solo_start)
		b.toggled.connect(func(on:bool):if on:solo_start=choice)
	_button("SoloButton", "Танҳо бозӣ кардан", func(): solo_requested.emit(), true)
	_button("FriendButton", "Бо дӯст бозӣ кардан", _friend_pressed)
	_button("SettingsButton", "Танзимот", _show_settings)
	_feedback()

func show_loading() -> void:
	_begin("loading", "Бозӣ кушода мешавад")
	_feedback()
	show_status("Омодасозии бозӣ…")

func _friend_pressed() -> void:
	show_friends()
	friends_requested.emit()

func show_friends() -> void:
	_begin("friends", "Бо дӯст бозӣ кардан")
	_label(_body, "Ҳар ду дастгоҳро ба як Wi-Fi пайваст кунед. Интернет лозим нест.", 18, SOFT)
	_host = _button("HostButton", "Барои дӯст бозӣ сохтан", _host_pressed, true)
	_label(_body, "Ё IP-и дӯстро ворид кунед:", 17, SOFT)
	_address = LineEdit.new()
	_address.name = "HostAddress"
	_address.placeholder_text = "192.168.1.24"
	_address.text = _last_ip
	_address.max_length = 15
	_address.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT # Some numeric IMEs omit the dots in IPv4.
	_address.custom_minimum_size.y = 54
	_address.add_theme_font_size_override("font_size", 21)
	_address.add_theme_stylebox_override("normal", _style(Color("#0d201f"), Color("#75887b"), 8))
	_address.text_submitted.connect(func(_text: String): _join_pressed())
	_body.add_child(_address)
	_join = _button("JoinButton", "Ба бозии дӯст пайвастан", _join_pressed)
	if RoomProtocol.valid_wss_endpoint(RoomProtocol.signaling_endpoint()):
		_button("CodeFriendButton","Бо рамз аз интернет",show_code_room)
	_feedback()
	_button("MenuBack", "Бозгашт", _back)

func show_code_room()->void:
	_begin("code","Бо дӯст аз интернет")
	var endpoint:=RoomProtocol.signaling_endpoint()
	if RoomProtocol.valid_wss_endpoint(endpoint):
		_label(_body,"Бо рамзи хусусӣ пайваст шавед. Рамзро танҳо ба дӯстатон диҳед. VPN ё барномаи дигар лозим нест.",17,SOFT)
	else:
		_label(_body,"Пайвастшавӣ аз интернет дар ин версия ҳанӯз фаъол нест. Бозии Wi‑Fi ҳамон тавр кор мекунад.",17,SOFT)
	_host=_button("CodeHostButton","Ҳуҷра сохтан",func():
		if not _busy:
			set_connecting(true)
			show_status("Ҳуҷра сохта мешавад…")
			code_host_requested.emit(),true)
	_address=LineEdit.new()
	_address.name="CodeJoinField"
	_address.placeholder_text="Рамзи пурраи OR2-…-ро гузор"
	_address.max_length=RoomProtocol.INVITE_LENGTH
	_address.secret=true
	_address.custom_minimum_size.y=51
	_address.text_submitted.connect(func(_value:String):_join_code_pressed())
	_body.add_child(_address)
	_join=_button("CodeJoinButton","Бо рамз пайвастан",_join_code_pressed)
	_button("CodePasteInvite","Гузоштани рамз",func():
		if not _busy and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			var code:=RoomProtocol.canonical_invite(DisplayServer.clipboard_get())
			if not code.is_empty():_address.text=code)
	_feedback()
	_button("MenuBack","Бозгашт",_back)
	if endpoint.is_empty():
		_host.disabled=true
		_join.disabled=true

func _join_code_pressed()->void:
	if _busy or not is_instance_valid(_address) or RoomProtocol.signaling_endpoint().is_empty():return
	var code:=RoomProtocol.canonical_invite(_address.text)
	if code.is_empty():
		show_status("Рамзи пурраи OR2-…-ро аз мизбон гир.",true)
		return
	_address.release_focus()
	set_connecting(true)
	show_status("Ҳуҷра ҷустуҷӯ мешавад…")
	code_join_requested.emit(code)

func show_code_lobby(code:String,capacity:int=1)->void:
	_begin("code_lobby","Ҳуҷраи рамздор")
	_label(_body,"Рамзро танҳо ба дӯстонат фирист. То %d меҳмон."%clampi(capacity,1,2),18,SOFT)
	var field:=LineEdit.new()
	field.name="CodeLobbyInvite";field.text=code;field.editable=false
	field.custom_minimum_size.y=51
	_body.add_child(field)
	_start=_button("LobbyStartButton","Ҳозир оғоз кардан",func():lobby_start_requested.emit(),true)
	_button("CodeCopyInvite","Нусхаи рамз",func():
		if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			DisplayServer.clipboard_set(code)
			show_status("Рамз нусхабардорӣ шуд.")
		else:field.grab_focus();field.select_all())
	_feedback()
	_button("MenuBack","Бозгашт",_back)

func _host_pressed() -> void:
	if _busy:
		return
	set_connecting(true)
	show_status("Бозӣ сохта мешавад…")
	host_requested.emit()

func _join_pressed() -> void:
	if _busy or not is_instance_valid(_address):
		return
	var address := _address.text.strip_edges()
	if not is_lan_address(address):
		show_status("IP-и маҳаллиро аз экрани дӯстатон гиред. Масалан: 192.168.1.24.", true)
		return
	_address.release_focus()
	set_connecting(true)
	show_status("Пайвастшавӣ ба %s…" % address)
	join_requested.emit(address)

static func is_lan_address(address: String) -> bool:
	# IPv4 only: never resolve a public hostname. Loopback allows same-device QA.
	if not address.is_valid_ip_address() or address.contains(":"):
		return false
	var parts := address.split(".")
	if parts.size() != 4:
		return false
	for part in parts:
		if str(part.to_int()) != part:
			return false
	var a := parts[0].to_int()
	var b := parts[1].to_int()
	if a == 127:
		return address == "127.0.0.1"
	return a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) or (a == 169 and b == 254)

func set_connecting(busy: bool) -> void:
	_busy = busy
	if is_instance_valid(_host):
		_host.disabled = busy
	if is_instance_valid(_join):
		_join.disabled = busy
	if is_instance_valid(_address):
		_address.editable = not busy

func show_status(message: String, is_error: bool = false) -> void:
	if is_error:
		set_connecting(false)
	if is_instance_valid(_status):
		_status.text = message
		_status.visible = not message.is_empty()
		_status.add_theme_color_override("font_color", Color("#ffb4a2") if is_error else SOFT)

func show_lobby(host_address: String) -> void:
	_begin("lobby", "Ҳуҷраи бозӣ")
	_label(_body, "Метавонӣ ҳозир оғоз кунӣ. То ду дӯст аз ҳамин Wi-Fi бо ин IP ҳамроҳ мешаванд:", 18, SOFT)
	var ip := _label(_body, host_address if not host_address.is_empty() else "IP ёфт нашуд. Пайвасти Wi-Fi-ро санҷед.", 27, GOLD)
	ip.name = "LobbyAddress"
	_start = _button("LobbyStartButton", "Ҳозир оғоз кардан", func(): lobby_start_requested.emit(), true)
	if not host_address.is_empty():
		_button("CopyLobbyAddress", "Нусхаи IP гирифтан", func():
			DisplayServer.clipboard_set(host_address)
			show_status("IP нусхабардорӣ шуд.")
		)
	_feedback()
	_button("MenuBack", "Бозгашт", _back)

func set_lobby_start_available(available: bool) -> void:
	if is_instance_valid(_start):
		_start.disabled = not available

func set_lobby_peer_present(present: bool) -> void:
	if is_instance_valid(_start):
		_start.text = "Якҷоя оғоз кардан" if present else "Ҳозир оғоз кардан"

func _show_settings() -> void:
	_begin("settings", "Танзимот")
	_button("AudioButton", _audio_caption(), _toggle_audio)
	var volume := _label(_body, _volume_caption(), 17, SOFT)
	var slider := HSlider.new()
	slider.name = "VolumeSlider"
	slider.custom_minimum_size.y = 48
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = float(_values.master_volume)
	slider.value_changed.connect(func(amount: float):
		_values.master_volume = amount
		_volume_dirty = true
		volume.text = _volume_caption()
		_apply_audio()
		settings_changed.emit(get_settings())
	)
	slider.drag_ended.connect(func(_changed: bool): _save())
	_body.add_child(slider)
	_button("QualityButton", _quality_caption(), _cycle_quality)
	_button("HandbrakeButton", _handbrake_caption(), _toggle_handbrake)
	if mobile_startup_profile:
		_feedback()
		_ultra_hint()
	if not last_perf_sample.is_empty():
		_label(_body,"Санҷиши охирини бозӣ",17,SOFT)
		_label(_body,last_perf_sample,17,INK).name="LastGameplaySample"
		if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			_button("CopyPerf","Нусхаи натиҷа",func():DisplayServer.clipboard_set(last_perf_sample))
	_button("MenuBack", "Бозгашт", _back)

func _toggle_audio() -> void:
	_values.audio_enabled = not bool(_values.audio_enabled)
	(_body.get_node("AudioButton") as Button).text = _audio_caption()
	_apply_audio()
	_save()
	settings_changed.emit(get_settings())

func _cycle_quality() -> void:
	_values.quality = (int(_values.quality) + 1) % (4 if mobile_startup_profile else 3)
	(_body.get_node("QualityButton") as Button).text = _quality_caption()
	_ultra_hint()
	_save()
	settings_changed.emit(get_settings())

func _handbrake_caption() -> String:
	return "Тормози дастӣ: фаъол" if _values.solo_handbrake else "Тормози дастӣ: хомӯш"

func _toggle_handbrake() -> void:
	_values.solo_handbrake = not bool(_values.solo_handbrake)
	(_body.get_node("HandbrakeButton") as Button).text = _handbrake_caption()
	_save()
	settings_changed.emit(get_settings())

func _ultra_hint() -> void:
	show_status("Режими санҷишӣ барои телефони пурқувват." if mobile_startup_profile and int(_values.quality)==3 else "")

func _audio_caption() -> String:
	return "Садо: фаъол" if bool(_values.audio_enabled) else "Садо: хомӯш"

func _volume_caption() -> String:
	return "Баландии садо: %d%%" % roundi(float(_values.master_volume) * 100.0)

func _quality_caption() -> String:
	return "Графика: %s" % ["сабук", "миёна", "баланд", "Ултра (санҷишӣ)"][int(_values.quality)]

func get_settings() -> Dictionary:
	return _values.duplicate()

func set_settings(values: Dictionary) -> void:
	_values.audio_enabled = bool(values.get("audio_enabled", _values.audio_enabled))
	_values.master_volume = clampf(float(values.get("master_volume", _values.master_volume)), 0.0, 1.0)
	_values.quality = clampi(int(values.get("quality", _values.quality)), 0, 3 if mobile_startup_profile else 2)
	var handbrake: Variant = values.get("solo_handbrake", _values.solo_handbrake)
	_values.solo_handbrake = handbrake is bool and handbrake
	_apply_audio()

func _apply_audio() -> void:
	var index := AudioServer.get_bus_index("Master")
	if index >= 0:
		AudioServer.set_bus_mute(index, not bool(_values.audio_enabled) or float(_values.master_volume) <= 0.0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.001, float(_values.master_volume))))

func _save() -> void:
	var saved := ConfigFile.new()
	for key in _values:
		saved.set_value("menu", key, _values[key])
	if mobile_startup_profile:saved.set_value("menu","mobile_quality_version",2)
	if saved.save(CONFIG)==OK:_volume_dirty=false

func _back() -> void:
	if page == "settings":
		_save()
		show_home()
		return
	if page != "home":
		back_requested.emit()
		show_home()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and page not in ["home","loading"] and event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()
