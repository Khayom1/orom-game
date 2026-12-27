extends Control
## Offline district title screen. Only the owner creates peers or loads the world.
signal solo_requested
signal continue_requested
signal friends_requested
signal code_host_requested
signal code_join_requested(code:String)
signal host_requested
signal join_requested(address: String)
signal back_requested
signal lobby_start_requested
signal settings_changed(values: Dictionary)

## Display brand is independent of the legacy application identity and user:// paths.
const DISPLAY_TITLE := "VEYLROAD"
# Original generated key art, never presented as a gameplay capture.
const SLIDE_CANDIDATES := [
	["res://assets/ui/cinema_art_panj.webp", "Бозори Панҷ"],
	["res://assets/ui/cinema_art_yozgand.webp", "Ёзғанд"],
	["res://assets/ui/cinema_art_highway.webp", "Роҳи Панҷ — Ёзғанд"],
	["res://assets/ui/cinema_art_night.webp", "Шоми Панҷ"],
	["res://assets/ui/cinema_art_school.webp", "Роҳи мактаб"],
	["res://assets/ui/cinema_art_garage.webp", "Устохонаи мошин"],
	["res://assets/ui/cinema_art_river.webp", "Заминҳои кишт"],
	["res://assets/ui/cinema_art_courtyard.webp", "Ҳавлии деҳа"],
	["res://assets/ui/cinema_art_town.webp", "Маркази Панҷ"],
	["res://assets/ui/cinema_art_rain.webp", "Роҳи боронӣ"],
]
const LOAD_PHASES := {
	"title": 0, "resources": 0, "world": 1, "terrain": 1, "route": 1,
	"homes": 2, "public_sites": 2, "exteriors": 2, "foliage": 2, "courtyards": 2,
	"valley": 2, "streets": 2, "approaches": 2, "undergrowth": 2, "village_details": 2,
	"orchard": 2, "world_built": 2, "spawn_area": 2, "spawn_life": 3,
	"spawn_light": 3, "spawn_view": 4, "view": 4, "ready": 4
}
const ICON_PATH := "res://assets/ui/veylroad_icon.png"
const MUSIC_PATH := "res://assets/audio/menu_theme.ogg"
# Original VEYLROAD identity: warm sunset accent against deep cinema blue.
# No other game's logo, artwork, typeface, audio or UI assets are embedded.
const INK := Color("#fff6ec")
const SOFT := Color("#d6cedb")
const GOLD := Color("#ffc18f")
const TEAL := Color("#211d30")
const DARK := Color("#100e1b")
const ACCENT := Color("#ff947d")
const ICONS := {
 "SoloButton":"res://assets/ui/menu_new.svg", "ContinueButton":"res://assets/ui/menu_play.svg", "NewGameButton":"res://assets/ui/menu_new.svg", "ConfirmNewGame":"res://assets/ui/menu_new.svg", "FriendButton":"res://assets/ui/menu_friends.svg", "SettingsButton":"res://assets/ui/menu_settings.svg",
 "MenuBack":"res://assets/ui/menu_back.svg", "SpawnPanj":"res://assets/ui/menu_pin.svg", "SpawnYozgand":"res://assets/ui/menu_pin.svg",
 "LobbyStartButton":"res://assets/ui/menu_play.svg", "CodeFriendButton":"res://assets/ui/menu_friends.svg"
}
const CONFIG := "user://district-start.cfg"
const RoomProtocol=preload("res://game/yozgand/district_room_protocol.gd")

