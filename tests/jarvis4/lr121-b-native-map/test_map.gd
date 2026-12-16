extends SceneTree

const Model := preload("res://map_model.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	_contract()
	await _native()
	if failures == 0:
		print("MAP_PASS ", checks)
	quit(1 if failures else 0)

func _reject(m, value: Variant, expected: String) -> void:
	var before: Dictionary = m.snapshot()
	check(m.ingest(value) == expected, "classify " + expected)
	check(before == m.snapshot(), "no change on " + expected)

func _contract() -> void:
	var model := Model.new()
	check(model.snapshot().revision == -1 and model.snapshot().shown.is_empty(), "no source yet")
	var feed := Model.example(1)
	check(model.ingest(feed) == "ok", "valid fixture")
	feed.places[0].title = "Mutated"
	check(model.snapshot().shown[0].title == "Бунгоҳи Сафед", "detached input")
	var emitted := model.snapshot()
	emitted.shown.clear()
	check(model.snapshot().shown.size() == 4, "detached output")
	_reject(model, null, "bad_source")
	_reject(model, {}, "bad_source")
	_reject(model, {"schema": 2, "revision": 2, "places": []}, "bad_schema")
	_reject(model, {"schema": 1, "revision": 2.2, "places": []}, "bad_revision")
	_reject(model, {"schema": 1, "revision": -1, "places": []}, "bad_revision")
	_reject(model, Model.example(1), "stale")
	_reject(model, Model.example(0), "stale")
	_reject(model, {"schema": 1, "revision": 2, "places": {}}, "bad_places")
	var oversize := Model.example(2, true)
	oversize.places.resize(Model.MAX_PLACES + 1)
	_reject(model, oversize, "bad_places")
	for invalid in [
		["point", Vector2(-0.0001, 0)], ["point", Vector2(0, NAN)], ["point", Vector2(INF, 0)],
		["point", Vector2(0.5, 1.001)], ["point", Vector3.ZERO], ["id", "with space"],
		["id", "x".repeat(25)], ["id", "orchard"], ["kind", 3], ["kind", "hospital"],
		["status", "active"], ["status", false], ["title", ""], ["title", "x".repeat(37)],
		["title", " line"], ["title", "two\nlines"], ["latitude", 0.0]
	]:
		var mismatch := Model.example(2)
		mismatch.places[0][invalid[0]] = invalid[1]
		_reject(model, mismatch, "bad_place")
	check(model.select("white") == "ok" and model.snapshot().selected == "white", "highlight")
	check(model.filter("unknown", false) == "bad_filter" and model.filter("shop", "true") == "bad_filter"
		and model.snapshot().selected == "white", "invalid filter changes nothing")
	check(model.filter("shop", true) == "ok" and model.snapshot().selected == "" and model.snapshot().shown[0].id == "amber", "filter clears hidden highlight")
	check(model.select("white") == "not_visible" and model.select(2) == "not_visible", "hidden/invalid selection denied")
	check(model.filter("park", true) == "ok" and model.snapshot().shown.size() == 0 and model.snapshot().source_count == 4, "unknown not considered open")
	model.reset_view()
	check(model.snapshot().shown.size() == 4 and model.snapshot().selected == "" and model.snapshot().category == "all", "reset view")
	check(model.select("orchard") == "ok" and model.ingest(Model.example(2)) == "ok" and model.snapshot().selected == "orchard", "retain still-visible selection")
	check(model.ingest(Model.example(3, true)) == "ok" and model.snapshot().shown.is_empty() and model.snapshot().selected == "", "new empty source clears stale selection")
	_reject(model, Model.example(2), "stale")
	for rect in [Rect2(0, 0, 320, 180), Rect2(16, 48, 412, 200)]:
		for point in [Vector2.ZERO, Vector2.ONE, Vector2(0.13, 0.97)]:
			check(rect.grow(-19.0).has_point(Model.map_point(point, rect)), "map projection bounds")
	check(Model.map_point(Vector2.ONE, Rect2(0, 0, 1, 1)) == Vector2(0.5, 0.5), "underflow projection")

func _frames() -> void:
	for i in range(3):
		await process_frame

func _key() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		root.push_input(key, true)
		await process_frame

func _click(button: Control) -> void:
	var center := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	root.push_input(motion, true)
	await process_frame
	check(root.gui_get_hovered_control() == button, "native pointer hit " + String(button.name))
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = center
		event.global_position = center
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
		await process_frame

func _layout(p, parent: Node) -> void:
	for child in parent.get_children():
		if child is Button or child is CheckButton:
			check(child.size.y >= 48 and child.focus_mode == Control.FOCUS_ALL, "usable " + String(child.name))
		if (child is Button or child is CheckButton or child is Label) and child.visible:
			var font: Font = child.get_theme_font("font")
			var missing := PackedInt32Array()
			for point in child.text.to_utf32_buffer().to_int32_array():
				if not font.has_char(point) and not missing.has(point):
					missing.append(point)
			check(missing.is_empty(), "font glyphs %s: %s" % [child.text, missing])
			check(child.get_global_rect().end.x <= p.get_global_rect().end.x, "horizontal bounds")
		_layout(p, child)

func _native() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size = Vector2i(320, 568)
	var scene := load("res://map_panel.tscn") as PackedScene
	var p = scene.instantiate()
	check(p.apply_snapshot(Model.example(4)) == "ok", "preload new presentation state")
	root.add_child(p)
	await _frames()
	check(p.model.snapshot().revision == 4 and p.size == Vector2(320, 568), "preload displayed; portrait fixture")
	check(root.gui_get_focus_owner() == p._category_keys.all, "keyboard starts on all")
	_layout(p, p.column)
	await _click(p._category_keys.clinic)
	await _frames()
	check(p.model.snapshot().category == "clinic" and p._list.get_child_count() == 1, "native click category")
	var place: Button = p._list.get_node("Place_white")
	place.grab_focus()
	await _frames()
	await _key()
	await _frames()
	check(p.model.snapshot().selected == "white" and p._details.text.contains("Кушода") and p._sketch._selected == "white", "keyboard selects with text alternative")
	check(root.gui_get_focus_owner() == p._list.get_node("Place_white"), "focus follows view replacement")
	check(p.apply_snapshot(Model.example(3)) == "stale" and p._notice.visible and p.model.snapshot().selected == "white", "out-of-order update explained without clearing state")
	check(p.apply_snapshot(Model.example(5)) == "ok" and not p._notice.visible
		and root.gui_get_focus_owner() == p._list.get_node("Place_white"), "valid replacement keeps focus")
	var reduced := Model.example(6)
	reduced.places.remove_at(0)
	check(p.apply_snapshot(reduced) == "ok" and p.model.snapshot().selected == ""
		and root.gui_get_focus_owner() == p._category_keys.clinic and not p._details.visible,
		"disappearing focused marker clears highlight and restores filter focus")
	p._category_keys.park.pressed.emit()
	p._open.grab_focus()
	await _key()
	await _frames()
	check(p._list.get_child_count() == 0 and p._notice.text.contains("Бо ин филтр") and p._sketch._rows.is_empty(), "filtered map and text list both empty")
	p.column.get_node("Reset").pressed.emit()
	await _frames()
	check(p._list.get_child_count() == 3 and p._count.text.ends_with("3"), "reset restores count and list")
	check(p.apply_snapshot(Model.example(7, true)) == "ok" and p._notice.text.contains("Дар ин намуна") and p._count.text.ends_with("0"), "empty source notice distinct")
	check(p.apply_snapshot(Model.example(8)) == "ok" and p._sketch._rows.size() == 4, "new source restores native sketch")
	root.content_scale_size = Vector2i(412, 820)
	await _frames()
	check(p.size == Vector2(412, 820) and not p.get_h_scroll_bar().visible, "second logical viewport")
	_layout(p, p.column)
	p.queue_free()
	await _frames()
