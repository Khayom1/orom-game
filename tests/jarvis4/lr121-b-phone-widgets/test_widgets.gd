extends SceneTree

const Model = preload("res://widget_model.gd")
const Demo = preload("res://phone_widgets.tscn")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, name: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(name)


func _run() -> void:
	_model_checks()
	_boundary_sweep()
	await _scene_checks()
	if _failures:
		print("LR121_BT_FAIL checks=%d failures=%d" % [_checks, _failures])
	else:
		print("LR121_BT_PASS checks=%d engine=%s" % [_checks, Engine.get_version_info().string])
	quit(1 if _failures else 0)


func _model_checks() -> void:
	var morning := Model.fixture("morning")
	var fresh := Model.project(morning.sources, morning.tick)
	_check(fresh.weather.status == "ready" and fresh.weather.data.temperature == 24, "injected weather fresh")
	_check(fresh.clock.status == "ready" and fresh.clock.data.time == "09:00", "injected clock fresh")
	_check(fresh.music.status == "ready" and fresh.music.data.track_ids.size() == 3, "injected music fresh")
	fresh.weather.data.temperature = 60
	_check(morning.sources.weather.payload.temperature == 24, "projection cannot mutate source")
	fresh = Model.project(morning.sources, morning.tick)
	_check(Model.project(morning.sources, morning.tick) == fresh, "same tick and sources are deterministic")
	_check(Model.read_widget("weather", null, morning.tick) == {"status": "missing"}, "missing is not stale")
	_check(Model.read_widget("weather", morning.sources.weather, 539) == {"status": "future"},
		"future sample not consumed")
	_check(Model.read_widget("weather", morning.sources.weather, 570) == {"status": "stale"},
		"expired weather has no leaked value")
	var midnight := Model.fixture("midnight")
	var before := Model.project(midnight.sources, 1439)
	var after := Model.project(midnight.sources, 1440)
	_check(before.clock.data == {"day": 1, "time": "23:59"}, "midnight input")
	_check(after.clock.data == {"day": 2, "time": "00:00"} and after.weather.status == "stale", "day rollover")
	_check(Model.project(midnight.sources, 1443).clock.data.time == "00:03", "fixed elapsed conversion")
	_check(Model.project(midnight.sources, 1444).clock == {"status": "stale"}, "clock bound stops drift")
	var mixed := Model.fixture("mixed")
	var mix := Model.project(mixed.sources, mixed.tick)
	_check(mix.weather.status == "stale" and mix.clock.status == "ready" and mix.music.status == "missing",
		"one provider never substitutes another")
	var bad := Model.fixture("invalid")
	var bad_view := Model.project(bad.sources, bad.tick)
	_check(bad_view.weather.status == "future" and bad_view.clock.status == "missing"
		and bad_view.music.status == "invalid", "independent future, missing and malformed statuses")
	_check(Model.project(null, 100).clock.status == "invalid", "invalid container fail closed")
	for invalid in [null, true, -1, 10080, 1.0, "540"]:
		_check(not Model.valid_tick(invalid) and Model.read_widget("clock", morning.sources.clock, invalid).status == "invalid",
			"reject invalid injected tick %s" % [invalid])

	var base: Dictionary = morning.sources.weather
	for alteration in [
		{"version": 2}, {"version": 1.0}, {"source": "device"},
		{"observed_at": -1}, {"observed_at": 540.0}, {"payload": null}, {"extra": "mock"},
		{"payload": {"condition": "not-listed", "temperature": 24}},
		{"payload": {"condition": "clear", "temperature": 24.0}},
		{"payload": {"condition": "clear", "temperature": 61}},
		{"payload": {"condition": "clear", "temperature": 24, "city": "test fixture"}},
	]:
		var changed := base.duplicate(true)
		changed.merge(alteration, true)
		_check(Model.read_widget("weather", changed, 540) == {"status": "invalid"},
			"malformed/unauthorized weather shape %s" % [alteration])
	for data in [{"day": 0, "minute": 500}, {"day": 1, "minute": 1440}, {"day": 1, "minute": "540"}]:
		var changed: Dictionary = morning.sources.clock.duplicate(true)
		changed.payload = data
		_check(Model.read_widget("clock", changed, 540).status == "invalid", "clock bounds")
	for data in [[], ["unknown"], ["ridge", "ridge"], ["river", "path-placeholder"], [7]]:
		var changed: Dictionary = morning.sources.music.duplicate(true)
		changed.payload.track_ids = data
		_check(Model.read_widget("music", changed, 540).status == "invalid", "silent catalog rejects arbitrary tracks")
	_check(Model.choose_track(fresh.music, 0, -1).title == "Субҳи боғ", "backward wrap in silent list")
	_check(Model.choose_track(fresh.music, 2, 1).title == "Боди кӯҳ", "forward wrap in silent list")
	_check(Model.choose_track(fresh.music, 0, 1).duration == 87, "only invented duration metadata")
	_check(not Model.choose_track(fresh.music, true).available, "boolean index rejected")
	_check(not Model.choose_track(fresh.music, 0, 2).available, "unsupported selection movement rejected")
	_check(not Model.choose_track(Model.project(morning.sources, 600).music, 0).available,
		"cannot select from expired catalog")
	_check(not Model.choose_track({"status": "ready", "data": {"track_ids": ["not-catalog"]}}, 0).available,
		"forged ready catalog rejected")