var page := "home"
# Each new installation starts at Panj; changing this selects a new Solo start, not a teleport.
var solo_start := &"panj"
var _continue_available := false
var last_perf_sample := ""
var mobile_startup_profile := false
var recovering_startup := false
var diagnostic_mode:=false
var _values := {"audio_enabled": true, "master_volume": 1.0, "quality": 2, "solo_handbrake": false, "ultra_smaa": false}
var _card: PanelContainer
var _hero: VBoxContainer
var _body: VBoxContainer
var _hero_title: Label
var _hero_subtitle:Label
var _hero_rule:ColorRect
var _compact_brand: Label
var _showcase: Control
var _menu_wide := false
var _menu_music: AudioStreamPlayer
var _music_fade: Tween
var _music_focused := true
var _music_handoff := false
var _native_slides: Array[Texture2D] = []
var _slide_names: Array[String] = []
var _slide_back: TextureRect
var _slide_caption: Label
var _slide_index := 0
var _slide_order: Array[int] = []
var _slide_cursor := 0
var _pending_slide_index := -1
var _slide_time := 0.0
var _slide_fade := -1.0
var _loading_segments: HBoxContainer
var _loading_phase_label: Label
var loading_phase := ""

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
			"ultra_smaa": saved.get_value("menu", "ultra_smaa", false),
		})
	# A cancelled/killed cold start does not imply unsupported graphics.
	# Keep the saved profile; the existing Settings screen remains available.
	_build_art()
	# Full-screen artwork is the sole title stage; no live 3D showroom.
	_hero = VBoxContainer.new()
	_hero.name = "VeylroadBrand"
	_hero.mouse_filter = MOUSE_FILTER_IGNORE
	_hero.add_theme_constant_override("separation", 0)
	add_child(_hero)
	var brand_row := HBoxContainer.new()
	brand_row.mouse_filter = MOUSE_FILTER_IGNORE
	brand_row.add_theme_constant_override("separation", 12)
	_hero.add_child(brand_row)
	# The original square icon remains Android/desktop launch art. A clean
	# native wordmark avoids printing its tiny second logo inside the title.
	_hero_title = _label(brand_row, DISPLAY_TITLE, 74, INK)
	_hero_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hero_title.name = "VisibleGameTitle"
	_hero_title.add_theme_color_override("font_shadow_color", Color(0,0,0,0.42))
	_hero_title.add_theme_constant_override("shadow_offset_x", 2)
	_hero_title.add_theme_constant_override("shadow_offset_y", 4)
	_hero_subtitle=_label(_hero,"ПАНҶ     •     ЁЗҒАНД",14,GOLD)
	_hero_subtitle.add_theme_constant_override("outline_size",1)
	_hero_rule=ColorRect.new()
	_hero_rule.name="TitleAccentRule"
	_hero_rule.color=ACCENT
	_hero_rule.custom_minimum_size=Vector2(56,3)
	_hero_rule.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	_hero_rule.mouse_filter=MOUSE_FILTER_IGNORE
	_hero.add_child(_hero_rule)

	_card = PanelContainer.new()
	_card.name = "MenuCard"
	var panel := _style(Color("#101513e8"), Color("#7c796a85"), 14)
	panel.shadow_color = Color(0, 0, 0, 0.28)
	panel.shadow_size = 12
	panel.shadow_offset = Vector2(0, 5)
	_card.add_theme_stylebox_override("panel", panel)
	add_child(_card)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 18 if side in ["left","right"] else 14)
	_card.add_child(pad)
	_scroller = ScrollContainer.new()
	_scroller.name = "MobileMenuScroll"
	_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroller.scroll_deadzone = 14
	_scroller.follow_focus = true
	pad.add_child(_scroller)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_body.add_theme_constant_override("separation", 9)
	_scroller.add_child(_body)
	_build_menu_music()
	show_home()
	_fit()
	_apply_audio()
	settings_changed.emit(get_settings())

func _exit_tree() -> void:
	if is_instance_valid(_music_fade): _music_fade.kill()
	if is_instance_valid(_menu_music):
		_menu_music.stop()
		_menu_music.stream = null
	if is_instance_valid(_slide_back): _slide_back.texture = null
	_native_slides.clear()
	_slide_names.clear()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_music_focused = false
		_sync_menu_audio()
		_sync_showcase()
		if _volume_dirty: _save()
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_music_focused = true
		_sync_menu_audio()
		_sync_showcase()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		if is_visible_in_tree(): _music_handoff = false
		_sync_menu_audio()
		_sync_showcase()
		_sync_slide_memory()
	if what == NOTIFICATION_RESIZED and is_instance_valid(_card):
		_fit()

