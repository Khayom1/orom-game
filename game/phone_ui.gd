extends Control
## Original OROM phone shell. Separate, functioning apps share one 2D viewport
## on the physical handset. All labels and saved content belong to the game.
const MapView = preload("res://game/phone_map.gd")
const DistrictMap = preload("res://game/yozgand/district_phone_map.gd")
const VehicleDirectory = preload("res://game/vehicle_directory.gd")
const APPS := {
	"phone":{"name":"Зангҳо","color":"16b85c"}, "messages":{"name":"Паёмҳо","color":"278ad4"},
	"gallery":{"name":"Галерея","color":"d951a4"}, "camera":{"name":"Камера","color":"6c7f92"},
	"maps":{"name":"Харита","color":"25ab82"}, "weather":{"name":"Обу ҳаво","color":"498bd6"},
	"music":{"name":"Мусиқӣ","color":"f35d83"}, "settings":{"name":"Танзимот","color":"77869d"},
	"contacts":{"name":"Тамосҳо","color":"e7a05f"}, "clock":{"name":"Соат","color":"8a83aa"},
	"store":{"name":"Барномаҳо","color":"9872d6"}, "calculator":{"name":"Ҳисобкунак","color":"73ac7e"},
	"notes":{"name":"Ёддоштҳо","color":"d7a958"}, "flashlight":{"name":"Чароғак","color":"5d98af"},
	"cars":{"name":"Мошинҳо","color":"314c64"}, "companion":{"name":"Ҳамроҳ","color":"528a79"},
	"memory":{"name":"Ҷуфтҳо","color":"af71c5"}, "breathing":{"name":"Нафас","color":"62b8a9"}}
const CORE := ["phone","messages","gallery","camera","maps","weather","music","settings","contacts","clock","store","companion","cars"]
const PAPER := Color("f5f6fa")
const INK := Color("243446")
var phone: Node
var current_app := ""
var home_page := 0
var content: Control
var chrome: Control
var status_time: Label
var status_connection: Label
var status_battery: Label
var toast: Label
var quick: Control
var _toast_seconds := 0.0
var _live_clock := 0.0
var _weather_fields: Array[Dictionary] = []
var _district_weather_label: Label
var _battery_fields: Array[Label] = []
var _clock_fields: Array[Label] = []
var _icons := {}
var _swipe_origin := Vector2.ZERO
var _swipe_pointer := -99
var _fleet_page: Control
var _car_order_status:Label
var _map: Control
var _map_distance: Label
var _district_map: Control
var _camera_preview: TextureRect
var _camera_mode_label: Label
var _camera_record: Button
var _record_label: Label
var _music_play: Button
var _music_progress: Label
var _music_slider: HSlider
var _media_picture: TextureRect
var _video_play: Button
var _video_progress: Label
var _conversation_id := 0
var _chat_content: VBoxContainer
var _chat_scroll: ScrollContainer
var _call_banner: Control
var _district_ping: Label
var _calc_display: Label
var _calc_expression := ""
var _calc_just_evaluated := false
var _note_editor: TextEdit
var _memory_cards: Array[Button] = []
var _memory_deck: Array[int] = []
var _memory_open: Array[int] = []
var _memory_found: Array[int] = []
var _memory_turns := 0
var _memory_generation := 0
var _memory_timer: Timer
var _memory_label: Label
var _breath_label: Label
var _breath_orb: Control
var _breath_seconds := 0.0
var _breathing := false
var _stopwatch := 0.0
var _stopwatch_running := false
var _stopwatch_label: Label
var _refresh_lock := false

func setup(owner_phone: Node) -> void:
	phone = owner_phone
	size = Vector2(480,1000)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for id in APPS:
		if id=="cars":
			var icon:=Image.new()
			icon.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96"><rect x="4" y="4" width="88" height="88" rx="24" fill="#314c64"/><path d="M23 48L31 31H65L73 48L78 53V66H68V60H28V66H18V53Z" fill="#fff"/><path d="M33 35L27 46H69L63 35Z" fill="#314c64"/><circle cx="28" cy="53" r="4" fill="#314c64"/><circle cx="68" cy="53" r="4" fill="#314c64"/></svg>')
			_icons[id]=ImageTexture.create_from_image(icon)
		else:_icons[id] = load("res://assets/phone/icons/"+id+".svg")
	_icons.folder = load("res://assets/phone/icons/folder.svg")
	gui_input.connect(_shell_input)
	show_home()

func _style(color: Color, radius := 22, border := Color.TRANSPARENT, shadow := false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1 if border.a>0 else 0)
	style.border_color = border
	if shadow:
		style.shadow_color = Color(0.08,0.16,0.24,0.11)
		style.shadow_size = 7
		style.shadow_offset = Vector2(0,4)
	return style

func _panel(parent: Node, rect: Rect2, color: Color, radius := 22) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position; panel.size = rect.size
	panel.add_theme_stylebox_override("panel",_style(color,radius))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel

func _label(parent: Node, text: String, rect: Rect2, font_size := 22, color := INK, center := false) -> Label:
	var label := Label.new()
	label.text = text; label.position = rect.position; label.size = rect.size
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if center: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _paragraph(parent: Node, text: String, rect: Rect2, font_size := 21, color := INK) -> Label:
	var label := _label(parent,text,rect,font_size,color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(parent: Node, text: String, rect: Rect2, action: Callable, color := Color.WHITE, font_size := 22, ink := INK) -> Button:
	var button := Button.new()
	button.text = text; button.position = rect.position; button.size = rect.size
	button.add_theme_font_size_override("font_size",font_size)
	button.add_theme_color_override("font_color",ink)
	button.add_theme_color_override("font_hover_color",ink)
	button.add_theme_color_override("font_pressed_color",ink)
	button.add_theme_stylebox_override("normal",_style(color,20))
	button.add_theme_stylebox_override("hover",_style(color.lightened(0.06),20))
	button.add_theme_stylebox_override("pressed",_style(color.darkened(0.10),20))
	button.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,20,Color(0.3,0.6,1,0.55)))
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _icon(parent: Node, id: String, at: Vector2, label := true, action: Callable = Callable()) -> void:
	var button := TextureButton.new()
	button.position=at; button.size=Vector2(80,80)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.texture_normal = _icons.get(id,_icons.folder)
	if phone.is_district():
		if id=="phone":button.name="DistrictPhoneHomeApp"
		if id=="contacts":button.name="DistrictContactsHomeApp"
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	button.pressed.connect(action if action.is_valid() else func(): open_app(id))
	if label: _label(parent,APPS[id].name if APPS.has(id) else "Асбобҳо",Rect2(at+Vector2(-10,83),Vector2(100,30)),17,INK,true)

func _clear() -> void:
	if is_instance_valid(content): remove_child(content); content.queue_free()
	if is_instance_valid(chrome): remove_child(chrome); chrome.queue_free()
	if is_instance_valid(quick): quick.queue_free()
	quick = null
	content=Control.new(); content.size=size; add_child(content)
	content.mouse_filter=Control.MOUSE_FILTER_PASS
	chrome=Control.new(); chrome.size=size; chrome.mouse_filter=Control.MOUSE_FILTER_IGNORE; add_child(chrome)
	_weather_fields.clear(); _district_weather_label=null; _battery_fields.clear(); _clock_fields.clear()
	_fleet_page=null
	_car_order_status=null
	_map=null; _camera_preview=null; _music_play=null; _media_picture=null; _calc_display=null
	_video_play=null;_video_progress=null
	_stopwatch_label=null; _breath_label=null; _breath_orb=null; _note_editor=null
	_chat_content=null; _record_label=null; _call_banner=null; _district_ping=null
	phone.gallery_stop()

func _status(dark := false) -> void:
	var color := Color.WHITE if dark else INK
	status_time=_label(chrome,phone.world_time(),Rect2(28,8,100,45),22,color)
	status_connection=_label(chrome,_connection_caption(),Rect2(281,8,89,45),17,color,true)
	status_battery=_label(chrome,phone.battery_text(),Rect2(375,13,69,33),18,color,true)
	_panel(chrome,Rect2(373,15,72,29),Color(0.5,0.6,0.7,0.13),14)
	var shade := _button(chrome,"",Rect2(123,0,180,56),show_quick,Color.TRANSPARENT)
	shade.tooltip_text="Танзимоти зуд"

