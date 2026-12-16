extends Control
## Cold-start scene. Adapter owns all WorldSave, Main, ENet and OS transitions.
signal intent_requested(kind: StringName, ticket: int, payload: Dictionary)
signal world_entry_approved(kind: StringName, ticket: int, profile: Dictionary)
signal settings_committed(legacy_settings: Dictionary, ui_locale: String)
signal exit_requested

const FlowScript = preload("res://game/lr099_startup/startup_flow.gd")
const StoreScript = preload("res://game/lr099_startup/startup_settings.gd")
const SKY := Color("#102527")
const INK := Color("#edf6ec")
const QUIET := Color("#aac7bb")
const CREAM := Color("#f6d89e")
const LINE := Color("#406866")
const PANEL := Color("#132d31")
const MIN_TOUCH := 54.0

var flow = FlowScript.new()
var store = StoreScript.new()
var margin: MarginContainer
var viewport_list: ScrollContainer
var content: VBoxContainer
var title: Label
var subtitle: Label
var banner: Label
var focusables: Array[Control] = []
var profile: Dictionary = {}
var edit_profile: Dictionary = {}
var _setting_note: String = ""
var _discard_prompt := false
var _safe_quit := true
var _auto_quit := true
var _startup_ready := false
var _host_name: String = ""
var _address: String = ""
var _port: int = 24565

func _ready() -> void:
	_safe_quit = get_tree().quit_on_go_back
	_auto_quit = get_tree().auto_accept_quit
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	var state: Dictionary = store.load_profile()
	profile = state["profile"]
	edit_profile = profile.duplicate(true)
	_setting_note = str(state["message"])
	_host_name = _t("guest")
	_build()
	resized.connect(_layout)
	_layout()
	_startup_ready = true
	_render()

func _exit_tree() -> void:
	if _startup_ready and is_inside_tree():
		get_tree().quit_on_go_back = _safe_quit
		get_tree().auto_accept_quit = _auto_quit

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	draw_rect(Rect2(Vector2.ZERO,size),SKY)
	draw_circle(Vector2(w*.83,h*.22),minf(w,h)*.12,Color("#365c59"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0,h*.68),Vector2(w*.18,h*.46),Vector2(w*.34,h*.61),Vector2(w*.54,h*.35),
		Vector2(w*.74,h*.62),Vector2(w,h*.40),Vector2(w,h),Vector2(0,h)]),Color("#254347"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0,h*.82),Vector2(w*.23,h*.63),Vector2(w*.64,h*.80),
		Vector2(w,h*.63),Vector2(w,h),Vector2(0,h)]),Color("#183a3f"))
	for k: int in range(7):
		var y: float = h*(.82+float(k)*.025)
		draw_line(Vector2(0,y),Vector2(w*(.38+float(k)*.05),y),Color(0.29,0.55,0.53,0.21),1)

func _box(bg: Color, border: Color, radius: int=13) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(12)
	return s

func _label(value: String, fontsize: int, color: Color=INK) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",fontsize)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _build() -> void:
	margin = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",_box(PANEL,LINE,23))
	margin.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",12)
	card.add_child(body)
	var brand := _label(_t("app")+"  /  "+_t("eyebrow"),17,CREAM)
	brand.accessibility_name = _t("app")
	body.add_child(brand)
	title = _label(_t("heading"),36)
	body.add_child(title)
	subtitle = _label(_t("home_description"),17,QUIET)
	body.add_child(subtitle)
	var separator := HSeparator.new()
	body.add_child(separator)
	banner = _label("",17,CREAM)
	banner.visible = false
	body.add_child(banner)
	viewport_list = ScrollContainer.new()
	viewport_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	viewport_list.follow_focus = true
	viewport_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(viewport_list)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation",10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_list.add_child(content)

func _layout() -> void:
	queue_redraw()
	var horizontal: int = int(maxf(16.0,(size.x-700.0)/2.0))
	var vertical: int = 15 if size.y<560.0 else 28
	margin.add_theme_constant_override("margin_left",horizontal)
	margin.add_theme_constant_override("margin_right",horizontal)
	margin.add_theme_constant_override("margin_top",vertical)
	margin.add_theme_constant_override("margin_bottom",vertical)
	title.add_theme_font_size_override("font_size",29 if size.x<640.0 else 38)

