extends Control
## Standalone Tajik preview. It advances only when a demo button is pressed.

const Model = preload("res://widget_model.gd")
const LIVE_POLITE := 1
const STATUS := {
	"missing": "Маълумоти намунавӣ нест.",
	"stale": "Маълумоти намунавӣ кӯҳна шудааст.",
	"future": "Маълумот барои дақиқаи оянда аст; ҳоло истифода намешавад.",
	"invalid": "Маълумоти намунавӣ нодуруст аст.",
}
const WEATHER := {"clear": "Ҳавои соф", "cloudy": "Абрнок", "rain": "Борон"}

var _tick := 0
var _sources: Dictionary = {}
var _track := 0
var _fixture_label: Label
var _weather: Label
var _clock: Label
var _music: Label
var _previous: Button
var _next: Button
var _advance_buttons: Dictionary = {}


func _ready() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	_line(layout, "Heading", "Виҷетҳои намунавии телефон").add_theme_font_size_override("font_size", 21)
	_line(layout, "Banner", "Танҳо намуна: соати дастгоҳ, обу ҳавои зинда ва садо истифода намешаванд.")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	_line(body, "FixtureLabel", "Ҳолати намунавиро интихоб кунед")
	var chooser := OptionButton.new()
	chooser.name = "WidgetFixture"
	chooser.accessibility_name = "Ҳолати намунавиро интихоб кунед"
	chooser.custom_minimum_size.y = 48
	for id in Model.CASE_IDS:
		chooser.add_item(Model.CASE_LABELS[id])
	chooser.item_selected.connect(func(index: int) -> void:
		if _live_controls() and index >= 0 and index < Model.CASE_IDS.size():
			_load_fixture(Model.CASE_IDS[index])
	)
	body.add_child(chooser)
	var controls := HBoxContainer.new()
	body.add_child(controls)
	for amount in [1, 5, 30]:
		var advance := _button(controls, "Advance%d" % amount, "%d дақ." % amount)
		advance.accessibility_name = "%d дақиқа пеш бурдани намуна" % amount
		advance.pressed.connect(_advance.bind(amount))
		_advance_buttons[amount] = advance
	_fixture_label = _line(body, "Timeline", "")
	_fixture_label.set("accessibility_live", LIVE_POLITE)
	_line(body, "WeatherHeading", "Обу ҳаво")
	_weather = _line(body, "WeatherValue", "")
	_line(body, "ClockHeading", "Соат")
	_clock = _line(body, "ClockValue", "")
	_line(body, "MusicHeading", "Маводи мусиқӣ (бе садо)")
	_music = _line(body, "MusicValue", "")
	var music_buttons := HBoxContainer.new()
	body.add_child(music_buttons)
	_previous = _button(music_buttons, "PreviousTrack", "Пешина")
	_previous.accessibility_name = "Интихоби маводи пешина"
	_previous.pressed.connect(_change_track.bind(-1))
	_next = _button(music_buttons, "NextTrack", "Баъдӣ")
	_next.accessibility_name = "Интихоби маводи баъдӣ"
	_next.pressed.connect(_change_track.bind(1))
	_load_fixture("morning")


func _line(parent: Node, node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, node_name: String, text: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.accessibility_name = text
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _load_fixture(id: String) -> void:
	var fixture := Model.fixture(id)
	if fixture.is_empty():
		return
	_tick = fixture.tick
	_sources = fixture.sources
	_track = 0
	_render()


func _live_controls() -> bool:
	return (is_inside_tree() and is_visible_in_tree() and not is_queued_for_deletion()
		and is_instance_valid(_fixture_label) and _fixture_label.is_inside_tree())


func _advance(amount: int) -> void:
	if not _live_controls() or amount not in [1, 5, 30] or not Model.valid_tick(_tick + amount):
		return
	_tick += amount
	_render()


func _change_track(delta: int) -> void:
	if not _live_controls():
		return
	var music := Model.read_widget("music", _sources.get("music"), _tick)
	var selected := Model.choose_track(music, _track, delta)
	if selected.available:
		_track = selected.index
		_render()


func _render() -> void:
	var view := Model.project(_sources, _tick)
	_fixture_label.text = "Дақиқаи намунавӣ: %d" % _tick
	for amount in _advance_buttons:
		_advance_buttons[amount].disabled = not Model.valid_tick(_tick + amount)
	if view.weather.status == "ready":
		_weather.text = "%s · %d °C" % [WEATHER[view.weather.data.condition], view.weather.data.temperature]
	else:
		_weather.text = STATUS[view.weather.status]
	if view.clock.status == "ready":
		_clock.text = "Рӯзи намунавӣ %d · %s" % [view.clock.data.day, view.clock.data.time]
	else:
		_clock.text = STATUS[view.clock.status]
	var selected := Model.choose_track(view.music, _track)
	_previous.disabled = not selected.available or selected.count < 2
	_next.disabled = _previous.disabled
	if selected.available:
		@warning_ignore("integer_division")
		_music.text = "%s · %d:%02d (бе садо)" % [selected.title,
			int(selected.duration) / 60, int(selected.duration) % 60]
	else:
		_music.text = STATUS.get(view.music.status, STATUS.invalid)


func get_preview_state() -> Dictionary:
	return {"tick": _tick, "track_index": _track, "view": Model.project(_sources, _tick)}