func _navigation(dark := false) -> void:
	var color := Color.WHITE if dark else INK
	_button(chrome,"‹",Rect2(335,948,83,48),back,Color.TRANSPARENT,38,color)
	_button(chrome,"○",Rect2(202,948,76,48),show_home,Color.TRANSPARENT,34,color)
	_button(chrome,"▤",Rect2(63,948,76,48),func(): show_home(1),Color.TRANSPARENT,25,color)
	_panel(chrome,Rect2(193,991,94,4),Color(color,0.4),2)
	toast=_label(chrome,"",Rect2(30,879,420,57),18,Color.WHITE,true)
	toast.add_theme_stylebox_override("normal",_style(Color(0.10,0.15,0.22,0.93),20))
	toast.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	toast.visible=false

func _app_base(id: String, dark := false) -> void:
	_clear()
	current_app=id
	_panel(content,Rect2(Vector2.ZERO,size),Color("10151c") if dark else PAPER,0)
	_status(dark); _navigation(dark)
	if id!="camera":
		_label(content,APPS[id].name if APPS.has(id) else "Ҷустуҷӯ",Rect2(26,61,390,58),34,Color.WHITE if dark else INK)
		_button(content,"⌄",Rect2(407,66,48,48),show_home,Color.TRANSPARENT,26,Color.WHITE if dark else INK)
	phone.on_app_changed(id)
	content.pivot_offset=size*0.5
	content.scale=Vector2.ONE*0.976
	content.modulate.a=0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(content,"scale",Vector2.ONE,0.17).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(content,"modulate:a",1.0,0.14)

func show_home(page := -1) -> void:
	if phone == null: return
	if page>=0: home_page=page%2
	_clear(); current_app=""
	var wallpaper := TextureRect.new()
	wallpaper.texture=load("res://assets/phone/wallpaper.svg")
	wallpaper.size=size; wallpaper.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(wallpaper)
	_status(); _navigation()
	if home_page == 0:
		_weather_widget(Rect2(244,94,210,233))
		_clock_widget(Rect2(27,94,192,104))
		_battery_widget(Rect2(27,216,192,111))
		var ids := ["maps","weather","music","store","contacts","settings"]
		for i in ids.size(): _icon(content,ids[i],Vector2(30+(i%4)*114,367+(i/4)*140))
		_icon(content,"folder",Vector2(258,507),true,_folder)
		_icon(content,"cars" if is_instance_valid(phone.district_order_fleet) else "clock",Vector2(372,507))
	else:
		_battery_widget(Rect2(27,94,210,128))
		_clock_widget(Rect2(255,94,198,128))
		var ids := ["companion","contacts","settings","store"]
		if is_instance_valid(phone.district_order_fleet):ids.append("clock")
		for id in ["calculator","notes","flashlight","memory","breathing"]:
			if phone.store.installed(id): ids.append(id)
		for i in ids.size(): _icon(content,ids[i],Vector2(30+(i%4)*114,277+(i/4)*140))
	_label(content,"●  ○" if home_page==0 else "○  ●",Rect2(154,754,172,32),18,Color(0.2,0.25,0.35,0.7),true)
	_button(content,"⌕   Ҷустуҷӯи барнома",Rect2(25,801,430,61),_finder,Color(0.12,0.14,0.21,0.77),22,Color.WHITE)
	_panel(content,Rect2(14,875,452,72),Color(0.96,0.97,1,0.34),30)
	for i in 4: _icon(content,["phone","messages","gallery","camera"][i],Vector2(28+i*114,867),false)
	phone.on_app_changed("")
	_refresh_live()

func _weather_widget(rect: Rect2) -> void:
	_panel(content,rect,Color("294b78"),28)
	if phone.is_district():
		_label(content,"Обу ҳаво",Rect2(rect.position+Vector2(17,23),Vector2(rect.size.x-34,47)),24,Color.WHITE)
		_district_weather_label=_label(content,phone.district_weather_text(),Rect2(rect.position+Vector2(17,80),Vector2(rect.size.x-34,57)),26,Color.WHITE)
		_district_weather_label.name="DistrictDryWeather"
		_label(content,phone.phone_location(),Rect2(rect.position+Vector2(17,177),Vector2(rect.size.x-34,38)),17,Color("dcebf6"))
		if current_app!="weather":
			var open_weather:=_button(content,"",rect,func(): open_app("weather"),Color.TRANSPARENT)
			open_weather.name="OpenDistrictWeather"
		return
	var symbol := _label(content,"☀",Rect2(rect.position+Vector2(116,14),Vector2(71,73)),54,Color("fcdf91"),true)
	var temperature := _label(content,"",Rect2(rect.position+Vector2(23,77),Vector2(130,77)),48,Color.WHITE)
	var description := _label(content,"",Rect2(rect.position+Vector2(23,149),Vector2(170,38)),19,Color("e9eff7"))
	_label(content,phone.phone_location(),Rect2(rect.position+Vector2(23,189),Vector2(180,29)),16,Color("c6d2e5"))
	_button(content,"",rect,func(): open_app("weather"),Color.TRANSPARENT)
	_weather_fields.append({"temperature":temperature,"description":description,"symbol":symbol})

func _clock_widget(rect: Rect2) -> void:
	_panel(content,rect,Color(0.98,0.99,1,0.52),27)
	var value := _label(content,phone.world_time(),Rect2(rect.position+Vector2(12,10),Vector2(rect.size.x-24,55)),36,INK,true)
	_clock_fields.append(value)
	_label(content,"Вақти OROM",Rect2(rect.position+Vector2(10,66),Vector2(rect.size.x-20,26)),17,Color("6d7892"),true)
	_button(content,"",rect,func(): open_app("clock"),Color.TRANSPARENT)

func _battery_widget(rect: Rect2) -> void:
	_panel(content,rect,Color("18212c"),27)
	var percent := _label(content,phone.battery_text(),Rect2(rect.position+Vector2(17,14),Vector2(85,55)),35,Color("71dea3"),true)
	_battery_fields.append(percent)
	_label(content,"Батарея\nдастгоҳ",Rect2(rect.position+Vector2(110,18),Vector2(91,60)),17,Color("e1e7ee"))
	_label(content,"" if phone.power_percent()>=0 else "Маълумот дастрас нест",Rect2(rect.position+Vector2(12,77),Vector2(rect.size.x-24,24)),13,Color("aebdcc"),true)

func _shell_input(event: InputEvent) -> void:
	if not current_app.is_empty(): return
	if event is InputEventScreenTouch:
		if event.pressed: _swipe_origin=event.position; _swipe_pointer=event.index
		elif event.index==_swipe_pointer:
			var difference: Vector2=event.position-_swipe_origin
			_swipe_pointer=-99
			if absf(difference.x)>70 and absf(difference.x)>absf(difference.y): show_home(1-home_page)
			elif difference.y>100 and _swipe_origin.y<100: show_quick()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed: _swipe_origin=event.position; _swipe_pointer=-1
		elif _swipe_pointer==-1:
			_swipe_pointer=-99
			var difference: Vector2=event.position-_swipe_origin
			if absf(difference.x)>70: show_home(1-home_page)
			elif difference.y>100 and _swipe_origin.y<100: show_quick()

func back() -> void:
	if is_instance_valid(quick): quick.queue_free(); quick=null; return
	if is_instance_valid(_fleet_page): _fleet_page.restore(); return
	if current_app=="gallery" and is_instance_valid(_media_picture): open_app("gallery"); return
	if current_app=="messages" and _conversation_id!=0: _conversation_id=0; open_app("messages"); return
	if not current_app.is_empty(): show_home(); return
	phone.set_focus(false)

func open_app(id: String) -> void:
	if not APPS.has(id): return
	if id=="cars" and not is_instance_valid(phone.district_order_fleet):return
	if id not in CORE and not phone.store.installed(id): notify("Ин барнома насб нашудааст."); return
	_app_base(id,id=="camera" or id=="gallery")
	match id:
		"camera": _camera()
		"gallery": _gallery()
		"maps": _maps()
		"companion": _companion()
		"weather": _weather()
		"music": _music()
		"settings": _settings()
		"clock": _clock()
		"calculator": _calculator()
		"notes": _notes()
		"store": _store()
		"contacts": _contacts()
		"messages": _messages()
		"phone": _calls()
		"flashlight": _flashlight()
		"memory": _memory()
		"breathing": _breathing_app()
		"cars": _car_order_app()
	_refresh_live()