func _t(key: String) -> String:
	return flow.policy.label(key)

func _focus_style() -> StyleBoxFlat:
	var style := _box(Color.TRANSPARENT,CREAM)
	style.draw_center = false
	style.set_border_width_all(3)
	return style

func _focus(control: Control, key: String, description: String) -> void:
	control.focus_mode = Control.FOCUS_ALL
	control.accessibility_name = description
	control.set_meta("lr099_focus",key)
	control.add_theme_stylebox_override("focus",_focus_style())
	focusables.append(control)

func _button(key: String, callback: Callable, enabled: bool=true, emphasis: bool=false, caption: String="") -> Button:
	var b := Button.new()
	b.text = caption if not caption.is_empty() else _t(key)
	if not caption.is_empty():
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size.y = MIN_TOUCH
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size",19)
	b.add_theme_stylebox_override("normal",_box(Color("#254c4a") if emphasis else Color("#1c393d"),LINE))
	b.add_theme_stylebox_override("hover",_box(Color("#2b5350"),Color("#83a99a")))
	b.add_theme_stylebox_override("pressed",_box(Color("#38685e"),CREAM))
	b.add_theme_stylebox_override("disabled",_box(Color("#1c3033"),Color("#365052")))
	b.disabled = not enabled
	b.pressed.connect(callback)
	content.add_child(b)
	_focus(b,key,b.text)
	return b

func _paragraph(message: String) -> void:
	content.add_child(_label(message,17,QUIET))

func _field(key: String, value: String, maximum: int, update: Callable, numeric: bool=false) -> LineEdit:
	content.add_child(_label(_t(key),17))
	var f := LineEdit.new()
	f.placeholder_text = _t(key)
	f.text = value
	f.max_length = maximum
	f.custom_minimum_size.y = MIN_TOUCH
	f.add_theme_font_size_override("font_size",18)
	f.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER if numeric else LineEdit.KEYBOARD_TYPE_DEFAULT
	f.text_changed.connect(update)
	content.add_child(f)
	_focus(f,key,_t(key))
	return f

func _set_banner() -> void:
	var status: String = flow.last_message
	if flow.page=="settings" and (not _setting_note.is_empty() or edit_profile!=profile):
		status = _setting_note if not _setting_note.is_empty() else "unsaved"
	elif flow.page=="solo" and status=="idle":
		match flow.solo_state:
			"valid": status = "valid_save"
			"empty": status = "empty_save"
			"protected": status = "protected_save"
			_: status = "waiting_save"
	banner.text = flow.policy.text(status) if status!="idle" else ""
	banner.accessibility_name = banner.text
	banner.visible = not banner.text.is_empty()

func _render() -> void:
	if content==null:
		return
	var previous: Control = get_viewport().gui_get_focus_owner()
	var key: String = str(previous.get_meta("lr099_focus","")) if is_instance_valid(previous) else ""
	for old: Node in content.get_children():
		content.remove_child(old)
		old.queue_free()
	focusables.clear()
	match flow.page:
		"home":
			title.text = _t("heading")
			subtitle.text = _t("home_description")
			_button("solo",func():_go("solo"),not flow.committed,true)
			_button("multiplayer",func():_go("multiplayer"),not flow.committed)
			_button("settings",func():_go("settings"),not flow.committed)
			_button("exit",func():_go("exit"),not flow.committed)
		"solo":
			title.text = _t("solo")
			subtitle.text = _t("description_solo")
			_button("continue_game",func():_emit(flow.solo_intent("continue_game")),flow.can_continue(),true)
			_button("new_game",func():_go("new_game"),flow.can_new())
			_button("back",_go_back,not flow.committed)
		"new_confirm":
			title.text = _t("new_game")
			subtitle.text = _t("confirm_details")
			_button("confirm_new",func():_emit(flow.solo_intent("new_game")),flow.can_new(),true)
			_button("cancel",_go_back,not flow.committed)
		"exit_confirm":
			title.text = _t("exit")
			subtitle.text = _t("exit_question")
			_button("cancel",_go_back,true,true)
			_button("confirm_exit",func():exit_requested.emit())
		"settings":
			title.text = _t("settings")
			subtitle.text = _t("description_settings")
			_settings_page()
		"lan":
			title.text = _t("multiplayer")
			subtitle.text = _t("description_lan")
			_lan_page()
	_set_banner()
	_link_focus(key)

