extends Node
## Menu consent controls + small non-intercepting live indicator for this session.
var service:Node
var badge:Label
var mic:Button
var ears:Button
var note:Label
var session:CanvasLayer

func mount(s:CanvasLayer, owner:Node)->void:
	session=s;service=owner
	mic=Button.new()
	mic.name="NearbyMicToggle"
	mic.focus_mode=Control.FOCUS_NONE
	mic.custom_minimum_size=Vector2(170,49)
	mic.tooltip_text="Дӯст ҳангоми наздик будан овози туро мешунавад. Барои хомӯш кардан боз пахш кун."
	s.options_rows.add_child(mic)
	# Near controls should remain visible without scrolling past all other settings.
	s.options_rows.move_child(mic,1)
	mic.pressed.connect(func()->void:service.set_mic_enabled(not service.opted_in))
	ears=Button.new()
	ears.name="NearbyListenToggle"
	ears.focus_mode=Control.FOCUS_NONE
	ears.custom_minimum_size=Vector2(170,46)
	ears.tooltip_text="Овози бозингари наздикро бишнав ё хомӯш кун."
	s.options_rows.add_child(ears);s.options_rows.move_child(ears,2)
	ears.pressed.connect(func()->void:service.set_listening(not service.listening))
	note=Label.new();note.name="NearbyPrivacyNote"
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x=160
	note.text="Микрофон бо интихоби ту танҳо ба дӯсти наздик садо мефиристад. Ҳангоми занги телефон суҳбати наздикӣ қатъ мешавад."
	s.options_rows.add_child(note);s.options_rows.move_child(note,3)
	badge=Label.new();badge.name="NearbyVoiceStatus"
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_size_override("font_size",15)
	badge.add_theme_constant_override("outline_size",3)
	badge.add_theme_color_override("font_outline_color",Color("#152625"))
	s.layer_ui.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left=-240;badge.offset_right=-12;badge.offset_top=10;badge.offset_bottom=40
	badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	update_view()

func update_view()->void:
	if not is_instance_valid(mic) or not is_instance_valid(service):return
	var ready:bool=service.ready_for_voice()
	mic.disabled=not ready;ears.disabled=not ready
	mic.text="Микрофони наздикӣ: фаъол" if service.opted_in else "Микрофони наздикӣ: хомӯш"
	ears.text="Шунидани атроф: фаъол" if service.listening else "Шунидани атроф: хомӯш"
	var caption:String=service.state_label()
	note.text=caption if not service.notice.is_empty() else "Микрофон бо интихоби ту овозро танҳо ба дӯсти наздик мефиристад. Занги телефон аз ин ҷудост."
	badge.text=caption
	badge.visible=ready and (service.opted_in or service.heard_recently() or not service.notice.is_empty())
	if is_instance_valid(session) and is_instance_valid(session.visit_controls):
		badge.visible=badge.visible and session.visit_controls.hud_visible
	badge.modulate=Color("#7ce3ae") if service.speaking() else Color("#e6f3ec")