func _car_order_app()->void:
	var fleet:Node=phone.district_order_fleet
	_label(content,"Мошинҳо",Rect2(23,113,434,48),32)
	_car_order_status=_label(content,"",Rect2(23,166,434,110),22)
	_car_order_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if fleet.orders==null:
		_car_order_status.text="Хидмат ҳоло дастрас нест.";return
	var order=fleet.orders
	_car_order_status.text=order.status
	var list:=ScrollContainer.new()
	list.position=Vector2(20,284);list.size=Vector2(440,625)
	list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(list)
	var stack:=VBoxContainer.new()
	stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation",10)
	list.add_child(stack)
	for row:Dictionary in order.rows():
		var model:String=row.model_key
		var card:=Panel.new();card.custom_minimum_size=Vector2(424,136)
		card.add_theme_stylebox_override("panel",_style(Color.WHITE,20))
		stack.add_child(card)
		_label(card,order.title(model),Rect2(14,5,400,42),24)
		var b:=_button(card,"Фармоиш",Rect2(14,62,396,58),func():order.request(model);_car_order_status.text=order.status,Color("d9efe7"),22)
		b.disabled=not order.can_request() or not order.available(row)
		if not order.available(row):b.text="Ҳоло дастрас нест"
	for name:String in order.unavailable_rows():
		var card:=Panel.new();card.custom_minimum_size=Vector2(424,88)
		card.add_theme_stylebox_override("panel",_style(Color("e6e9ed"),15))
		stack.add_child(card)
		_label(card,name,Rect2(14,5,396,34),23)
		_label(card,"Танҳо нақлиёти NPC",Rect2(14,45,396,32),18,Color("536071"))

func _finder() -> void:
	_app_base("search")
	var search := LineEdit.new()
	search.position=Vector2(25,138); search.size=Vector2(430,62)
	search.placeholder_text="Номи барнома"
	search.add_theme_font_size_override("font_size",25)
	content.add_child(search)
	var results := VBoxContainer.new()
	results.position=Vector2(25,222); results.size=Vector2(430,680)
	results.add_theme_constant_override("separation",10)
	content.add_child(results)
	var refresh := func(query: String):
		for child in results.get_children(): results.remove_child(child); child.queue_free()
		for id in APPS:
			if id=="cars" and not is_instance_valid(phone.district_order_fleet):continue
			if id not in CORE and not phone.store.installed(id): continue
			if not query.is_empty() and not str(APPS[id].name).to_lower().contains(query.to_lower()): continue
			var button := _button(results,str(APPS[id].name),Rect2(0,0,430,54),func(): open_app(id))
			button.custom_minimum_size=Vector2(430,54)
			if results.get_child_count()>=10: break
	search.text_changed.connect(refresh)
	refresh.call("")

func _folder() -> void:
	_app_base("tools")
	_label(content,"Асбобҳо",Rect2(27,145,426,70),38,INK,true)
	var i:=0
	for id in ["clock","calculator","notes","flashlight","memory","breathing"]:
		if id not in CORE and not phone.store.installed(id): continue
		_icon(content,id,Vector2(54+(i%3)*145,263+(i/3)*160))
		i+=1
	_button(content,"Барномаҳои бештар",Rect2(55,708,370,60),func():open_app("store"),Color("e7e7f7"))

func show_quick() -> void:
	if is_instance_valid(quick): quick.queue_free(); quick=null; return
	quick=Control.new(); quick.size=size; quick.mouse_filter=Control.MOUSE_FILTER_STOP; add_child(quick)
	_panel(quick,Rect2(Vector2.ZERO,size),Color(0.045,0.07,0.12,0.94),0)
	_clock_fields.append(_label(quick,phone.world_time(),Rect2(28,44,290,75),44,Color.WHITE))
	_button(quick,"⚙",Rect2(382,57,62,62),func():open_app("settings"),Color(1,1,1,0.15),29,Color.WHITE)
	_panel(quick,Rect2(25,155,250,218),Color(1,1,1,0.12),32)
	_label(quick,"♫  "+phone.music_title(),Rect2(44,174,211,62),20,Color.WHITE)
	_button(quick,"‹",Rect2(40,270,59,59),func():phone.music_next(-1),Color.TRANSPARENT,40,Color.WHITE)
	_button(quick,"Ⅱ" if phone.music_playing() else "▷",Rect2(116,270,59,59),func():phone.toggle_music(); show_quick(); show_quick(),Color.TRANSPARENT,35,Color.WHITE)
	_button(quick,"›",Rect2(192,270,59,59),func():phone.music_next(1),Color.TRANSPARENT,40,Color.WHITE)
	_vertical_slider(quick,Rect2(303,155,65,318),float(phone.store.settings.brightness),func(v:float):phone.set_brightness(v),"☀",0.2)
	_vertical_slider(quick,Rect2(390,155,65,318),float(phone.store.settings.volume),func(v:float):phone.set_volume(v),"♫",0)
	_button(quick,"⌁  Wi-Fi / LAN",Rect2(25,397,250,76),func():open_app("settings"),Color(1,1,1,0.15),23,Color.WHITE)
	var items := [
		["☼","Чароғак",func():phone.toggle_flashlight()],
		["◎","Ҷойгиршавӣ",func():phone.toggle_location_sharing()],
		["◐","Экран",func():phone.set_screen(false)],
		["⌂","Асосӣ",func():show_home()]]
	for i in items.size():
		_button(quick,items[i][0],Rect2(30+i*112,533,84,84),items[i][2],Color(1,1,1,0.23),37,Color.WHITE)
		_label(quick,items[i][1],Rect2(17+i*112,625,110,42),16,Color.WHITE,true)
	_paragraph(quick,"Wi-Fi ба иҷозати бозигар пайваст мешавад. Ҷойгиршавӣ танҳо мавқеи дохили OROM аст.",Rect2(35,704,410,110),20,Color("bac8db"))
	_button(quick,"Ба экран баргаштан",Rect2(54,867,372,60),func():quick.queue_free();quick=null,Color(1,1,1,0.15),23,Color.WHITE)

func _vertical_slider(parent: Node, rect: Rect2, value: float, change: Callable, symbol: String, minimum: float) -> void:
	_panel(parent,rect,Color(1,1,1,0.18),32)
	var slider := VSlider.new()
	slider.position=rect.position+Vector2(13,21); slider.size=rect.size-Vector2(26,87)
	slider.min_value=minimum; slider.max_value=1; slider.step=0.02; slider.value=value
	parent.add_child(slider); slider.value_changed.connect(change)
	_label(parent,symbol,Rect2(rect.position+Vector2(0,rect.size.y-61),Vector2(rect.size.x,55)),31,Color.WHITE,true)

func notify(message: String) -> void:
	if is_instance_valid(toast): toast.text=message; toast.visible=true; _toast_seconds=3.7

func _camera() -> void:
	_camera_preview=TextureRect.new()
	_camera_preview.position=Vector2(0,98); _camera_preview.size=Vector2(480,640)
	_camera_preview.texture=phone.camera_texture()
	_camera_preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_camera_preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_camera_preview.mouse_filter=Control.MOUSE_FILTER_STOP
	_camera_preview.gui_input.connect(_camera_input)
	content.add_child(_camera_preview)
	for x in [160,320]: _panel(_camera_preview,Rect2(x,0,1,640),Color(1,1,1,0.18),0)
	for y in [213,426]: _panel(_camera_preview,Rect2(0,y,480,1),Color(1,1,1,0.18),0)
	_label(content,"9:16     OROM",Rect2(145,55,222,35),17,Color.WHITE,true)
	_button(content,"☼",Rect2(20,55,65,40),func():phone.toggle_flashlight(),Color.TRANSPARENT,25,Color.WHITE)
	_record_label=_label(content,"",Rect2(80,108,320,42),20,Color.WHITE,true)
	for i in 3:
		var mode: String = ["portrait","photo","video"][i]
		var title: String = ["ПОРТРЕТ","АКС","ВИДЕО"][i]
		_button(content,title,Rect2(14+i*153,756,146,52),func():phone.set_camera_mode(mode); open_app("camera"),Color("334b65") if phone.camera_mode==mode else Color.TRANSPARENT,18,Color.WHITE)
	_camera_record=_button(content,"■" if phone.recording else "●",Rect2(194,829,92,92),func():phone.shutter(),Color("f9fafb"),51,Color("e25b62") if phone.camera_mode=="video" else Color("f9fafb"))
	_camera_record.add_theme_stylebox_override("normal",_style(Color("f9fafb"),46,Color("a2a9b2")))
	_camera_record.add_theme_stylebox_override("pressed",_style(Color("bccbd5"),46))
	_button(content,"▧",Rect2(45,844,67,67),func():open_app("gallery"),Color("414852"),31,Color.WHITE)
	_button(content,"↻",Rect2(368,844,67,67),func():phone.switch_lens(),Color("414852"),32,Color.WHITE)
	_label(content,"Кашед: нигоҳ • видео бе садо",Rect2(50,915,380,26),15,Color("bcc5d2"),true)

