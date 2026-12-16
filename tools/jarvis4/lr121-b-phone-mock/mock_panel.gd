extends ScrollContainer
## Independent native surface. Every interaction is a local fixture, including incoming calls.

const Model := preload("res://mock_phone.gd")
const RESULTS := {
	"ended": "Анҷом ёфт", "cancelled": "Бекор шуд", "rejected": "Рад шуд",
	"missed": "Беҷавоб монд", "unanswered": "Ҷавоб надод"
}
const ERRORS := {
	"unavailable": "Ин тамос дастрас нест.", "unknown_peer": "Тамос ёфт нашуд.",
	"busy": "Аввал зангро ба охир расонед.", "no_peer": "Тамосеро интихоб кунед.",
	"bad_preset": "Паёми тайёрро интихоб кунед.", "idle": "Занги ҷорӣ нест.",
	"stale": "Ин занг дигар ҷорӣ нест.", "wrong_phase": "Ҳолати занг иваз шуд.",
	"bad_request": "Амали нодуруст."
}
var model := Model.new()
var list := VBoxContainer.new()
var _revision := 0
var _buttons := {}

func _ready() -> void:
	var margins := MarginContainer.new()
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 16)
	add_child(margins)
	list.add_theme_constant_override("separation", 10)
	margins.add_child(list)
	_render("")

func _line(content: String, prominent := false) -> void:
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 23 if prominent else 17)
	label.add_theme_color_override("font_color", Color("8FE8D8") if prominent else Color("E4EEF8"))
	list.add_child(label)

func _button(key: String, title: String, kind: String, value: Variant = null) -> void:
	var button := Button.new()
	button.name = key
	button.text = title
	button.custom_minimum_size.y = 52
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color("F5FCFF"))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("193750")
	box.set_corner_radius_all(10)
	button.add_theme_stylebox_override("normal", box)
	button.pressed.connect(_apply.bind(kind, value, key, _revision))
	list.add_child(button)
	_buttons[key] = button

func _apply(kind: String, value: Variant, key: String, revision: int) -> void:
	if revision != _revision:
		return
	var status := model.act(kind, value)
	var notice := ERRORS.get(status, "") as String
	if status == "ok" and kind == "send":
		notice = "Паёми санҷишӣ илова шуд."
	elif status == "ok" and kind in ["end", "decline", "tick"]:
		var next := model.snapshot()
		if next.phase == "idle":
			notice = RESULTS[next.recent[0].result]
	_render(key, notice)

func _render(focus_key: String, notice := "") -> void:
	_revision += 1
	_buttons.clear()
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var s := model.snapshot()
	_line("OROM   /   Телефон", true)
	_line("Намунаи бозӣ · Бе шабака ва садо")
	if not notice.is_empty():
		_line(notice)
	if s.selected == "":
		_line("Тамосҳо", true)
		if s.peers.is_empty():
			_line("Ҳоло тамосе нест.")
		else:
			for id in s.peers:
				var peer: Dictionary = s.peers[id]
				var unread: int = s.unread.get(id, 0)
				var title: String = peer.title if peer.ready else peer.title + " · дастнорас"
				if unread:
					title += " · %d нав" % unread
				_button("Peer_" + id, title, "select", id)
			_button("Receive", "Паём аз Моҳтоб", "receive", "moon")
			_button("Empty", "Рӯйхати холӣ", "empty")
			_line("Зангҳои охирин", true)
			if s.recent.is_empty():
				_line("Ҳоло занге нест.")
			for row in s.recent:
				var direction := "Воридотӣ" if row.direction == "incoming" else "Содиротӣ"
				_line("%s · %s · %s" % [s.peers[row.peer].title, direction, RESULTS[row.result]])
	else:
		var name_text: String = s.peers[s.selected].title
		_line(name_text, true)
		if s.phase != "idle":
			_call(s)
		else:
			if not s.peers[s.selected].ready:
				_line(ERRORS.unavailable)
			else:
				_button("Dial", "Занг", "outgoing")
				_button("Ring", "Занги воридотӣ", "incoming")
				_line("Паёмҳо", true)
				_button("Hi", "Фиристодан: Салом!", "send", "hi")
				_button("Soon", "Ба зудӣ мерасам.", "send", "soon")
				_button("Reply", "Ҷавоби санҷишӣ", "receive", s.selected)
				var messages: Array = s.threads.get(s.selected, [])
				if messages.is_empty():
					_line("Ҳоло паёме нест.")
				for i in range(messages.size() - 1, -1, -1):
					var msg: Dictionary = messages[i]
					_line("%s: %s" % ["Ман" if msg.mine else name_text, msg.text])
			_button("Back", "Бозгашт ба тамосҳо", "back")
	if s.phase == "idle":
		_button("Reset", "Намунаро аз нав оғоз кун", "reset")
	var target: Button = _buttons.get(focus_key, _buttons.values()[0])
	target.grab_focus()

func _call(s: Dictionary) -> void:
	if s.phase == "active":
		_line("Занги санҷишӣ · Бе садо", true)
		_button("End", "Қатъ", "end", s.ticket)
		return
	_line("Занги воридотӣ" if s.phase == "incoming" else "Даъват…", true)
	if s.phase == "incoming":
		_button("Accept", "Қабул", "accept", s.ticket)
		_button("Decline", "Рад", "decline", s.ticket)
	else:
		_button("Connect", "Ҷавоби санҷишӣ", "connect", s.ticket)
		_button("Cancel", "Бекор кардан", "end", s.ticket)
	_button("Tick", "Интизорӣ · %d қадам" % s.remaining, "tick", s.ticket)
