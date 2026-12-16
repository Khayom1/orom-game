extends RefCounted
## Pure mock screenshot/session contract. Artifacts have metadata only, never bytes or paths.

const SOURCE := "orom.synthetic.capture"
const VERSION := 1
const CAPACITY := 4
const MAX_GENERATION := 2147483647
const FIXTURE_IDS := ["ridge", "courtyard", "river"]
const FIXTURES := {
	"ridge": {"kind": "mock_screenshot", "width": 320, "height": 180, "caption": "Теппаи намунавӣ"},
	"courtyard": {"kind": "mock_screenshot", "width": 256, "height": 144, "caption": "Ҳавлии намунавӣ"},
	"river": {"kind": "mock_screenshot", "width": 160, "height": 90, "caption": "Дарёи намунавӣ"},
}
const ERRORS := ["capture_unavailable", "render_declined"]
const SESSION_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789-_"
const TOKEN_KEYS := ["session", "generation", "request_id", "fixture"]
const STATE_KEYS := ["version", "source", "session", "next_generation", "pending", "gallery"]


static func _exact_keys(value: Variant, keys: Array) -> bool:
	if typeof(value) != TYPE_DICTIONARY or value.size() != keys.size():
		return false
	for key in keys:
		if not value.has(key):
			return false
	return true


static func _valid_session(session: Variant) -> bool:
	if typeof(session) != TYPE_STRING or session.is_empty() or session.length() > 48:
		return false
	for character in session:
		if not SESSION_CHARS.contains(character):
			return false
	return true


static func initial(session: Variant) -> Dictionary:
	# A producer must assign a different session token when creating another session.
	if not _valid_session(session):
		return {}
	return {"version": VERSION, "source": SOURCE, "session": session,
		"next_generation": 1, "pending": {}, "gallery": []}


static func descriptor(fixture: String) -> Dictionary:
	return FIXTURES[fixture].duplicate() if FIXTURES.has(fixture) else {}


static func _request_id(session: String, generation: int) -> String:
	return "%s/request/%d" % [session, generation]


static func _entry_id(session: String, generation: int) -> String:
	return "%s/gallery/%d" % [session, generation]


static func _valid_token(value: Variant) -> bool:
	if not _exact_keys(value, TOKEN_KEYS):
		return false
	return (_valid_session(value.session) and typeof(value.generation) == TYPE_INT
		and value.generation >= 1 and value.generation <= MAX_GENERATION
		and typeof(value.fixture) == TYPE_STRING and value.fixture in FIXTURE_IDS
		and typeof(value.request_id) == TYPE_STRING
		and value.request_id == _request_id(value.session, value.generation))


static func _valid_descriptor(value: Variant, fixture: String) -> bool:
	if not _exact_keys(value, ["kind", "width", "height", "caption"]):
		return false
	var expected: Dictionary = FIXTURES[fixture]
	return (typeof(value.kind) == TYPE_STRING and value.kind == expected.kind
		and typeof(value.width) == TYPE_INT and value.width == expected.width
		and typeof(value.height) == TYPE_INT and value.height == expected.height
		and typeof(value.caption) == TYPE_STRING and value.caption == expected.caption)


static func valid_state(state: Variant) -> bool:
	if not _exact_keys(state, STATE_KEYS) or typeof(state.version) != TYPE_INT or state.version != VERSION:
		return false
	if typeof(state.source) != TYPE_STRING or state.source != SOURCE or not _valid_session(state.session):
		return false
	if (typeof(state.next_generation) != TYPE_INT or state.next_generation < 1
			or state.next_generation > MAX_GENERATION + 1):
		return false
	if typeof(state.pending) != TYPE_DICTIONARY or typeof(state.gallery) != TYPE_ARRAY:
		return false
	if state.gallery.size() > CAPACITY:
		return false
	var upper: int = state.next_generation
	if not state.pending.is_empty():
		if (not _valid_token(state.pending) or state.pending.session != state.session
				or state.pending.generation != state.next_generation - 1
				or state.gallery.size() == CAPACITY):
			return false
		upper = state.pending.generation
	for item in state.gallery:
		if not _exact_keys(item, ["entry_id", "token", "descriptor"]) or not _valid_token(item.token):
			return false
		if (item.token.session != state.session or item.token.generation >= upper
				or typeof(item.entry_id) != TYPE_STRING
				or item.entry_id != _entry_id(state.session, item.token.generation)
				or not _valid_descriptor(item.descriptor, item.token.fixture)):
			return false
		upper = item.token.generation
	return true