func _camera_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag: phone.aim_camera(event.relative)
	elif event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT: phone.aim_camera(event.relative)

func recording_changed() -> void:
	if current_app=="camera":
		_camera_record.text="■" if phone.recording else "●"
		_camera_record.add_theme_color_override("font_color",Color("e25b62") if phone.camera_mode=="video" else Color("f9fafb"))

func _gallery() -> void:
	var count: int=phone.store.media.size()
	_label(content,"%d файл · %.1f / 96 МиБ"%[count,phone.store.storage_bytes()/1048576.0],Rect2(27,127,426,45),19,Color("bbc7d5"))
	if count==0:
		_paragraph(content,"Аксу наворҳои аз ҷаҳони бозӣ гирифтаатон дар ин ҷо мемонанд.",Rect2(52,319,376,180),25,Color("d9e1eb"))
		_button(content,"Камераро кушоед",Rect2(60,543,360,66),func():open_app("camera"),Color("344c66"),23,Color.WHITE)
		return
	var scroll:=ScrollContainer.new()
	scroll.position=Vector2(18,186); scroll.size=Vector2(444,741)
	content.add_child(scroll)
	var grid:=GridContainer.new(); grid.columns=3; grid.add_theme_constant_override("h_separation",7); grid.add_theme_constant_override("v_separation",7)
	scroll.add_child(grid)
	for item in phone.store.media:
		var button:=TextureButton.new()
		button.custom_minimum_size=Vector2(140,177); button.ignore_texture_size=true
		button.stretch_mode=TextureButton.STRETCH_KEEP_ASPECT_COVERED
		button.texture_normal=phone.media_thumbnail(item)
		grid.add_child(button)
		button.pressed.connect(func():_show_media(item))
		if item.type=="video": _label(button,"▷",Rect2(46,57,50,50),34,Color.WHITE,true)

func _show_media(item: Dictionary) -> void:
	_app_base("gallery",true)
	_media_picture=TextureRect.new(); _media_picture.position=Vector2(0,157); _media_picture.size=Vector2(480,624)
	_media_picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; _media_picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_media_picture.mouse_filter=Control.MOUSE_FILTER_IGNORE; content.add_child(_media_picture)
	_media_picture.texture=phone.media_thumbnail(item,true)
	_label(content,str(item.get("world_time",""))+"  ·  "+str(item.get("title","Сарбанд")),Rect2(25,124,430,32),18,Color("c3cbd6"),true)
	if item.type=="video":
		_video_play=_button(content,"▷ Пахш",Rect2(25,798,212,60),func():phone.gallery_toggle(item),Color("344c66"),22,Color.WHITE)
		_video_progress=_label(content,"Видеои хомӯш",Rect2(35,866,400,36),17,Color("b7c8da"),true)
	else:
		_button(content,"Ба рӯйхат",Rect2(25,798,212,60),func():open_app("gallery"),Color("344c66"),22,Color.WHITE)
	_button(content,"Ҳазф",Rect2(254,798,201,60),func():_confirm_delete(item),Color("613e4a"),22,Color.WHITE)

func _confirm_delete(item: Dictionary) -> void:
	var card:=_panel(chrome,Rect2(25,314,430,270),Color("243446"),24)
	card.mouse_filter=Control.MOUSE_FILTER_STOP
	_paragraph(card,"Ин файл аз галереяи дохили бозӣ ҳазф шавад?",Rect2(25,16,380,130),25,Color.WHITE)
	_button(card,"Бекор",Rect2(22,173,181,65),func():card.queue_free(),Color("3f5268"),23,Color.WHITE)
	_button(card,"Ҳазф",Rect2(226,173,181,65),func():phone.store.delete_media(item.file); open_app("gallery"),Color("9f4c63"),23,Color.WHITE)

func _maps() -> void:
	if is_instance_valid(phone.district_world):
		_district_map=DistrictMap.new()
		_district_map.position=Vector2(15,128)
		_district_map.size=Vector2(450,650)
		content.add_child(_district_map)
		_district_map.setup(phone.district_world,phone.player)
		_map_distance=_paragraph(content,_district_map.distance_text(),Rect2(25,804,430,90),24)
		return
	_map=MapView.new(); _map.position=Vector2(0,128); _map.size=Vector2(480,668)
	content.add_child(_map)
	_map.selected.connect(func(_id:String):_update_map())
	_map.bind_overlay(_button(content,"+",Rect2(393,151,65,62),func():_map.zoom_button(1.3),Color.WHITE,32))
	_map.bind_overlay(_button(content,"−",Rect2(393,222,65,62),func():_map.zoom_button(1.0/1.3),Color.WHITE,32))
	var plan_button := _button(content,"Нақша",Rect2(153,707,172,62),_toggle_town_plan,Color("e0eee5"),20)
	_map.bind_overlay(plan_button)
	plan_button.name="ChashmasorPlanButton"
	_map.bind_overlay(_button(content,"Ҳама",Rect2(20,707,110,62),func():_map.leave_town_plan();_map.follow=false;_map.center=Vector2(0,1000);_map.set_zoom(.30);_update_map(),Color.WHITE,20))
	_map.bind_overlay(_button(content,"◎",Rect2(393,707,65,62),func():_map.leave_town_plan();_map.follow=true;_update_map(),Color.WHITE,32))
	_map_distance=_paragraph(content,"Ҷойеро интихоб кунед.",Rect2(25,805,430,62),21)
	_button(content,"Соҳил",Rect2(20,882,137,51),func():_map.leave_town_plan();_map.destination="beach";_update_map(),Color("e2eaf4"),18)
	_button(content,"Меҳмонхона",Rect2(167,882,147,51),func():_map.leave_town_plan();_map.destination="lodge0";_update_map(),Color("e2eaf4"),18)
	_button(content,"Мошин",Rect2(324,882,137,51),func():_map.leave_town_plan();_map.destination="vehicle";_update_map(),Color("e2eaf4"),18)
	if is_instance_valid(phone.products) and not phone.products.fleet.is_empty():
		_button(content,"Мошинҳо",Rect2(211,61,174,56),func(): VehicleDirectory.new().open(self),Color("d9efe7"),21)
	var shared:Variant=phone.take_map_focus()
	if shared is Vector3:
		_map.follow=false;_map.center=Vector2(shared.x,shared.z);_map.destination="shared"
	_update_map()

func _toggle_town_plan() -> void:
	if not is_instance_valid(_map): return
	_map.toggle_town_plan()
	_update_map()

