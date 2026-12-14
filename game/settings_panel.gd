extends Control
signal changed(key: StringName,value: Variant)
signal closed
signal photo_requested
signal diagnostics_requested
var widgets: Dictionary={}
var rows: VBoxContainer
var syncing:=false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	shade.color=Color(0.01,0.025,0.035,0.55)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left=-300
	panel.offset_right=300
	panel.offset_top=-300
	panel.offset_bottom=300
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.022,0.055,0.062,0.98)
	style.set_corner_radius_all(22)
	style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel",style)
	var outer:=VBoxContainer.new()
	outer.add_theme_constant_override("separation",12)
	panel.add_child(outer)
	var title:=Label.new()
	title.text="ОРОМ · Танзимот"
	title.add_theme_font_size_override("font_size",27)
	outer.add_child(title)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y=405
	outer.add_child(scroll)
	rows=VBoxContainer.new()
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",14)
	scroll.add_child(rows)
	_choice(&"quality","Графика",["Сарфакор","Мутавозин","Баланд"])
	_choice(&"fps","Ҳадди кадрҳо",["30 кадр/с","60 кадр/с"])
	_toggle(&"adaptive","Мутобиқсозии худкори сифат")
	_slider(&"sensitivity","Ҳассосияти нигоҳ",0.4,2.0,0.1)
	_slider(&"touch_scale","Андозаи тугмаҳо",0.85,1.35,0.05)
	_toggle(&"left_handed","Ҷойстик дар тарафи рост")
	_toggle(&"invert_y","Самти амудии баръакс")
	_toggle(&"subtitles","Зернависҳои тоҷикӣ")
	_slider(&"nature_volume","Садои табиат",0.0,1.0,0.05)
	_slider(&"effects_volume","Қадамҳо ва таъсирҳо",0.0,1.0,0.05)
	if DirAccess.dir_exists_absolute("res://assets/audio/voices/tg"):
		_slider(&"voice_volume","Овози персонажҳо",0.0,1.0,0.05)
	_slider(&"music_volume","Мусиқии ором",0.0,1.0,0.05)
	_toggle(&"diagnostics","Нишондиҳандаҳои иҷро")
	_button(rows,"Нигоҳ доштани ташхиси дастгоҳ",func():diagnostics_requested.emit())
	_button(rows,"Манзараи бе тугмаҳо",func():photo_requested.emit())
	var note:=Label.new()
	note.text="Ҳама чиз дар дастгоҳ мемонад. Бозӣ офлайн аст.\n30 ё 60 — ҳадди интихобшуда; суръати воқеӣ\nаз дастгоҳ ва манзара вобаста аст."
	note.add_theme_font_size_override("font_size",15)
	rows.add_child(note)
	_button(outer,"Бозгашт ба соҳил",func():closed.emit())
	hide()

func _row(label: String) -> HBoxContainer:
	var row:=HBoxContainer.new()
	rows.add_child(row)
	var text:=Label.new()
	text.text=label
	text.add_theme_font_size_override("font_size",18)
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(text)
	return row

func _choice(key: StringName,label: String,options: Array) -> void:
	var row:=_row(label)
	var option:=OptionButton.new()
	option.custom_minimum_size=Vector2(165,44)
	for name in options: option.add_item(name)
	option.item_selected.connect(func(index:int):
		if not syncing: changed.emit(key,index))
	row.add_child(option)
	widgets[key]=option

func _toggle(key: StringName,label: String) -> void:
	var check:=CheckButton.new()
	check.text=label
	check.custom_minimum_size.y=44
	check.add_theme_font_size_override("font_size",18)
	check.toggled.connect(func(value:bool):
		if not syncing: changed.emit(key,value))
	rows.add_child(check)
	widgets[key]=check

func _slider(key: StringName,label: String,minimum:float,maximum:float,increment:float) -> void:
	var row:=_row(label)
	var slider:=HSlider.new()
	slider.min_value=minimum
	slider.max_value=maximum
	slider.step=increment
	slider.custom_minimum_size=Vector2(175,42)
	slider.value_changed.connect(func(value:float):
		if not syncing: changed.emit(key,value))
	row.add_child(slider)
	widgets[key]=slider

func _button(parent:Control,label:String,callback:Callable) -> void:
	var button:=Button.new()
	button.text=label
	button.custom_minimum_size.y=46
	button.add_theme_font_size_override("font_size",18)
	button.pressed.connect(callback)
	parent.add_child(button)

func sync(settings:Dictionary) -> void:
	syncing=true
	for key in widgets:
		if not settings.has(key): continue
		var widget:Control=widgets[key]
		if widget is OptionButton: widget.select(int(settings[key]))
		elif widget is CheckButton: widget.button_pressed=bool(settings[key])
		elif widget is Range: widget.value=float(settings[key])
	syncing=false

func _unhandled_key_input(event:InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()