static func demo_callback(token: Variant, outcome: String = "ok") -> Dictionary:
	if not _valid_token(token):
		return {}
	if outcome == "ok":
		return {"token": token.duplicate(), "outcome": "ok", "detail": descriptor(token.fixture)}
	if outcome in ERRORS:
		return {"token": token.duplicate(), "outcome": "error", "detail": outcome}
	return {}


static func _same_token(a: Dictionary, b: Dictionary) -> bool:
	# Both tokens were type/shape validated before comparison.
	return (a.session == b.session and a.generation == b.generation and a.request_id == b.request_id
		and a.fixture == b.fixture)


static func _result(state: Dictionary, code: String, changed: bool = false) -> Dictionary:
	return {"state": state.duplicate(true), "code": code, "changed": changed}


static func transition(current: Variant, action: String, value: Variant = null) -> Dictionary:
	if not valid_state(current):
		return _result({}, "invalid_state")
	match action:
		"request":
			if typeof(value) != TYPE_STRING or value not in FIXTURE_IDS:
				return _result(current, "unknown_fixture")
			if not current.pending.is_empty():
				return _result(current, "capture_pending")
			if current.gallery.size() == CAPACITY:
				return _result(current, "gallery_full")
			if current.next_generation > MAX_GENERATION:
				return _result(current, "generation_exhausted")
			var next: Dictionary = current.duplicate(true)
			var generation: int = next.next_generation
			next.pending = {"session": next.session, "generation": generation,
				"request_id": _request_id(next.session, generation), "fixture": value}
			next.next_generation += 1
			return _result(next, "request_issued", true)
		"cancel":
			if (current.pending.is_empty() or not _valid_token(value)
					or not _same_token(value, current.pending)):
				return _result(current, "stale_cancel")
			var next: Dictionary = current.duplicate(true)
			next.pending = {}
			return _result(next, "capture_canceled", true)
		"complete":
			if not _exact_keys(value, ["token", "outcome", "detail"]) or not _valid_token(value.token):
				return _result(current, "invalid_callback")
			if current.pending.is_empty() or not _same_token(value.token, current.pending):
				return _result(current, "stale_callback")
			if typeof(value.outcome) != TYPE_STRING or value.outcome not in ["ok", "error"]:
				return _result(current, "invalid_callback")
			var next: Dictionary = current.duplicate(true)
			if value.outcome == "error":
				if typeof(value.detail) != TYPE_STRING or value.detail not in ERRORS:
					return _result(current, "invalid_callback")
				next.pending = {}
				return _result(next, "failure_recorded", true)
			if not _valid_descriptor(value.detail, current.pending.fixture):
				return _result(current, "wrong_descriptor")
			if next.gallery.size() == CAPACITY:
				return _result(current, "gallery_full")
			var stored: Dictionary = next.pending
			next.gallery.push_front({"entry_id": _entry_id(stored.session, stored.generation),
				"token": stored, "descriptor": descriptor(stored.fixture)})
			next.pending = {}
			return _result(next, "capture_added", true)
		"remove":
			if typeof(value) == TYPE_STRING:
				for index in range(current.gallery.size()):
					if current.gallery[index].entry_id == value:
						var next: Dictionary = current.duplicate(true)
						next.gallery.remove_at(index)
						return _result(next, "entry_removed", true)
			return _result(current, "missing_entry")
		_:
			return _result(current, "invalid_action")