func _update_map() -> void:
	if is_instance_valid(_district_map) and not _district_map.is_queued_for_deletion() and current_app=="maps":
		_district_map.queue_redraw()
		_map_distance.text=_district_map.distance_text()
		return
	if not is_instance_valid(_map): return
	var places: Array[Dictionary]=phone.map_points()
	VehicleDirectory.resolve_owner(phone,_map,places)
	_map.update_world(phone.player.global_position,float(phone.player.get("yaw") if phone.player.get("yaw")!=null else 0),places)
	var plan_button := content.get_node_or_null("ChashmasorPlanButton") as Button
	if is_instance_valid(plan_button):
		plan_button.text="Харита" if _map.plan_mode else "Нақша"
	if _map.plan_mode:
		var item: Dictionary=_map.plan_selection
		if item.is_empty():
			_map_distance.text="Ба ҷой ламс кунед.\nХати канда: қитъаи холӣ."
		elif item.status=="reserved":
			_map_distance.text="Захира: %s\nҲоло бино нест."%str(item.name).trim_prefix("Қитъаи захиравӣ: ")
		else:
			_map_distance.text="%s\nМакони мавҷуд."%item.name
		return
	_map_distance.text="Харитаи ҷаҳони OROM · кашед / наздик кунед"
	for point in places:
		if point.id==_map.destination:
			if point.get("kind") in MapView.CIVIC_KINDS:
				# Measure the displayed pedestrian route to the real doorway.
				# A diagonal through another building is not a walking distance.
				var path: Array[Vector3] = _map._civic_path(point)
				var distance := 0.0
				for i in range(1,path.size()):
					distance += path[i-1].distance_to(path[i])
				var approach := "то пандус пиёда." if point.kind in ["public_reception","hospital"] else "то даромад пиёда."
				_map_distance.text = "%s · %.0f м\nЧашмасор · %s" % [point.name, distance, approach]
				break
			if _map.is_town_plot(str(point.id)):
				var path: Array[Vector3]=_map.planned_gate_route(point)
				var distance := 0.0
				for i in range(1,path.size()):
					distance+=path[i-1].distance_to(path[i])
				_map_distance.text="%s · %.0f м\nЧашмасор · то дарвоза пиёда."%[point.name,distance]
				break
			var position: Vector3=point.position
			_map_distance.text="%s · %.0f м\n%s"%[point.name,phone.player.global_position.distance_to(position),"Роҳи мошин; масофаи охир то даромад пиёда." if position.z>216 or phone.player.global_position.z>216 else "Самти мустақим; роҳро худ интихоб кунед."]
			break

func _companion() -> void:
	if phone.rural_life==null:
		_paragraph(content,"Ҷаҳон омода шуда истодааст.",Rect2(26,150,420,80))
		return
	var lives: Node=phone.rural_life
	_panel(content,Rect2(24,145,432,188),Color("e0eee5"),24)
	_label(content,"Ҳамроҳи шумо",Rect2(44,160,390,45),27)
	_label(content,"Нон · %d порча"%int(lives.inventory.bread),Rect2(44,210,230,44),23)
	var eat:=_button(content,"Нон хӯрдан",Rect2(44,266,230,47),func():
		var result: Dictionary=phone.products.eat_rural_food()
		notify(str(result.get("text","")))
		# Host consumption is synchronous too; only a guest waits for its RPC.
		if not phone.products._client():open_app("companion"),Color.WHITE,20)
	eat.disabled=int(lives.inventory.bread)<=0
	_label(content,"Деҳаҳо",Rect2(28,355,420,48),28)
	var row:=0
	for id in ["bogiston","chashmasor"]:
		var status: Dictionary=lives.service_status(id)
		_panel(content,Rect2(24,416+row*142,432,126),Color.WHITE,22)
		_label(content,"Боғистон" if id=="bogiston" else "Чашмасор",Rect2(43,427+row*142,390,37),24)
		_paragraph(content,("Хизмат кушода аст" if bool(status.get("open",false)) else "Ҳоло хизмат баста аст")+" · "+str(status.get("hours","")),Rect2(43,469+row*142,300,55),17)
		_button(content,"◎",Rect2(374,456+row*142,57,57),func():open_app("maps");_map.destination=id;_map.follow=false;_map.center=lives.sites[id].center;_map.set_zoom(2.5);_update_map(),Color("e8f0f3"),25)
		row+=1
	var familiar:=0
	for record in lives.records.values():
		if int(record.encounters)>0:familiar+=1
	var relationships: String="Муносибатҳо ҳангоми суҳбат нишон дода мешаванд." if phone.products._client() else "Дар деҳаҳо %d нафар шуморо мешиносанд. Суҳбат ва рафторатон дар хотираи онҳо мемонад."%familiar
	_paragraph(content,relationships,Rect2(28,723,424,93),20)
	_button(content,"Нигоҳ доштани лаҳза",Rect2(28,844,424,57),func():
		var saver: Node=phone.products.game.world_save
		var status: Error=saver.save_now()
		notify("Лаҳза нигоҳ дошта шуд." if status==OK else "Дар ин ҳолат сабти маҳаллӣ дастрас нест."),Color("dfece4"),21)

func _weather() -> void:
	_weather_widget(Rect2(25,140,430,233))
	if phone.is_district():
		_paragraph(content,"Ҳолати обу ҳаво дар ҳамин лаҳза нишон дода мешавад.",Rect2(34,411,408,68),23,INK)
		_paragraph(content,"Пешгӯии соатбайъ барои ин харита дастрас нест.",Rect2(34,504,408,104),21,Color("6c7a92"))
		return
	if phone.climate==null:
		_paragraph(content,"Пешгӯӣ дастрас нест.",Rect2(34,411,408,79),24,INK)
		return
	var state: Dictionary=phone.conditions()
	_label(content,"Пешгӯии ҳамин ҷаҳон",Rect2(28,397,422,53),25)
	for i in 4:
		var future: Dictionary=phone.climate.forecast(float(i+1))
		var row:=_panel(content,Rect2(25,467+i*87,430,75),Color.WHITE,20)
		_label(row,phone.format_time(future.hour),Rect2(16,6,88,57),23)
		_label(row,"%d°"%roundi(future.temperature),Rect2(114,6,64,57),28)
		_label(row,str(future.description),Rect2(190,2,224,35),19)
		_label(row,"Борон %d%% · шамол %.1f м/с"%[roundi(future.rain*100),future.wind*12],Rect2(190,35,224,28),14,Color("7a8798"))
	_label(content,"Шамол %.1f м/с  ·  туман %d%%"%[state.wind*12,roundi(state.fog*100)],Rect2(26,833,428,49),21)
	_label(content,"1 дақиқаи воқеӣ = 1 соати бозӣ",Rect2(26,886,428,35),17,Color("7a8798"))

func _music() -> void:
	_panel(content,Rect2(107,153,266,266),Color("e8dce8"),37)
	_label(content,"♫",Rect2(107,153,266,246),135,Color("b56b94"),true)
	_label(content,phone.music_title(),Rect2(28,447,424,59),29,INK,true)
	_label(content,"Оҳангҳои аслии OROM · офлайн",Rect2(28,504,424,40),19,Color("7d8095"),true)
	_music_progress=_label(content,"",Rect2(50,560,380,39),19,Color("657b91"),true)
	_button(content,"‹",Rect2(75,626,82,72),func():phone.music_next(-1);open_app("music"),Color("e6e7f1"),42)
	_music_play=_button(content,"Ⅱ" if phone.music_playing() else "▷",Rect2(189,613,102,96),func():phone.toggle_music();_music_play.text="Ⅱ" if phone.music_playing() else "▷",Color("e1c4df"),39)
	_button(content,"›",Rect2(323,626,82,72),func():phone.music_next(1);open_app("music"),Color("e6e7f1"),42)
	for i in phone.music_tracks.size():
		_button(content,phone.music_tracks[i].title,Rect2(27,750+i*57,426,49),func():phone.music_select(i);open_app("music"),Color.WHITE,20)

func _settings() -> void:
	var scroll:=ScrollContainer.new(); scroll.position=Vector2(23,134); scroll.size=Vector2(434,798); content.add_child(scroll)
	var box:=VBoxContainer.new(); box.custom_minimum_size=Vector2(420,0); box.add_theme_constant_override("separation",13); scroll.add_child(box)
	_setting_title(box,"Экран ва садо")
	_setting_slider(box,"Равшанӣ",float(phone.store.settings.brightness),0.2,phone.set_brightness)
	_setting_slider(box,"Мусиқӣ",float(phone.store.settings.volume),0.0,phone.set_volume)
	_setting_button(box,"Хомӯш кардани экран",func():phone.set_screen(false))
	if phone.is_district():
		_setting_title(box,"Бозӣ бо дӯст")
		_setting_button(box,"Тамосҳои бозӣ",func():open_app("contacts"))
	else:
		_setting_title(box,"Дӯстон дар Wi-Fi / Hotspot")
		var info:=Label.new(); info.custom_minimum_size=Vector2(413,76);info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		info.text=phone.lan_status_text();info.add_theme_font_size_override("font_size",19);box.add_child(info)
		var name:=LineEdit.new();name.placeholder_text="Номи шумо";name.text=str(phone.store.settings.display_name);name.custom_minimum_size=Vector2(415,56)
		name.add_theme_font_size_override("font_size",22);box.add_child(name)
		name.text_changed.connect(func(value:String):phone.store.settings.display_name=value.left(24);phone.store.save())
		_setting_button(box,"Кушодани ҷаҳон (Host)",func():phone.host_lan();open_app("settings"))
		var address:=LineEdit.new();address.placeholder_text="IP: 192.168.x.x";address.custom_minimum_size=Vector2(415,56);address.add_theme_font_size_override("font_size",22);box.add_child(address)
		_setting_button(box,"Пайваст шудан (Join)",func():phone.join_lan(address.text);open_app("settings"))
		_setting_button(box,"Қатъи пайвастшавӣ",func():phone.leave_lan();open_app("settings"))
		_setting_button(box,"Ҷойгиршавӣ: "+("муштарак" if phone.sharing_location() else "махфӣ"),func():phone.toggle_location_sharing();open_app("settings"))
	_setting_title(box,"Галерея ва маълумот")
	_setting_button(box,"Галерея · %.1f / 96 МиБ"%(phone.store.storage_bytes()/1048576.0),func():open_app("gallery"))
	var notice:=Label.new();notice.custom_minimum_size=Vector2(413,132);notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice.text="Телефони симулятсионии OROM. Барномаҳо дар дохили бозӣ кор мекунанд. Харита GPS-и воқеӣ нест. Зангҳо танҳо ба дӯстон дар LAN."
	notice.add_theme_font_size_override("font_size",17);box.add_child(notice)