func _load_native_slides() -> void:
	_native_slides.clear()
	_slide_names.clear()
	# Only original VEYLROAD key art may occupy this slideshow.
	# Missing/unimported resources leave the neutral graphic background.
	for spec: Array in SLIDE_CANDIDATES:
		if ResourceLoader.exists(str(spec[0]), "Texture2D"):
			var tex := load(str(spec[0])) as Texture2D
			if tex != null:
				_native_slides.append(tex)
				_slide_names.append(str(spec[1]))
func _build_art() -> void:
	_load_native_slides()
	if _native_slides.is_empty():
		set_process(false)
		return
	_shuffle_slide_order()
	_slide_index = _slide_order[0]
	_slide_back = _art_layer("CinematicArtworkCurrent")
	_slide_back.texture = _native_slides[_slide_index]
	# A fixed contrast gradient keeps actual images visible without changing their content.
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.29, 0.56, 1.0])
	g.colors = PackedColorArray([Color(0.042,0.031,0.081,0.96), Color(0.045,0.035,0.081,0.76), Color(0.060,0.036,0.088,0.11),Color(0.08,0.03,0.055,0.03)])
	var wash := GradientTexture2D.new()
	wash.gradient = g
	wash.width = 256
	wash.height = 4
	wash.fill_from = Vector2(0,0)
	wash.fill_to = Vector2(1,0)
	var curtain := _art_layer("InterfaceContrast")
	curtain.stretch_mode = TextureRect.STRETCH_SCALE
	curtain.texture = wash
	# A single low-cost static sweep shades the bottom caption and car stage.
	var bottom_gradient:=Gradient.new()
	bottom_gradient.offsets=PackedFloat32Array([0.,.61,1.])
	bottom_gradient.colors=PackedColorArray([Color(0.04,0.025,0.065,0.),Color(0.04,0.025,0.065,0.),Color(0.04,0.025,0.065,.73)])
	var bottom:=GradientTexture2D.new()
	bottom.gradient=bottom_gradient;bottom.width=4;bottom.height=256
	bottom.fill_from=Vector2(0,0);bottom.fill_to=Vector2(0,1)
	var shade:=_art_layer("CinematicLowerShade")
	shade.stretch_mode=TextureRect.STRETCH_SCALE;shade.texture=bottom

	_slide_caption = Label.new()
	_slide_caption.name = "CinematicArtworkCaption"
	_slide_caption.mouse_filter = MOUSE_FILTER_IGNORE
	_slide_caption.add_theme_font_size_override("font_size", 16)
	_slide_caption.add_theme_color_override("font_color", Color("#f7f4ee"))
	_slide_caption.add_theme_color_override("font_shadow_color", Color(0,0,0,0.85))
	_slide_caption.add_theme_constant_override("shadow_offset_x",1)
	_slide_caption.add_theme_constant_override("shadow_offset_y",2)
	_slide_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_slide_caption)
	_slide_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_slide_caption.offset_left = -350
	_slide_caption.offset_right = -26
	_slide_caption.offset_top = -42
	_slide_caption.offset_bottom = -15
	_slide_caption.text = "Арт  ·  " + _slide_names[_slide_index]
	set_process(_native_slides.size() > 1)

func _art_layer(key: String) -> TextureRect:
	var art := TextureRect.new()
	art.name = key
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return art

func _sync_slide_memory() -> void:
	if not is_instance_valid(_slide_back): return
	if not is_visible_in_tree():
		_slide_back.texture = null
		_native_slides.clear()
		_slide_names.clear()
		set_process(false)
		return
	if _native_slides.is_empty():
		_load_native_slides()
		if _native_slides.is_empty():return
		_shuffle_slide_order()
		_slide_index = _slide_order[0]
		_slide_time = 0.0
		_slide_fade = -1.0
		_pending_slide_index = -1
		_slide_back.texture = _native_slides[_slide_index]
		_slide_back.modulate = Color.WHITE
		_slide_caption.text = "Арт  ·  " + _slide_names[_slide_index]
		set_process(_native_slides.size()>1)