func _link_focus(preferred: String) -> void:
	var usable: Array[Control] = []
	for c: Control in focusables:
		if not (c is BaseButton and c.disabled):
			usable.append(c)
	if usable.is_empty():
		return
	var pick: Control = usable[0]
	for i: int in range(usable.size()):
		var c: Control = usable[i]
		if str(c.get_meta("lr099_focus",""))==preferred:
			pick = c
		c.focus_next = c.get_path_to(usable[(i+1)%usable.size()])
		c.focus_previous = c.get_path_to(usable[(i+usable.size()-1)%usable.size()])
		c.focus_neighbor_top = c.focus_previous
		c.focus_neighbor_bottom = c.focus_next
	pick.grab_focus.call_deferred()

func _lan_page() -> void:
	var state: Dictionary = flow.lobby
	var phase: String = str(state.get("phase","offline"))
	if phase in ["lobby","start_pending","start_held"]:
		var peers: Array = state.get("peers",[])
		_paragraph(_t("lobby_players") % peers.size())
		var local_ready := false
		for x: Dictionary in peers:
			var line: String = "%s · %s" % [str(x["name"]),_t("peer_ready") if x["ready"] else _t("peer_wait")]
			_paragraph(line)
			if x["peer_id"]==state.get("local_peer_id"):
				local_ready = bool(x["ready"])
		_button("not_ready" if local_ready else "ready",
			func():_emit(flow.lan_intent("lan_set_ready",{"ready":not local_ready})),flow.allow_lan_command("lan_set_ready"))
		if bool(state.get("is_host",false)):
			_button("start",func():_emit(flow.lan_intent("lan_start")),flow.allow_lan_command("lan_start"),true)
	else:
		_field("name",_host_name,24,func(v: String):_host_name = v)
		_button("host",func():_emit(flow.lan_intent("lan_host",{"port":_port,"name":_host_name})),flow.allow_lan_command("lan_host"),true)
		_button("discover",func():_emit(flow.lan_intent("lan_discover")),flow.allow_lan_command("lan_discover"))
		var ip: LineEdit = _field("address",_address,45,func(v: String):_address = v)
		_field("port",str(_port),5,func(v: String):_port = int(v) if v.is_valid_int() else 0,true)
		_button("join",_join,flow.allow_lan_command("lan_join_manual"))
		if not flow.discovered.is_empty():
			_paragraph(_t("discovered"))
		var display_index := 0
		for room: Dictionary in flow.discovered:
			display_index += 1
			var detail: String = "%s · %d / 4" % [str(room["name"]),int(room["player_count"])]
			_button("found_room_"+str(display_index),_join_room.bind(room),
				flow.allow_lan_command("lan_join_discovered") and int(room["player_count"])<4,false,detail)
		ip.text_submitted.connect(func(_value: String):_join())
		if phase=="error":
			_button("reconnect",func():_emit(flow.lan_intent("lan_reconnect")),flow.allow_lan_command("lan_reconnect"))
	_button("leave" if phase in ["lobby","start_pending","start_held"] else "back",_go_back,not flow.committed)

func _join_room(room: Dictionary) -> void:
	# The adapter checks this fresh opaque room token; manual join must not replace it.
	_emit(flow.lan_intent("lan_join_discovered",{"key":room["key"],"name":_host_name}))


func _join() -> void:
	_emit(flow.lan_intent("lan_join_manual",{"name":_host_name,"address":_address,"port":_port}))