func _setting_title(box: VBoxContainer, title: String) -> void:
	var label:=Label.new();label.text=title;label.custom_minimum_size=Vector2(415,47);label.add_theme_font_size_override("font_size",22);label.add_theme_color_override("font_color",Color("6d7e97"));box.add_child(label)

func _setting_slider(box: VBoxContainer, title: String, value: float, minimum: float, change: Callable) -> void:
	_setting_title(box,title)
	var slider:=HSlider.new();slider.custom_minimum_size=Vector2(400,42);slider.min_value=minimum;slider.max_value=1;slider.step=0.02;slider.value=value;box.add_child(slider);slider.value_changed.connect(change)

func _setting_button(box: VBoxContainer, title: String, action: Callable) -> void:
	var button:=_button(box,title,Rect2(0,0,415,62),action,Color.WHITE,21)
	button.custom_minimum_size=Vector2(415,62)

func _clock() -> void:
	var current:=_label(content,phone.world_time(),Rect2(25,170,430,120),79,INK,true)
	_clock_fields.append(current)
	_label(content,"Соати дохили бозӣ",Rect2(25,300,430,50),22,Color("75849b"),true)
	_panel(content,Rect2(27,421,426,302),Color.WHITE,28)
	_label(content,"Сониясанҷ · вақти фаъол",Rect2(48,445,384,44),23,INK,true)
	_stopwatch_label=_label(content,"",Rect2(45,506,390,89),52,INK,true)
	_button(content,"Таваққуф" if _stopwatch_running else "Оғоз",Rect2(48,620,181,65),func():_stopwatch_running=not _stopwatch_running;open_app("clock"),Color("dde8f7"),23)
	_button(content,"Аз нав",Rect2(250,620,181,65),func():_stopwatch=0;_stopwatch_running=false;open_app("clock"),Color("ecebf3"),23)
	_paragraph(content,"Ҳангоми пасзамина ё таваққуфи бозӣ сониясанҷ пеш намеравад.",Rect2(43,772,394,112),21,Color("7b8395"))

func _calculator() -> void:
	_calc_display=_label(content,_calc_expression if not _calc_expression.is_empty() else "0",Rect2(25,160,430,110),46,INK)
	_calc_display.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_calc_display.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var keys: Array[String]=["C","(",")","⌫","7","8","9","÷","4","5","6","×","1","2","3","−","0",".","=","+"]
	for i in keys.size():
		var key:=keys[i]
		_button(content,key,Rect2(25+(i%4)*111,322+(i/4)*117,99,99),func():_calc_key(key),Color("dce9f4") if key in ["÷","×","−","+","="] else Color.WHITE,32)

func _calc_key(key: String) -> void:
	if key=="C": _calc_expression=""
	elif key=="⌫": _calc_expression=_calc_expression.left(maxi(0,_calc_expression.length()-1))
	elif key=="=":
		var expression:=Expression.new()
		var sanitized:=_calc_expression.replace("÷","/").replace("×","*").replace("−","-")
		if expression.parse(sanitized)!=OK: notify("Ифода нопурра аст.");return
		var value:Variant=expression.execute([],null,false)
		if expression.has_execute_failed() or (value is float and not is_finite(value)): notify("Ҳисоб имконнопазир аст.");return
		_calc_expression=str(value);_calc_just_evaluated=true
	else:
		if _calc_just_evaluated and key.is_valid_int(): _calc_expression=""
		_calc_just_evaluated=false
		if _calc_expression.length()<28:_calc_expression+=key
	_calc_display.text=_calc_expression if not _calc_expression.is_empty() else "0"

func _notes() -> void:
	_note_editor=TextEdit.new();_note_editor.position=Vector2(27,150);_note_editor.size=Vector2(426,704)
	_note_editor.placeholder_text="Фикр ё хотираи соҳилро нависед…";_note_editor.text=str(phone.store.settings.note)
	_note_editor.add_theme_font_size_override("font_size",25);_note_editor.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	content.add_child(_note_editor)
	_note_editor.text_changed.connect(func():
		if _note_editor.text.length()>4000:_note_editor.text=_note_editor.text.left(4000)
		phone.store.settings.note=_note_editor.text;phone.queue_save())
	_label(content,"Худкор дар ҳамин дастгоҳ нигоҳ дошта мешавад.",Rect2(28,871,423,52),17,Color("79869c"),true)

func _store() -> void:
	_paragraph(content,"Барномаҳои хурди офлайн барои телефони OROM. Насби Android ё ҳисоби беруна лозим нест.",Rect2(27,137,426,132),23,Color("6c7a92"))
	var ids: Array[String]=["calculator","notes","flashlight","memory","breathing"]
	var summaries: Array[String]=["Ҳисоби рӯзмарра","Хотираҳои нигоҳдошта","Нури воқеӣ дар ҷаҳон","Бозии ёфтани ҷуфтҳо","Ритми ороми нафас"]
	for i in ids.size():
		var id:=ids[i]
		var card:=_panel(content,Rect2(25,297+i*124,430,109),Color.WHITE,23)
		_icon(card,id,Vector2(10,14),false,func():
			if phone.store.installed(id):open_app(id))
		_label(card,APPS[id].name,Rect2(101,7,200,41),23)
		_label(card,summaries[i],Rect2(101,47,210,36),16,Color("8391a6"))
		_button(card,"−" if phone.store.installed(id) else "+",Rect2(341,29,65,52),func():phone.store.install(id,not phone.store.installed(id));open_app("store"),Color("e5e4f4"),31)

func _flashlight() -> void:
	_label(content,"☼",Rect2(70,199,340,235),161,Color("e7bb6e") if phone.flashlight_enabled else Color("aeb7c8"),true)
	_paragraph(content,"Чароғ воқеан рӯ ба пеши телефон равшан мекунад.",Rect2(65,454,350,118),26,INK)
	_button(content,"Хомӯш" if phone.flashlight_enabled else "Равшан",Rect2(85,631,310,85),func():phone.toggle_flashlight();open_app("flashlight"),Color("dce7f1"),29)

func _contacts() -> void:
	if phone.is_district():
		_district_contacts(false)
		return
	var peers: Array[Dictionary]=phone.contacts()
	if peers.is_empty():
		_paragraph(content,"Дӯсти пайвастшуда нест. Аз Танзимот ҷаҳон кушоед ё бо IP-и маҳаллӣ ҳамроҳ шавед.",Rect2(43,235,394,250),27)
		_button(content,"Wi-Fi / LAN",Rect2(65,561,350,68),func():open_app("settings"),Color("dce7f5"),25)
		return
	for i in peers.size():
		var peer: Dictionary=peers[i]
		var card:=_panel(content,Rect2(25,151+i*140,430,121),Color.WHITE,23)
		_label(card,str(peer.name),Rect2(20,4,389,48),26)
		_button(card,"Паём",Rect2(19,60,119,45),func():_conversation_id=int(peer.peer_id);open_app("messages"),Color("e5eef7"),20)
		_button(card,"Занг",Rect2(154,60,119,45),func():phone.call_peer(int(peer.peer_id));open_app("phone"),Color("dfeee5"),20)
		_button(card,"◎",Rect2(289,60,119,45),func():phone.share_location(int(peer.peer_id)),Color("f0e9db"),25)