func finish_showcase_io() -> void:
	# World startup must not issue a competing threaded request for the same
	# BMW resource while the optional studio is finishing its first load.
	if not is_instance_valid(_showcase): return
	_showcase.set_active(false,true)
	while is_inside_tree() and _showcase.has_pending_load():
		await get_tree().process_frame

# A shuffled bag shows every illustration once per cycle and never repeats
# the last image across bag boundaries. Randomness is title presentation only.
func _shuffle_slide_order(previous: int = -1) -> void:
	_slide_order.clear()
	for i in _native_slides.size(): _slide_order.append(i)
	_slide_order.shuffle()
	if _slide_order.size() > 1 and _slide_order[0] == previous:
		var next: int = _slide_order[1]
		_slide_order[1] = previous
		_slide_order[0] = next
	_slide_cursor = 0

func _choose_next_slide() -> int:
	_slide_cursor += 1
	if _slide_cursor >= _slide_order.size():
		_shuffle_slide_order(_slide_index)
	return _slide_order[_slide_cursor]

func _art_camera(layer: TextureRect, progress: float, index: int) -> void:
	# Overscan is limited to 5%; no SubViewport or camera scene is rendered.
	if not is_instance_valid(layer): return
	var t := clampf(progress,0.0,1.0)
	var z := 1.01 + .044 * t
	layer.scale = Vector2(z,z)
	var x := lerpf(.42,.58,t) if index % 2 == 0 else lerpf(.58,.42,t)
	layer.pivot_offset = Vector2(layer.size.x*x,layer.size.y*.5)

func _process(delta: float) -> void:
	if _native_slides.size() < 2 or not is_visible_in_tree() or not _music_focused: return
	# A dip to black with one opaque TextureRect: outgoing and incoming
	# illustrations can never be composited together. Change the source
	# exactly once at the midpoint, even when a long frame crosses it.
	if _slide_fade >= 0.0:
		_slide_fade = minf(1.0, _slide_fade + delta / 1.05)
		if _slide_fade >= .5 and _slide_index != _pending_slide_index:
			_slide_index = _pending_slide_index
			_slide_back.texture = _native_slides[_slide_index]
			_slide_caption.text = "Арт  ·  " + _slide_names[_slide_index]
		var side:=absf(2.0*_slide_fade-1.0)
		var value:=side*side*(3.0-2.0*side)
		# Modulate colour, never alpha. Keep the screen fully covered and
		# the independent menu controls readable through the transition.
		_slide_back.modulate = Color(value,value,value,1.0)
		if _slide_fade >= .5:
			_art_camera(_slide_back,(_slide_fade-.5)*.24,_slide_index)
		if _slide_fade >= 1.0:
			_slide_back.modulate = Color.WHITE
			_pending_slide_index = -1
			_slide_fade = -1.0
			_slide_time = 0.0
		return
	_slide_time += delta
	var interval := 4.8 if page == "loading" else 6.5
	_art_camera(_slide_back, .12 + .88*minf(1.0,_slide_time/interval), _slide_index)
	if _slide_time >= interval:
		_pending_slide_index = _choose_next_slide()
		_slide_fade = 0.0

func _build_menu_music() -> void:
	if not ResourceLoader.exists(MUSIC_PATH, "AudioStream"): return
	var music := load(MUSIC_PATH) as AudioStream
	if music == null: return
	if music is AudioStreamOggVorbis:
		(music as AudioStreamOggVorbis).loop = true
	_menu_music = AudioStreamPlayer.new()
	_menu_music.name = "OptionalNativeMenuTheme"
	_menu_music.stream = music
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count-1,&"Music")
	_menu_music.bus = &"Music"
	_menu_music.volume_db = -12.0
	add_child(_menu_music)