func _boundary_sweep() -> void:
	var a := Model.fixture("morning")
	var b := Model.fixture("midnight")
	for elapsed in range(-2, 75):
		var view := Model.project(a.sources, 540 + elapsed)
		_check(view.weather.status == _expected(elapsed, 30) and view.clock.status == _expected(elapsed, 5)
			and view.music.status == _expected(elapsed, 60), "morning independent expiry at %d" % elapsed)
		view = Model.project(b.sources, 1439 + elapsed)
		_check(view.weather.status == _expected(elapsed + 29, 30) and view.clock.status == _expected(elapsed, 5)
			and view.music.status == _expected(elapsed + 2, 60), "night staggered expiry at %d" % elapsed)
		for key in ["weather", "clock", "music"]:
			var widget: Dictionary = view[key]
			_check(widget.has("data") == (widget.status == "ready"), "expired/future value redaction")


func _expected(age: int, limit: int) -> String:
	if age < 0:
		return "future"
	return "ready" if age < limit else "stale"


func _find(ui: Node, name: String) -> Node:
	return ui.find_child(name, true, false)


func _text(ui: Node, name: String) -> String:
	return (_find(ui, name) as Label).text


func _press(ui: Node, name: String) -> void:
	var button := _find(ui, name) as Button
	_check(not button.disabled and button.custom_minimum_size.y >= 48, "native signal control " + name)
	button.pressed.emit()


func _scene_checks() -> void:
	var ui := Demo.instantiate()
	root.add_child(ui)
	await process_frame
	_check("24 °C" in _text(ui, "WeatherValue") and "09:00" in _text(ui, "ClockValue"),
		"native widget shows authored fixture")
	_check("бе садо" in _text(ui, "MusicValue") and "1:44" in _text(ui, "MusicValue"),
		"native silent metadata is labelled, not playback")
	_check(_find(ui, "NextTrack").accessibility_name == "Интихоби маводи баъдӣ", "Tajik accessible button name")
	_press(ui, "NextTrack")
	_check("Оҳанги дарё" in _text(ui, "MusicValue") and "1:27" in _text(ui, "MusicValue"),
		"native next signal changes metadata only")
	_press(ui, "PreviousTrack")
	_check("Боди кӯҳ" in _text(ui, "MusicValue"), "native previous signal restores metadata")
	var view: Dictionary = ui.get_preview_state()
	for _frame in range(3):
		await process_frame
	_check(ui.get_preview_state() == view, "idle frames never advance fixture or selection")
	var chooser := _find(ui, "WidgetFixture") as OptionButton
	chooser.item_selected.emit(1)
	_check("23:59" in _text(ui, "ClockValue") and "Борон" in _text(ui, "WeatherValue"),
		"native selection injects staggered midnight fixture")
	_press(ui, "Advance1")
	_check("00:00" in _text(ui, "ClockValue") and "2" in _text(ui, "ClockValue"),
		"native minute button proves day rollover")
	_check("кӯҳна" in _text(ui, "WeatherValue") and not "°C" in _text(ui, "WeatherValue"),
		"stale weather hides old value")
	_press(ui, "Advance5")
	_check("кӯҳна" in _text(ui, "ClockValue") and not "00:" in _text(ui, "ClockValue"),
		"stale clock hides old value")
	_press(ui, "Advance30")
	_press(ui, "Advance30")
	_check(_find(ui, "NextTrack").disabled and _find(ui, "PreviousTrack").disabled
		and "кӯҳна" in _text(ui, "MusicValue"), "stale silent selection blocks controls")
	view = ui.get_preview_state()
	(_find(ui, "NextTrack") as Button).pressed.emit()
	_check(ui.get_preview_state() == view, "injected disabled signal cannot change selection")
	chooser.item_selected.emit(2)
	_check("нест" in _text(ui, "MusicValue") and "кӯҳна" in _text(ui, "WeatherValue")
		and "09:00" in _text(ui, "ClockValue"), "native missing distinct from stale")
	chooser.item_selected.emit(3)
	_check("оянда" in _text(ui, "WeatherValue") and "нодуруст" in _text(ui, "MusicValue"),
		"native future and malformed distinct")
	chooser.item_selected.emit(0)
	_check("Боди кӯҳ" in _text(ui, "MusicValue") and not _find(ui, "NextTrack").disabled,
		"valid fixture recovers independently")

	view = ui.get_preview_state()
	ui.hide()
	chooser.item_selected.emit(2)
	(_find(ui, "Advance1") as Button).pressed.emit()
	(_find(ui, "NextTrack") as Button).pressed.emit()
	_check(ui.get_preview_state() == view, "hidden fixture rejects injected signals")
	ui.show()
	root.remove_child(ui)
	chooser.item_selected.emit(1)
	(_find(ui, "Advance1") as Button).pressed.emit()
	(_find(ui, "NextTrack") as Button).pressed.emit()
	_check(ui.get_preview_state() == view, "detached fixture rejects injected signals")
	root.add_child(ui)
	await process_frame
	_press(ui, "Advance1")
	_check(ui.get_preview_state().tick == view.tick + 1, "reattached fixture responds to a fresh event")
	ui.queue_free()
	await process_frame