func _messages() -> void:
	if phone.is_district():
		_paragraph(content,"Дар Ёзғанд–Панҷ ҳоло бо занги овозӣ суҳбат кардан мумкин аст.",Rect2(43,235,394,150),24)
		_button(content,"Кушодани Зангҳо",Rect2(60,440,360,67),func():open_app("phone"),Color("dcebe4"),22)
		return
	if _conversation_id==0:
		var peers: Array[Dictionary]=phone.contacts()
		if peers.is_empty():
			_paragraph(content,"Паёмҳо ба дӯстони воқеан пайвастшудаи LAN мерасанд. Таърихи маҳаллӣ нигоҳ дошта мешавад.",Rect2(40,210,400,200),26)
			_button(content,"Дӯстон / пайвастшавӣ",Rect2(45,470,390,67),func():open_app("settings"),Color("e1eaf7"),24)
		for i in peers.size():
			var peer: Dictionary=peers[i]
			_button(content,str(peer.name)+"  ›",Rect2(25,151+i*89,430,73),func():_conversation_id=int(peer.peer_id);open_app("messages"),Color.WHITE,26)
		return
	_label(content,phone.peer_name(_conversation_id),Rect2(27,122,426,53),26)
	_chat_scroll=ScrollContainer.new();_chat_scroll.position=Vector2(23,193);_chat_scroll.size=Vector2(434,614);content.add_child(_chat_scroll)
	_chat_content=VBoxContainer.new();_chat_content.custom_minimum_size=Vector2(413,0);_chat_content.add_theme_constant_override("separation",13);_chat_scroll.add_child(_chat_content)
	_chat_rebuild()
	var input:=LineEdit.new();input.position=Vector2(23,828);input.size=Vector2(329,60);input.placeholder_text="Паёми шумо";input.max_length=500;input.add_theme_font_size_override("font_size",23);content.add_child(input)
	_button(content,"➤",Rect2(366,828,89,60),func():
		if phone.send_message(_conversation_id,input.text)==OK:input.text="";_chat_rebuild(),Color("b9d8f0"),31)
	_button(content,"◎  Фиристодани ҷойи ман",Rect2(45,900,390,39),func():phone.share_location(_conversation_id);_chat_rebuild(),Color.TRANSPARENT,18,Color("5088bc"))

func _chat_rebuild() -> void:
	if not is_instance_valid(_chat_content):return
	for child in _chat_content.get_children():_chat_content.remove_child(child);child.queue_free()
	for message in phone.conversation(_conversation_id):
		var text:=str(message.get("text",""))
		var timestamp:=Time.get_datetime_dict_from_unix_time(int(message.get("timestamp",0)))
		var label:=Label.new();label.custom_minimum_size=Vector2(413,70);label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.text=str(message.get("sender_name",""))+" · %02d:%02d\n"%[timestamp.hour,timestamp.minute]+text
		label.add_theme_font_size_override("font_size",21)
		label.add_theme_stylebox_override("normal",_style(Color("e1eaf6") if int(message.get("from",0))!=_conversation_id else Color.WHITE,18))
		_chat_content.add_child(label)
		if message.get("kind","")=="location":
			var location:Variant=message.get("location",null)
			var button:=_button(_chat_content,"◎ Дар харита",Rect2(0,0,413,43),func():phone.view_shared_location(location);open_app("maps"),Color("d9efe7"),19)
			button.custom_minimum_size=Vector2(413,43)
	await get_tree().process_frame
	if is_instance_valid(_chat_scroll):_chat_scroll.scroll_vertical=int(_chat_scroll.get_v_scroll_bar().max_value)

func _calls() -> void:
	if phone.is_district():
		_district_calls()
		return
	var state:String=phone.call_state()
	if state in ["incoming","outgoing","active"]:
		_label(content,phone.peer_name(phone.call_peer_id()),Rect2(40,218,400,88),39,INK,true)
		_label(content,{"incoming":"Занги воридотӣ","outgoing":"Даъват…","active":"Пайваст · овози LAN"}[state],Rect2(35,337,410,68),27,Color("74839a"),true)
		if state=="incoming":_button(content,"Қабул",Rect2(52,535,176,82),phone.accept_call,Color("b5e2c6"),27)
		_button(content,"Қатъ" if state!="incoming" else "Рад",Rect2(251 if state=="incoming" else 143,535,176,82),phone.end_call,Color("ecc4cc"),27)
	else:
		_button(content,"Тамосҳои LAN",Rect2(25,152,430,72),func():open_app("contacts"),Color("dcebe4"),25)
		_label(content,"Зангҳои охирин",Rect2(27,248,426,54),26)
		var history:Array[Dictionary]=phone.store.calls
		if history.is_empty():_paragraph(content,"Ҳоло занге нест. Рақамҳои берун аз бозӣ истифода намешаванд.",Rect2(43,359,394,158),25,Color("7b879c"))
		for i in mini(history.size(),7):
			var item:Dictionary=history[i]
			var state_text: String={"ended":"Анҷом ёфт","rejected":"Рад шуд","unavailable":"Дастрас нест","active":"Пайваст шуд","outgoing":"Баромад","incoming":"Воридотӣ"}.get(str(item.state),"Занг")
			_label(content,str(item.name)+"  ·  "+state_text,Rect2(29,321+i*76,422,66),22)

func _district_contacts(from_phone:bool) -> void:
	if phone.district_room_size()>=3:
		_paragraph(content,"Се бозигар пайвастанд. Дар наздикӣ метавонед суҳбат кунед. Занги телефонӣ ҳоло танҳо дар бозии дунафара кор мекунад.",Rect2(43,183,394,188),25)
		return
	if not phone.connected():
		var address: String=phone.district_host_address()
		if not address.is_empty():
			_paragraph(content,"Ҳуҷра кушода аст. Дӯстат метавонад ҳангоми бозии ту аз ҳамон Wi-Fi ҳамроҳ шавад.",Rect2(43,183,394,162),25)
			_label(content,address,Rect2(43,355,394,66),31,INK,true).name="DistrictRoomAddress"
		else:
			_paragraph(content,"Ҳамроҳи пайвастшуда нест. Барои занг аз менюи асосӣ «Бо дӯст бозӣ кардан»-ро интихоб кунед.",Rect2(43,183,394,156),25)
		return
	_panel(content,Rect2(25,163,430,270),Color.WHITE,25)
	_label(content,"Дӯсти бозӣ",Rect2(48,178,383,65),32)
	_district_ping=_label(content,"",Rect2(49,250,379,58),22,Color("566e84"))
	var action := "Занг задан" if phone.call_state()=="idle" else "Ба занг гузаштан"
	_button(content,action,Rect2(48,327,384,78),_district_dial,Color("c9e9d5"),25).name="DistrictPhoneDial" if from_phone else "DistrictContactDial"
	_refresh_district_latency()

func _district_dial() -> void:
	if phone.call_state()=="idle":phone.call_peer(1)
	open_app.call_deferred("phone")

func _district_calls() -> void:
	var state:String=phone.call_state()
	if state=="idle":
		_district_contacts(true)
	else:
		_panel(content,Rect2(25,164,430,485),Color.WHITE,27)
		_label(content,"Дӯсти бозӣ",Rect2(38,210,404,73),37,INK,true)
		var labels := {"incoming":"Занги воридотӣ","outgoing":"Занг рафта истодааст…","active":"Занги овозӣ · Wi-Fi"}
		_label(content,str(labels.get(state,"Занг")),Rect2(36,299,408,65),26,Color("566e84"),true)
		_district_ping=_label(content,"",Rect2(40,380,400,52),22,Color("566e84"),true)
		if state=="incoming":
			_button(content,"Қабул",Rect2(44,510,176,80),_take_district_call,Color("c9e9d5"),26).name="DistrictPhoneAnswer"
			_button(content,"Рад",Rect2(260,510,176,80),phone.end_call,Color("f3cbd0"),26).name="DistrictPhoneReject"
		elif state=="outgoing":
			_button(content,"Бекор кардан",Rect2(57,547,366,74),phone.end_call,Color("f3cbd0"),24).name="DistrictPhoneEnd"
		else:
			# The screen is normally hidden when the player moves the phone
			# to their ear; controls then belong to the gameplay call card.
			_label(content,"Телефон назди гӯш аст",Rect2(40,501,400,69),24,Color("566e84"),true)
		_refresh_district_latency()
	if not phone.district_voice_status.is_empty():
		_paragraph(content,phone.district_voice_status,Rect2(43,680,394,143),21,Color("53697b"))

