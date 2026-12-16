extends RefCounted
## Self-contained fixture port. No free-text input, device contacts, transport or storage.
## Commands return "ok" or a stable error. A rejected command changes nothing.

const PEERS := {
	"sun": {"title": "Офтоб", "ready": true},
	"moon": {"title": "Моҳтоб", "ready": true},
	"star": {"title": "Ситора", "ready": false},
}
const TEXTS := {"hi": "Салом!", "soon": "Ба зудӣ мерасам.", "reply": "То боздид!"}
const LIMIT := 8
const RING_TICKS := 3

var _selected := ""
var _empty := false
var _threads := {}
var _unread := {}
var _calls: Array[Dictionary] = []
var _phase := "idle"
var _ticket := 0
var _remaining := 0
var _direction := ""

func snapshot() -> Dictionary:
	var peers: Dictionary = {} if _empty else PEERS
	return {
		"peers": peers, "selected": _selected, "threads": _threads, "unread": _unread,
		"recent": _calls, "phase": _phase, "ticket": _ticket,
		"remaining": _remaining, "direction": _direction
	}.duplicate(true)

func act(kind: Variant, value: Variant = null) -> String:
	if typeof(kind) != TYPE_STRING:
		return "bad_request"
	match kind:
		"reset", "empty":
			if value != null:
				return "bad_request"
			if _phase != "idle" and kind == "empty":
				return "busy"
			_clear_call()
			_empty = kind == "empty"
			_selected = ""
			_threads.clear()
			_unread.clear()
			_calls.clear()
			# Do not reuse a ticket: a delayed response cannot answer the next call.
		"select", "receive":
			if typeof(value) != TYPE_STRING or _empty or not PEERS.has(value):
				return "unknown_peer"
			if kind == "select":
				if _phase != "idle":
					return "busy"
				_selected = value
				_unread[value] = 0
			else:
				if not PEERS[value].ready:
					return "unavailable"
				_add_message(value, "reply", false)
				if value != _selected:
					_unread[value] = mini(_unread.get(value, 0) + 1, LIMIT)
		"back":
			if value != null:
				return "bad_request"
			if _phase != "idle":
				return "busy"
			_selected = ""
		"send", "incoming", "outgoing":
			if _selected.is_empty():
				return "no_peer"
			if not PEERS[_selected].ready:
				return "unavailable"
			if _phase != "idle":
				return "busy"
			if kind == "send":
				if typeof(value) != TYPE_STRING or value not in ["hi", "soon"]:
					return "bad_preset"
				_add_message(_selected, value, true)
			else:
				if value != null:
					return "bad_request"
				_ticket += 1
				_phase = kind
				_direction = kind
				_remaining = RING_TICKS
		"accept", "connect", "decline", "end", "tick":
			if typeof(value) != TYPE_INT or value != _ticket:
				return "stale"
			if _phase == "idle":
				return "idle"
			match kind:
				"accept", "connect":
					if _phase != ("incoming" if kind == "accept" else "outgoing"):
						return "wrong_phase"
					_phase = "active"
					_remaining = 0
				"decline":
					if _phase != "incoming":
						return "wrong_phase"
					_finish("rejected")
				"end":
					if _phase == "incoming":
						return "wrong_phase"
					_finish("ended" if _phase == "active" else "cancelled")
				"tick":
					if _phase == "active":
						return "wrong_phase"
					_remaining -= 1
					if not _remaining:
						_finish("missed" if _phase == "incoming" else "unanswered")
		_:
			return "bad_request"
	return "ok"

func _add_message(peer: String, preset: String, mine: bool) -> void:
	if not _threads.has(peer):
		_threads[peer] = []
	var thread: Array = _threads[peer]
	thread.append({"mine": mine, "text": TEXTS[preset]})
	if thread.size() > LIMIT:
		thread.pop_front()

func _finish(result: String) -> void:
	_calls.push_front({"peer": _selected, "direction": _direction, "result": result})
	if _calls.size() > LIMIT:
		_calls.pop_back()
	_clear_call()

func _clear_call() -> void:
	_phase = "idle"
	_direction = ""
	_remaining = 0
