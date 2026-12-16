extends SceneTree

const Mock := preload("res://mock_phone.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)

func reject(model, kind: Variant, value: Variant, expected: String) -> void:
	var before: Dictionary = model.snapshot()
	check(model.act(kind, value) == expected, "reason " + expected)
	check(before == model.snapshot(), "atomic rejection " + expected)

func _run() -> void:
	var m := Mock.new()
	check(m.snapshot().peers.size() == 3, "invented contacts")
	reject(m, 123, null, "bad_request")
	reject(m, "unknown", null, "bad_request")
	reject(m, "send", "hi", "no_peer")
	reject(m, "outgoing", null, "no_peer")
	reject(m, "select", 0, "unknown_peer")
	reject(m, "receive", "absent", "unknown_peer")
	reject(m, "receive", "star", "unavailable")
	check(m.act("select", "star") == "ok", "show offline contact")
	reject(m, "send", "soon", "unavailable")
	reject(m, "incoming", null, "unavailable")
	reject(m, "outgoing", null, "unavailable")
	check(m.act("select", "sun") == "ok", "select sun")
	for bad in ["", "reply", "free text", null, {}, ["hi"]]:
		reject(m, "send", bad, "bad_preset")
	check(m.act("send", "hi") == "ok", "send preset")
	check(m.act("receive", "sun") == "ok", "read reply")
	check(m.snapshot().threads.sun == [{"mine": true, "text": "Салом!"}, {"mine": false, "text": "То боздид!"}], "message content")
	for i in range(Mock.LIMIT + 3):
		check(m.act("receive", "moon") == "ok", "queue unread")
	var copy := m.snapshot()
	check(copy.unread.sun == 0 and copy.unread.moon == Mock.LIMIT, "bounded unread")
	check(copy.threads.sun.size() == 2 and copy.threads.moon.size() == Mock.LIMIT, "thread isolation")
	copy.threads.sun.clear()
	copy.peers.sun.title = "!"
	check(m.snapshot().threads.sun.size() == 2 and m.snapshot().peers.sun.title == "Офтоб", "snapshot isolation")
	check(m.act("select", "moon") == "ok" and m.snapshot().unread.moon == 0, "mark read")
	reject(m, "incoming", 3, "bad_request")
	check(m.act("incoming") == "ok", "incoming")
	var token: int = m.snapshot().ticket
	for action in ["incoming", "outgoing", "back", "empty"]:
		reject(m, action, null, "busy")
	reject(m, "select", "sun", "busy")
	reject(m, "send", "hi", "busy")
	reject(m, "connect", token, "wrong_phase")
	reject(m, "end", token, "wrong_phase")
	reject(m, "accept", float(token), "stale")
	check(m.act("accept", token) == "ok" and m.snapshot().phase == "active", "pickup")
	for action in ["tick","decline","accept","connect"]:
		reject(m, action, token, "wrong_phase")
	check(m.act("end", token) == "ok" and m.snapshot().recent[0].result == "ended", "hang up")
	reject(m, "end", token, "idle")
	check(m.act("outgoing") == "ok", "outgoing")
	reject(m, "connect", token, "stale")
	token = m.snapshot().ticket
	reject(m, "accept", token, "wrong_phase")
	reject(m, "decline", token, "wrong_phase")
	check(m.act("connect", token) == "ok" and m.snapshot().phase == "active", "connected")
	check(m.act("end", token) == "ok", "end outgoing")
	for kind in ["incoming", "outgoing"]:
		check(m.act(kind) == "ok", "begin timeout")
		token = m.snapshot().ticket
		for i in range(Mock.RING_TICKS):
			check(m.snapshot().remaining == Mock.RING_TICKS - i, "deterministic ring")
			check(m.act("tick", token) == "ok", "clock step")
		check(m.snapshot().phase == "idle" and m.snapshot().recent[0].result == ("missed" if kind == "incoming" else "unanswered"), "timeout result")
		reject(m, "tick", token, "idle")
	for i in range(Mock.LIMIT + 1):
		check(m.act("incoming") == "ok" and m.act("decline", m.snapshot().ticket) == "ok", "decline")
	check(m.snapshot().recent.size() == Mock.LIMIT and m.snapshot().recent[-1].result == "rejected", "bounded history")
	check(m.act("outgoing") == "ok" and m.act("end", m.snapshot().ticket) == "ok" and m.snapshot().recent[0].result == "cancelled", "cancel")
	check(m.act("incoming") == "ok", "before reset")
	token = m.snapshot().ticket
	check(m.act("reset") == "ok" and m.snapshot().threads.is_empty() and m.snapshot().recent.is_empty(), "reset")
	check(m.act("select", "sun") == "ok" and m.act("incoming") == "ok", "after reset")
	reject(m, "accept", token, "stale")
	check(m.act("reset") == "ok" and m.act("empty") == "ok" and m.snapshot().peers.is_empty(), "empty state")
	reject(m, "select", "sun", "unknown_peer")
	reject(m, "receive", "sun", "unknown_peer")
	check(m.act("reset") == "ok" and m.snapshot().peers.size() == 3, "restore")
	await _test_panel()
	if failures == 0:
		print("MOCK_PASS checks=", checks)
	quit(1 if failures else 0)

func _frames() -> void:
	await process_frame
	await process_frame
	await process_frame

func _press(panel, key: String) -> void:
	var button: Button = panel.list.get_node_or_null(key)
	check(button != null, "button " + key)
	if button:
		button.pressed.emit()

func _text(panel) -> String:
	var texts := PackedStringArray()
	for item in panel.list.get_children():
		texts.append(item.text)
	return "\n".join(texts)

func _layout(panel) -> void:
	var glyphs := {}
	for item in panel.list.get_children():
		var font: Font = item.get_theme_font("font")
		for codepoint in item.text.to_utf32_buffer().to_int32_array():
			glyphs[codepoint] = font.has_char(codepoint)
		if item is Button:
			check(item.focus_mode == Control.FOCUS_ALL and item.size.y >= 48, "keyboard and height " + item.name)
			check(item.get_combined_minimum_size().x <= item.size.x, "label width " + item.name)
		check(item.get_global_rect().end.x <= panel.get_global_rect().end.x, "fits " + item.name)
	check(not glyphs.values().has(false), "native font glyph coverage")
	check(panel.get_h_scroll_bar().visible == false, "no horizontal scroll")
	check(panel.get_viewport().gui_get_focus_owner() is Button, "action has focus")

func _test_panel() -> void:
	var scene := load("res://mock_panel.tscn") as PackedScene
	var p = scene.instantiate()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size = Vector2i(320, 568)
	root.add_child(p)
	await _frames()
	check(p.size.x == 320 and _text(p).contains("Бе шабака ва садо"), "mobile fixture, explicit simulation")
	_layout(p)
	# Use real Control event dispatch for the first click, not just a model call.
	var first: Button = p.list.get_node("Peer_sun")
	var center := first.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	root.push_input(motion, true)
	await process_frame
	check(root.gui_get_hovered_control() == first, "native pointer hit")
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = center
		click.global_position = center
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
		await process_frame
	await _frames()
	check(p.model.snapshot().selected == "sun", "native pointer opens contact")
	if p.model.snapshot().selected != "sun":
		p.queue_free()
		return
	_layout(p)
	var hello: Button = p.list.get_node("Hi")
	hello.grab_focus()
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = down
		root.push_input(key, true)
		await process_frame
	await _frames()
	check(p.model.snapshot().threads.sun.size() == 1 and _text(p).contains("Ман: Салом!") and root.gui_get_focus_owner() == p.list.get_node("Hi"), "keyboard sends once and retains focus")
	_press(p, "Soon")
	_press(p, "Reply")
	check(_text(p).contains("Ман: Салом!") and _text(p).contains("Офтоб: То боздид!"), "native thread")
	_press(p, "Dial")
	var old: Button = p.list.get_node("Connect")
	_press(p, "Connect")
	check(_text(p).contains("Занги санҷишӣ") and not p.list.has_node("Back"), "active call")
	_press(p, "End")
	_press(p, "Ring")
	old.pressed.emit()
	check(p.model.snapshot().phase == "incoming" and not _text(p).contains("дигар ҷорӣ нест"), "detached old control ignored")
	_press(p, "Accept")
	_press(p, "End")
	_press(p, "Ring")
	_press(p, "Decline")
	check(_text(p).contains("Рад шуд"), "immediate rejection feedback")
	_press(p, "Dial")
	_press(p, "Cancel")
	check(_text(p).contains("Бекор шуд"), "immediate cancel feedback")
	_press(p, "Ring")
	await _frames()
	_layout(p)
	for i in range(Mock.RING_TICKS):
		_press(p, "Tick")
	check(_text(p).contains("Беҷавоб монд"), "immediate timeout feedback")
	_press(p, "Back")
	check(_text(p).contains("Беҷавоб монд") and _text(p).contains("Рад шуд") and _text(p).contains("Бекор шуд"), "history results")
	_press(p, "Receive")
	check(_text(p).contains("Моҳтоб · 1 нав"), "unread label")
	_press(p, "Peer_moon")
	check(not _text(p).contains("Ман:") and _text(p).contains("Моҳтоб: То боздид!"), "isolated second thread")
	_press(p, "Back")
	check(not _text(p).contains("Моҳтоб · 1 нав"), "mark read label")
	_press(p, "Peer_star")
	check(_text(p).contains("дастрас нест") and not p.list.has_node("Dial") and not p.list.has_node("Hi"), "offline actions absent")
	_press(p, "Back")
	_press(p, "Empty")
	check(_text(p).contains("Ҳоло тамосе нест") and not p.list.has_node("Peer_sun"), "empty recovery UI")
	_press(p, "Reset")
	check(p.list.has_node("Peer_sun") and _text(p).contains("Ҳоло занге нест"), "restored contact list")
	root.content_scale_size = Vector2i(412, 820)
	await _frames()
	check(p.size == Vector2(412, 820), "large fixture size")
	_layout(p)
	p.queue_free()
	await _frames()