func _sync_menu_audio() -> void:
	if not is_instance_valid(_menu_music): return
	var should_play := is_visible_in_tree() and not _music_handoff and bool(_values.audio_enabled) and float(_values.master_volume) > 0.0
	if not should_play:
		if is_instance_valid(_music_fade): _music_fade.kill()
		if _menu_music.playing: _menu_music.stop()
		return
	if not _music_focused:
		if _menu_music.playing: _menu_music.stream_paused = true
		return
	_menu_music.stream_paused = false
	if not _menu_music.playing:
		_menu_music.volume_db = -48.0
		_menu_music.play()
		_music_fade = create_tween()
		_music_fade.tween_property(_menu_music,"volume_db",-12.0,0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

# At actual playable readiness only. Keep the user track running during loading.
# Use a bounded process-frame wait rather than a Tween.finished signal, because
# Focus loss or cancel can interrupt the tween.
func fade_menu_music_for_world() -> void:
	if not is_instance_valid(_menu_music) or not _menu_music.playing: return
	_music_handoff = true
	if is_instance_valid(_music_fade): _music_fade.kill()
	var start := _menu_music.volume_db
	var elapsed := 0.0
	while elapsed < 0.45 and is_visible_in_tree() and page == "loading" and _music_focused and _menu_music.playing:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		_menu_music.volume_db = lerpf(start,-48.0,clampf(elapsed/0.45,0.0,1.0))
	_menu_music.stop()
	if page != "loading":
		_music_handoff = false
		_sync_menu_audio()

func _sync_showcase() -> void:
	if not is_instance_valid(_showcase): return
	var release := page == "loading" or not is_visible_in_tree()
	_showcase.set_active(_menu_wide and page=="home" and is_visible_in_tree() and _music_focused,release)

func _fit() -> void:
	var edge := clampf(size.x * 0.035, 16.0, 54.0)
	var v_edge := clampf(size.y * 0.038, 13.0, 28.0)
	# Android cutouts/navigation areas receive space when display and window
	# use the same physical orientation. Logical canvas can still expand.
	if OS.get_name() == "Android":
		var screen_px := DisplayServer.screen_get_size()
		var safe_px := DisplayServer.get_display_safe_area()
		if screen_px.x > 0 and screen_px.y > 0 and safe_px.size.x > 0 and safe_px.size.y > 0 and (screen_px.x > screen_px.y) == (size.x > size.y):
			edge = maxf(edge, size.x * maxf(safe_px.position.x, screen_px.x - safe_px.end.x) / float(screen_px.x) + 8.0)
			v_edge = maxf(v_edge, size.y * maxf(safe_px.position.y, screen_px.y - safe_px.end.y) / float(screen_px.y) + 8.0)
	var wide := size.x >= 880.0 and size.x / maxf(size.y, 1.0) >= 1.28
	_menu_wide = wide and size.y >= 510.0
	if is_instance_valid(_showcase):
		var width := minf(465.0, size.x*.325)
		var height := width*0.585+25.0
		_showcase.size = Vector2(width,height)
		_showcase.position = Vector2(size.x-edge-width,size.y-v_edge-height-25.0)
	var show_brand := _menu_wide and page == "home"
	var style:=_style(Color(0,0,0,0) if show_brand else Color("#14101eea"),Color(0,0,0,0) if show_brand else Color("#b89ab24d"),12)
	if show_brand:
		style.set_border_width_all(0)
		style.set_content_margin_all(0.)
	else:
		style.content_margin_left=10.;style.content_margin_right=10.;style.content_margin_top=10.;style.content_margin_bottom=10.
	_card.add_theme_stylebox_override("panel",style)
	_hero.visible = show_brand
	if is_instance_valid(_slide_caption): _slide_caption.visible = wide
	if is_instance_valid(_compact_brand): _compact_brand.visible = not show_brand
	var frame_w := minf(540.0, size.x - 2.0 * edge)
	if wide: frame_w = minf(frame_w, maxf(355.0, size.x * 0.295))
	var left := edge if wide else (size.x - frame_w) * 0.5
	var page_height := 438.0 if show_brand else 486.0
	match page:
		"friends": page_height = 620.0
		"settings": page_height = 560.0
		"code", "code_lobby": page_height = 590.0
		"lobby": page_height = 540.0
		"loading": page_height = 250.0
		"new_game": page_height = 382.0
		"confirm_new": page_height = 340.0
	var frame_h := minf(page_height, maxf(100.0, size.y - 2.0 * v_edge))
	if show_brand:
		var title_px := clampi(roundi(minf(82.0, frame_w*.20)), 47, 82)
		_hero_title.add_theme_font_size_override("font_size", title_px)
		_hero.position = Vector2(left + 4.0, v_edge + 5.0)
		var top := minf(size.y * 0.34, v_edge + title_px + 99.0)
		frame_h = minf(frame_h, maxf(100.0, size.y - top - v_edge))
		_card.position = Vector2(left, top)
	else:
		_card.position = Vector2(left, maxf(v_edge, (size.y - frame_h) * 0.5))
	_card.size = Vector2(frame_w, frame_h)
	_sync_showcase()
	queue_redraw()

func _draw() -> void:
	# Low-cost, intentionally abstract fallback, never described as live scenery.
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101713"))
	if not _native_slides.is_empty(): return
	var accent := Color("#2a382b")
	for i in range(8):
		var pts := PackedVector2Array()
		for j in range(54):
			var x := size.x * j / 53.0
			var y := size.y * (0.50 + i * 0.051 + 0.061 * sin(j * 0.18 + i * 0.39)) + size.y * 0.028 * sin(j * 0.41)
			pts.append(Vector2(x, y))
		draw_polyline(pts, accent, 1.4, true)

func _style(fill: Color, outline: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = outline
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 15.0
	box.content_margin_right = 15.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 5.0
	return box

func _label(parent: Control, caption: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if parent == _body else TextServer.AUTOWRAP_OFF
	if caption == DISPLAY_TITLE:
		var weight := FontVariation.new()
		weight.base_font = ThemeDB.fallback_font
		weight.variation_embolden = 0.90
		label.add_theme_font_override("font", weight)
	parent.add_child(label)
	return label

func _button(key: String, caption: String, action: Callable, primary := false, row:Container=null) -> Button:
	var button := Button.new()
	button.name = key
	button.text = caption
	button.custom_minimum_size.y = 58
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER if row != null or key == "MenuBack" else HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_constant_override("h_separation", 11)
	button.add_theme_constant_override("icon_max_width", 24)
	if ICONS.has(key):
		var icon_path := str(ICONS[key])
		if ResourceLoader.exists(icon_path,"Texture2D"):
			button.icon = load(icon_path) as Texture2D
	button.add_theme_font_size_override("font_size", 23 if page=="home" and row==null else 19)
	var bg := GOLD if primary else TEAL
	var fg := Color("#20241b") if primary else INK
	for state in ["normal", "hover", "pressed"]:
		var fill := bg if state == "normal" else (bg.lightened(0.10) if state == "hover" else bg.darkened(0.11))
		var tile:=_style(fill, fill.lightened(0.24 if primary else 0.10), 7)
		if page=="home" and row==null:
			tile.bg_color=Color("#f7ae95f0") if primary and state=="normal" else Color("#2d233fdd") if state=="hover" else Color("#2c233ec9") if state=="pressed" else Color("#17122126")
			if primary and state=="hover":tile.bg_color=Color("#ffd0a8")
			if primary and state=="pressed":tile.bg_color=Color("#e88f79")
			tile.set_border_width_all(0)
			tile.border_width_left=4 if primary else 1
			tile.border_color=Color("#ff947d") if primary else Color("#e1a7bb42")
			tile.set_corner_radius_all(3)
			tile.content_margin_left=20.
		button.add_theme_stylebox_override(state,tile)
		var color_key := "font_color" if state == "normal" else "font_" + str(state) + "_color"
		button.add_theme_color_override(color_key, fg)
	button.add_theme_color_override("font_focus_color", fg)
	for state in ["normal","hover","pressed","hover_pressed","focus"]:
		button.add_theme_color_override("icon_"+state+"_color", fg)
	button.add_theme_stylebox_override("disabled", _style(Color("#1b201e"), Color("#383f38"), 10))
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
	_loading_phase_label = null
	_loading_segments = null
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_scroller.scroll_vertical = 0
	_compact_brand = _label(_body, DISPLAY_TITLE, 19, GOLD)
	_compact_brand.name = "CompactGameTitle"
	var heading:=_label(_body,title,20 if next=="home" else 27,SOFT if next=="home" else INK)
	heading.name="MenuPageTitle"
	_fit()
	show()
	_sync_menu_audio()
	_sync_showcase()

func _feedback() -> void:
	_status = _label(_body, "", 17, SOFT)
	_status.name = "MenuStatus"
	_status.hide()

func set_continue_available(available: bool) -> void:
	# The production owner validates actual Solo save bytes before enabling
	# this. A LAN receipt or archived coastal save is never a Continue.
	if _continue_available == available: return
	_continue_available = available
	if page == "home" and is_instance_valid(_body): show_home()

func show_home() -> void:
	_begin("home", "Оғози бозӣ")
	if _continue_available:
		_button("ContinueButton","Идома",func(): continue_requested.emit(),true)
		_button("NewGameButton","Оғози нав",show_new_game)
	else:
		# On a fresh installation both explicit destinations are immediately
		# available; the single start action retains the player's chosen place.
		_label(_body,"Ҷойи оғоз",17,SOFT)
		_spawn_choices()
		_button("SoloButton","Оғози нав",_request_new_game,true)
	if not diagnostic_mode:_button("FriendButton", "Бо дӯст", _friend_pressed)
	_button("SettingsButton", "Танзимот", _show_settings)
	_feedback()

func _spawn_choices() -> void:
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
		b.add_theme_color_override("icon_pressed_color",Color("#182b23"))
		b.add_theme_color_override("icon_hover_pressed_color",Color("#182b23"))
		b.set_pressed_no_signal(choice==solo_start)
		b.toggled.connect(func(on:bool):if on:solo_start=choice)

func show_new_game() -> void:
	_begin("new_game","Ҷойи оғоз")
	_spawn_choices()
	_button("SoloButton","Оғози нав",_request_new_game,true)
	_button("MenuBack","Бозгашт",_back)

func _request_new_game() -> void:
	if _continue_available:
		_begin("confirm_new","Бозии нав оғоз шавад?")
		_label(_body,"Ҷойи интихобшуда: "+("Панҷ" if solo_start==&"panj" else "Ёзғанд"),19,INK)
		_label(_body,"Нусхаи бозии пешина нигоҳ дошта мешавад.",17,SOFT)
		_button("ConfirmNewGame","Оғози навро тасдиқ кун",func():solo_requested.emit(),true)
		_button("MenuBack","Бекор кардан",_back)
	else:
		solo_requested.emit()

func show_loading() -> void:
	_begin("loading", "Бозӣ кушода мешавад")
	_loading_phase_label = _label(_body, "", 16, GOLD)
	_loading_phase_label.name = "ActualLoadingPhase"
	_loading_segments = HBoxContainer.new()
	_loading_segments.name = "ActualLoadingStages"
	_loading_segments.add_theme_constant_override("separation", 8)
	_loading_segments.mouse_filter = MOUSE_FILTER_IGNORE
	_body.add_child(_loading_segments)
	for i in range(5):
		var segment := ColorRect.new()
		segment.name = "Stage%d" % (i + 1)
		segment.custom_minimum_size.y = 5
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.mouse_filter = MOUSE_FILTER_IGNORE
		_loading_segments.add_child(segment)
	_feedback()
	set_loading_stage("title", "Омодасозии бозӣ…")

func set_loading_stage(stage: String, description: String) -> void:
	if page != "loading" or not is_instance_valid(_loading_segments): return
	loading_phase = stage
	var phase := int(LOAD_PHASES.get(stage, -1))
	_loading_phase_label.text = ("Марҳила %d аз 5" % (phase + 1)) if phase >= 0 else "Омодасозӣ"
	# These markers are the reported startup phase, not a fabricated %.
	for i in range(_loading_segments.get_child_count()):
		var segment := _loading_segments.get_child(i) as ColorRect
		segment.color = GOLD if i == phase else (Color("#93815b") if i < phase else Color("#343c32"))
	show_status(description)

func _friend_pressed() -> void:
	show_friends()
	friends_requested.emit()

func show_friends() -> void:
	_begin("friends", "Бо дӯст бозӣ кардан")
	if RoomProtocol.valid_wss_endpoint(RoomProtocol.signaling_endpoint()):
		_button("CodeFriendButton","Аз интернет бо рамз",show_code_room,true)
	_label(_body,"Дар як Wi-Fi: бозӣ бе интернет.",17,SOFT)
	_host = _button("HostButton", "Ҳуҷраи Wi-Fi сохтан", _host_pressed, not RoomProtocol.valid_wss_endpoint(RoomProtocol.signaling_endpoint()))
	_label(_body, "IP-и дӯстро ворид кунед", 17, SOFT)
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
	_feedback()
	_button("MenuBack", "Бозгашт", _back)

func show_code_room()->void:
	_begin("code","Бо дӯст аз интернет")
	var endpoint:=RoomProtocol.signaling_endpoint()
	if RoomProtocol.valid_wss_endpoint(endpoint):
		_label(_body,"Бо рамзи хусусӣ пайваст шавед. Рамзро танҳо ба дӯстатон диҳед. Агар интернет пайваст нашавад, Wi-Fi-ро санҷед.",17,SOFT)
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
	var quality_button:=_button("QualityButton", _quality_caption(), _cycle_quality)
	if diagnostic_mode:quality_button.disabled=true
	if not diagnostic_mode and mobile_startup_profile and RenderingServer.get_current_rendering_method()!="gl_compatibility":
		_button("UltraAaButton", _aa_caption(), _cycle_aa).visible=int(_values.quality)==3
	_button("HandbrakeButton", _handbrake_caption(), _toggle_handbrake)
	if mobile_startup_profile:
		_feedback()
		_ultra_hint()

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
	var aa:=_body.get_node_or_null("UltraAaButton") as Button
	if aa!=null:aa.visible=int(_values.quality)==3
	_ultra_hint()
	_save()
	settings_changed.emit(get_settings())

func _aa_caption()->String:
	return "Ҳамворкунии канорҳо: SMAA (сабуктар)" if _values.ultra_smaa else "Ҳамворкунии канорҳо: MSAA (то 4×)"

func _cycle_aa()->void:
	if not mobile_startup_profile or int(_values.quality)!=3:return
	_values.ultra_smaa=not bool(_values.ultra_smaa)
	(_body.get_node("UltraAaButton") as Button).text=_aa_caption()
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
	var spatial:Variant=values.get("ultra_smaa",_values.ultra_smaa)
	_values.ultra_smaa=spatial is bool and spatial
	_apply_audio()

func _apply_audio() -> void:
	var index := AudioServer.get_bus_index("Master")
	if index >= 0:
		AudioServer.set_bus_mute(index, not bool(_values.audio_enabled) or float(_values.master_volume) <= 0.0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.001, float(_values.master_volume))))
	_sync_menu_audio()

func _save() -> void:
	var saved := ConfigFile.new()
	for key in _values:
		saved.set_value("menu", key, _values[key])
	if mobile_startup_profile:saved.set_value("menu","mobile_quality_version",2)
	if saved.save(CONFIG)==OK:_volume_dirty=false

func _back() -> void:
	if page == "confirm_new":
		show_new_game()
		return
	if page == "new_game":
		show_home()
		return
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