func _take_district_call() -> void:
	if current_app=="phone" and phone.is_open and phone.focus_mode and phone.screen_on and is_visible_in_tree():
		phone.accept_call()

func _refresh_district_latency() -> void:
	if not is_instance_valid(_district_ping):return
	var ms:int=phone.district_ping()
	_district_ping.name="DistrictPhonePing"
	_district_ping.text=("Таъхир: %d мс" % ms) if ms>=0 else "Таъхир чен мешавад…"

func _memory() -> void:
	_memory_cards.clear()
	if _memory_deck.is_empty():
		for i in 6:_memory_deck.append(i);_memory_deck.append(i)
		_memory_deck.shuffle()
	_memory_label=_label(content,"Ҷуфтҳои якхеларо ёбед",Rect2(25,143,430,63),26,INK,true)
	if _memory_turns>0:_memory_label.text="%d / 6 ҷуфт · %d кӯшиш"%[_memory_found.size()/2,_memory_turns]
	for i in 12:
		var card:=_button(content,"?",Rect2(28+(i%3)*148,244+(i/3)*131,129,112),func():_memory_flip(i),Color("e2d6ee"),44)
		_memory_cards.append(card)
		if i in _memory_found or i in _memory_open:card.text=["☀","♫","✿","⌂","☾","♧"][_memory_deck[i]]
		card.disabled=i in _memory_found
	_button(content,"Аз нав",Rect2(93,810,294,66),_memory_reset,Color.WHITE,26)

func _memory_reset() -> void:
	# An older mismatch timer owns only its original round. Restarting must
	# invalidate it before a new pair can be selected on the rebuilt screen.
	_memory_generation+=1
	_memory_cancel_timer()
	_memory_deck.clear();_memory_found.clear();_memory_open.clear();_memory_turns=0
	open_app("memory")

func _memory_flip(index: int) -> void:
	if current_app!="memory" or index<0 or index>=_memory_cards.size() or index>=_memory_deck.size():return
	if _memory_open.size()>=2 or index in _memory_open or index in _memory_found:return
	_memory_cards[index].text=["☀","♫","✿","⌂","☾","♧"][_memory_deck[index]]
	_memory_open.append(index)
	if _memory_open.size()!=2:return
	_memory_turns+=1
	if _memory_deck[_memory_open[0]]==_memory_deck[_memory_open[1]]:
		_memory_found.append_array(_memory_open)
		_memory_open.clear()
		_memory_label.text="%d / 6 ҷуфт · %d кӯшиш"%[_memory_found.size()/2,_memory_turns]
		return
	_memory_generation+=1
	var generation:=_memory_generation
	var pending:Array[int]=_memory_open.duplicate()
	# A child owns the delay so destroying this UI also destroys its callback.
	# Keep the original0.85s idle delay and always-processing policy.
	var timer:=Timer.new()
	timer.one_shot=true
	timer.process_mode=Node.PROCESS_MODE_ALWAYS
	timer.process_callback=Timer.TIMER_PROCESS_IDLE
	add_child(timer);_memory_timer=timer
	timer.timeout.connect(_memory_finish_mismatch.bind(timer,generation,pending),CONNECT_ONE_SHOT)
	timer.start(0.85)

func _memory_finish_mismatch(timer: Timer, generation: int, pending: Array[int]) -> void:
	if _memory_timer==timer:_memory_timer=null
	timer.queue_free()
	if generation!=_memory_generation or _memory_open!=pending:return
	if current_app=="memory":
		for id in pending:
			if id<_memory_cards.size() and is_instance_valid(_memory_cards[id]):_memory_cards[id].text="?"
	_memory_open.clear()

func _memory_cancel_timer() -> void:
	if is_instance_valid(_memory_timer):
		_memory_timer.stop()
		_memory_timer.queue_free()
	_memory_timer=null

func _exit_tree() -> void:
	_memory_generation+=1
	_memory_cancel_timer()

func _breathing_app() -> void:
	_breath_orb=_panel(content,Rect2(114,238,252,252),Color("b3dfd2"),126)
	_breath_orb.pivot_offset=Vector2(126,126)
	_breath_label=_label(content,"Як лаҳза оромӣ",Rect2(25,558,430,96),31,INK,true)
	_button(content,"Таваққуф" if _breathing else "Оғоз",Rect2(99,741,282,73),func():_breathing=not _breathing;open_app("breathing"),Color("e0eee9"),27)
	_label(content,"Ритми ихтиёрӣ · бе ҳисобу ҳадаф",Rect2(29,855,422,61),19,Color("748f88"),true)

func active_tick(delta: float) -> void:
	if _stopwatch_running:_stopwatch+=delta
	if _breathing:_breath_seconds+=delta

func live_tick(delta: float) -> void:
	if _toast_seconds>0:
		_toast_seconds-=delta
		if _toast_seconds<=0 and is_instance_valid(toast):toast.visible=false
	if is_instance_valid(_breath_orb):
		var phase:=fposmod(_breath_seconds,10.0)
		var scale_value:=0.70+0.30*sin(PI*minf(phase,10.0)/10.0)
		_breath_orb.scale=Vector2.ONE*scale_value if _breathing else Vector2.ONE*0.75
		_breath_label.text=("Оҳиста нафас гиред" if phase<5 else "Оҳиста нафас бароред") if _breathing else "Як лаҳза оромӣ"
	_live_clock+=delta
	if _live_clock>0.25:_live_clock=0;_refresh_live()
	if is_instance_valid(_media_picture) and is_instance_valid(_video_play):
		if phone.gallery_texture()!=null:_media_picture.texture=phone.gallery_texture()
		_video_play.text="Ⅱ Таваққуф" if phone.gallery_is_playing() else "▷ Пахш"
		_video_progress.text="%.1f с · бе садо"%phone.gallery_seconds()

func _refresh_live() -> void:
	if is_instance_valid(_district_weather_label):
		var status: String = phone.district_weather_text()
		if _district_weather_label.text != status: _district_weather_label.text = status
	if is_instance_valid(_fleet_page): _fleet_page.refresh()
	if is_instance_valid(_car_order_status) and is_instance_valid(phone.district_order_fleet) and phone.district_order_fleet.orders!=null:
		_car_order_status.text=phone.district_order_fleet.orders.status
	if is_instance_valid(status_time):status_time.text=phone.world_time()
	if is_instance_valid(status_battery):status_battery.text=phone.battery_text()
	if is_instance_valid(status_connection):status_connection.text=_connection_caption()
	_refresh_district_latency()
	for field in _clock_fields:
		if is_instance_valid(field):field.text=phone.world_time()
	for field in _battery_fields:
		if is_instance_valid(field):field.text=phone.battery_text()
	for fields in _weather_fields:
		var state:Dictionary=phone.conditions()
		fields.temperature.text="%d°"%roundi(state.temperature)
		fields.description.text=str(state.description)
		fields.symbol.text="☂" if state.rain>0.05 else ("☾" if state.night else "☀")
	_update_map()
	if is_instance_valid(_stopwatch_label):_stopwatch_label.text="%02d:%02d.%d"%[int(_stopwatch)/60,int(_stopwatch)%60,int(_stopwatch*10)%10]
	if is_instance_valid(_record_label):_record_label.text="●  %.1f / 12 с"%phone.record_seconds if phone.recording else ""
	if is_instance_valid(_music_play):
		_music_play.text="Ⅱ" if phone.music_playing() else "▷"
		_music_progress.text="%02d:%02d / %02d:%02d"%[int(phone.music_position())/60,int(phone.music_position())%60,int(phone.music_length())/60,int(phone.music_length())%60]

func _connection_caption() -> String:
	if not phone.connected():return ""
	var ms:int=phone.district_ping()
	return ("%d мс" % ms) if ms>=0 else "LAN"

func network_changed() -> void:
	if current_app=="messages" and _conversation_id!=0:_chat_rebuild()
	elif current_app in ["phone","contacts","messages"]:open_app(current_app)
	_refresh_live()