func _settings_page() -> void:
	if _discard_prompt:
		_paragraph(flow.policy.text("unsaved"))
		_button("keep_editing",_continue_editing,true,true)
		_button("discard",_discard_edits)
		return
	for row: Array in flow.policy.spec.get("settings",[]):
		var key: String = str(row[0])
		var caption: String = str(row[3])
		match str(row[1]):
			"choice":
				content.add_child(_label(caption,17))
				var picker := OptionButton.new()
				picker.custom_minimum_size.y = MIN_TOUCH
				picker.add_theme_font_size_override("font_size",18)
				for item: String in row[4]:
					picker.add_item(item)
				picker.select(int(edit_profile[key]))
				picker.item_selected.connect(_edit.bind(key))
				content.add_child(picker)
				_focus(picker,key,caption)
				if key=="fps":
					_paragraph(_t("fps_note"))
			"bool":
				var toggle := CheckButton.new()
				toggle.text = caption
				toggle.custom_minimum_size.y = MIN_TOUCH
				toggle.add_theme_font_size_override("font_size",18)
				toggle.button_pressed = bool(edit_profile[key])
				toggle.toggled.connect(_edit.bind(key))
				content.add_child(toggle)
				_focus(toggle,key,caption)
			"range":
				var value := _label("%s · %.2f" % [caption,float(edit_profile[key])],17)
				content.add_child(value)
				var slide := HSlider.new()
				slide.min_value = float(row[4])
				slide.max_value = float(row[5])
				slide.step = float(row[6])
				slide.custom_minimum_size.y = MIN_TOUCH
				slide.value = float(edit_profile[key])
				slide.value_changed.connect(func(new_value: float):
					_edit(new_value,key)
					value.text = "%s · %.2f" % [caption,float(edit_profile[key])])
				content.add_child(slide)
				_focus(slide,key,caption)
			"fixed":
				_paragraph(caption+" · "+str(row[4][0]))
				_paragraph(_t("language_note"))
	_button("save",_save_settings,true,true)
	_button("reset",_reset_settings)
	_button("back",_go_back)

func _continue_editing() -> void:
	_discard_prompt = false
	_render()


func _discard_edits() -> void:
	edit_profile = profile.duplicate(true)
	_discard_prompt = false
	_setting_note = ""
	_go_back()


func _edit(value: Variant, key: String) -> void:
	var normal: Variant = flow.policy.setting_value(flow.policy.setting_row(key),value)
	if normal==null:
		_setting_note = "settings_invalid"
	else:
		edit_profile[key] = normal
		_setting_note = ""
	_set_banner()

func _reset_settings() -> void:
	edit_profile = flow.policy.defaults()
	_setting_note = "" # Settings stay a draft until disk readback succeeds.
	_render()

func _save_settings() -> void:
	if store.save_profile(edit_profile):
		profile = edit_profile.duplicate(true)
		_setting_note = "settings_saved"
		settings_committed.emit(flow.policy.legacy_settings(profile),str(profile["locale"]))
	else:
		_setting_note = "settings_failed"
	_set_banner()

func _go(action: String) -> void:
	if action=="settings":
		edit_profile = profile.duplicate(true)
		_discard_prompt = false
	_emit(flow.navigate(action))

func _go_back() -> void:
	if flow.committed:
		return
	if flow.page=="home":
		_go("exit")
	elif flow.page=="settings" and edit_profile!=profile:
		_discard_prompt = not _discard_prompt
		_render()
	else:
		_emit(flow.navigate("back"))

func _emit(effect: Dictionary) -> void:
	_render()
	if effect.is_empty():
		return
	var kind: String = str(effect["kind"])
	if kind=="scene_handoff":
		world_entry_approved.emit(StringName(effect["payload"]["kind"]),int(effect["ticket"]),profile.duplicate(true))
	elif kind not in ["refresh","show_refusal"]:
		intent_requested.emit(StringName(kind),int(effect["ticket"]),effect["payload"].duplicate(true))

func set_solo_available(connected: bool) -> void:
	_emit(flow.set_solo_backend(connected))

func set_lan_available(connected: bool) -> void:
	_emit(flow.set_lan_backend(connected))

func present_solo_status(ticket: int, status: String, can_start_distinct_slot: bool) -> void:
	if flow.present_solo(ticket,status,can_start_distinct_slot):
		_render()

func present_lan_snapshot(ticket: int, snapshot: Dictionary) -> void:
	var effect: Dictionary = flow.present_lan(ticket,snapshot)
	if not effect.is_empty():
		_emit(effect)

func present_discovered_rooms(ticket: int, scan_ticket: int, rooms: Array) -> void:
	if flow.present_discovered(ticket,scan_ticket,rooms):
		_render()


func present_launch_result(ticket: int, code: String) -> void:
	var effect: Dictionary = flow.present_launch(ticket,code)
	if not effect.is_empty():
		_emit(effect)

func starting_profile() -> Dictionary:
	return profile.duplicate(true)

func starting_legacy_settings() -> Dictionary:
	return flow.policy.legacy_settings(profile)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel") and not event.is_echo():
		_go_back()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if _startup_ready and what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST] and is_visible_in_tree():
		_go_back()
