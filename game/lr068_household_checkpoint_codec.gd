extends RefCounted
## Pure bounded fictional-game checkpoint extension. No WorldSave, SceneTree,
## file I/O, networking, clock source, spawning or ownership mutations.
## trusted_catalog and confirms_observation must come from authoritative game
## code, never the save, a remote peer, UI input, or the planned task alone.
const MAGIC := "OROMHH1"
const SCHEMA := 1
const MAX_BYTES := 131072
const MAX_DAY := 2000000
const DAY_MINUTES := 1440
const MAX_FAMILIES := 40
const MAX_MEMBERS := 12
const MAX_GROUPS := 6
const MAX_ANIMALS := 16
const MAX_TOTAL_ANIMALS := 192
const MAX_RECEIPTS := 640
const MAX_RECEIPTS_FAMILY_DAY := 24
const MAX_DURATION := 720
const DIGEST_BYTES := 32
const CARE_PHASES := ["morning","midday","evening","escort_out","escort_in"]
const STATE_KEYS := ["schema","catalog","seed","day","minute","receipts"]
const RECEIPT_KEYS := ["household_id","kind","task_id","actor_id","group_id","animal_ids",
	"day","start_min","end_min","elapsed_min"]

static func _no(reason: String) -> Dictionary:
	return {"ok":false,"status":"refused","reason":reason}

static func _fields(value: Variant, keys: Array) -> bool:
	if not value is Dictionary or value.size() != keys.size():
		return false
	for key: String in keys:
		if not value.has(key):
			return false
	return true

static func _whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or (value is float and is_finite(value) and floorf(value) == value)) \
		and value >= low and value <= high

static func _identifier(value: Variant, task: bool = false) -> bool:
	if not value is String or value.is_empty() or value.length() > (144 if task else 72):
		return false
	for i in value.length():
		var c: int = value.unicode_at(i)
		if not ((c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95 or (task and c in [45, 58])):
			return false
	return true

static func _hex_digest(value: Variant) -> bool:
	if not value is String or value.length() != 64:
		return false
	for i in 64:
		var c: int = value.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 102)):
			return false
	return true

static func _ids(value: Variant, limit: int, empty_ok: bool = false) -> Dictionary:
	if not value is Array or value.size() > limit or (value.is_empty() and not empty_ok):
		return {}
	var seen := {}
	var sorted: Array[String] = []
	for id: Variant in value:
		if not _identifier(id) or seen.has(id):
			return {}
		seen[id] = true
		sorted.append(id)
	sorted.sort()
	return {"values":sorted,"seen":seen}

static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var sha := HashingContext.new()
	if sha.start(HashingContext.HASH_SHA256) != OK or sha.update(bytes) != OK:
		return PackedByteArray()
	return sha.finish()

static func _json(value: Variant) -> PackedByteArray:
	# Native JSON accepts e.g. trailing commas; on decode its normalized
	# re-encoding must be byte-identical to the protected input.
	return JSON.stringify(value,"",true,true).to_utf8_buffer()

static func _catalog(source: Variant) -> Dictionary:
	if not _fields(source,["roster_sha256","inventory_sha256","seed","families"]) \
			or not _hex_digest(source.roster_sha256) or not _hex_digest(source.inventory_sha256) \
			or not _whole(source.seed,0,2147483647) or not source.families is Array \
			or source.families.is_empty() or source.families.size() > MAX_FAMILIES:
		return {}
	var families := {}
	var seen_people := {}
	var seen_animals := {}
	var seen_groups := {}
	var sorted_families: Array[Dictionary] = []
	for original: Variant in source.families:
		if not _fields(original,["id","members","caretaker","groups"]) or not _identifier(original.id) \
				or families.has(original.id) or not original.groups is Array or original.groups.size() > MAX_GROUPS:
			return {}
		var people := _ids(original.members,MAX_MEMBERS)
		if people.is_empty():
			return {}
		for person: String in people.values:
			if seen_people.has(person):
				return {}
			seen_people[person] = true
		if original.groups.is_empty():
			if not (original.caretaker is String and original.caretaker == ""):
				return {}
		elif not _identifier(original.caretaker) or not people.seen.has(original.caretaker):
			return {}
		var group_lookup := {}
		var group_rows: Array[Dictionary] = []
		for group: Variant in original.groups:
			if not _fields(group,["id","animals"]) or not _identifier(group.id) or seen_groups.has(group.id):
				return {}
			seen_groups[group.id] = true
			var animals := _ids(group.animals,MAX_ANIMALS)
			if animals.is_empty():
				return {}
			for animal: String in animals.values:
				if seen_animals.has(animal) or seen_animals.size() >= MAX_TOTAL_ANIMALS:
					return {}
				seen_animals[animal] = true
			group_lookup[group.id] = animals.values
			group_rows.append({"id":group.id,"animals":animals.values})
		group_rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return String(a.id) < String(b.id))
		families[original.id] = {"members":people.seen,"caretaker":original.caretaker,"groups":group_lookup}
		sorted_families.append({"id":original.id,"members":people.values,"caretaker":original.caretaker,"groups":group_rows})
	sorted_families.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return String(a.id) < String(b.id))
	var stamp := _digest(_json({"roster_sha256":source.roster_sha256,
		"inventory_sha256":source.inventory_sha256,"seed":int(source.seed),"families":sorted_families}))
	if stamp.size() != DIGEST_BYTES:
		return {}
	return {"fingerprint":stamp.hex_encode(),"seed":int(source.seed),"families":families}

static func checkpoint_stamp(day: int, minute: int) -> int:
	# 1440 is explicit end-of-day; next day at 0 is a distinct newer marker.
	if not _whole(day,0,MAX_DAY) or not _whole(minute,0,DAY_MINUTES):
		return -1
	return day * (DAY_MINUTES + 1) + minute

static func _care_token(token: String, day: int, group_id: String) -> bool:
	var pieces: PackedStringArray = token.split(":",true)
	return pieces.size() == 3 and pieces[0] == str(day) and pieces[1] == group_id and pieces[2] in CARE_PHASES

static func _receipt(row: Variant, catalog: Dictionary, current_day: int, current_minute: int) -> Dictionary:
	if not _fields(row,RECEIPT_KEYS) or not _identifier(row.household_id) or not _identifier(row.actor_id) \
			or not _identifier(row.task_id,true) or not row.kind is String or row.kind not in ["care","schedule"] \
			or not _whole(row.day,maxi(0,current_day-1),current_day) \
			or not _whole(row.start_min,0,DAY_MINUTES-1) or not _whole(row.end_min,1,DAY_MINUTES) \
			or not _whole(row.elapsed_min,1,MAX_DURATION):
		return {}
	var elapsed := int(row.end_min) - int(row.start_min)
	if elapsed != int(row.elapsed_min) or (int(row.day) == current_day and int(row.end_min) > current_minute):
		return {}
	var family: Dictionary = catalog.families.get(row.household_id,{})
	if family.is_empty() or not family.members.has(row.actor_id):
		return {}
	var animals := _ids(row.animal_ids,MAX_ANIMALS,true)
	if animals.is_empty():
		return {}
	if row.kind == "care":
		if row.actor_id != family.caretaker or not _identifier(row.group_id) or not family.groups.has(row.group_id) \
				or animals.values != family.groups[row.group_id] \
				or not _care_token(row.task_id,int(row.day),row.group_id):
			return {}
	else:
		if not row.group_id is String or row.group_id != "" or not animals.values.is_empty():
			return {}
	return {"household_id":String(row.household_id),"kind":String(row.kind),"task_id":String(row.task_id),
		"actor_id":String(row.actor_id),"group_id":String(row.group_id),"animal_ids":animals.values,
		"day":int(row.day),"start_min":int(row.start_min),"end_min":int(row.end_min),"elapsed_min":elapsed}

static func _exact_key(row: Dictionary) -> String:
	return "%d|%s|%s|%s" % [row.day,row.household_id,row.kind,row.task_id]

static func _actor_day(row: Dictionary) -> String:
	return "%d|%s|%s" % [row.day,row.household_id,row.actor_id]

static func _less(a: Dictionary, b: Dictionary) -> bool:
	if a.day != b.day:
		return int(a.day) < int(b.day)
	var key_a := _actor_day(a)
	var key_b := _actor_day(b)
	if key_a != key_b:
		return key_a < key_b
	if a.start_min != b.start_min:
		return int(a.start_min) < int(b.start_min)
	return _exact_key(a) < _exact_key(b)

static func _normal(state: Variant, catalog: Dictionary) -> Dictionary:
	if not _fields(state,STATE_KEYS) or not _whole(state.schema,SCHEMA,SCHEMA) \
			or not _whole(state.day,0,MAX_DAY) or not _whole(state.minute,0,DAY_MINUTES) \
			or not _whole(state.seed,catalog.seed,catalog.seed) or not state.catalog is String or state.catalog != catalog.fingerprint \
			or not state.receipts is Array or state.receipts.size() > MAX_RECEIPTS:
		return {}
	var rows: Array[Dictionary] = []
	var seen := {}
	var counts := {}
	for raw: Variant in state.receipts:
		var row := _receipt(raw,catalog,int(state.day),int(state.minute))
		if row.is_empty():
			return {}
		var key := _exact_key(row)
		var count_key := "%d|%s" % [row.day,row.household_id]
		var next := int(counts.get(count_key,0)) + 1
		if seen.has(key) or next > MAX_RECEIPTS_FAMILY_DAY:
			return {}
		seen[key] = true
		counts[count_key] = next
		rows.append(row)
	rows.sort_custom(_less)
	var tail := {}
	for row: Dictionary in rows:
		var key := _actor_day(row)
		if int(row.start_min) < int(tail.get(key,-1)):
			return {}
		tail[key] = row.end_min
	return {"schema":SCHEMA,"catalog":catalog.fingerprint,"seed":catalog.seed,"day":int(state.day),
		"minute":int(state.minute),"receipts":rows}

static func _result(normal: Dictionary, status: String) -> Dictionary:
	if normal.is_empty():
		return _no("invalid_checkpoint_or_receipt")
	var body := _json(normal)
	if body.size() + MAGIC.length() + DIGEST_BYTES > MAX_BYTES:
		return _no("packet_size")
	return {"ok":true,"status":status,"state":normal,"stamp":checkpoint_stamp(normal.day,normal.minute)}

static func begin_new(trusted_catalog: Variant, day: int, minute: int) -> Dictionary:
	# New game only. Never automatically call this on a decode refusal.
	var catalog := _catalog(trusted_catalog)
	if catalog.is_empty() or checkpoint_stamp(day,minute) < 0:
		return _no("invalid_catalog_or_clock")
	return _result({"schema":SCHEMA,"catalog":catalog.fingerprint,"seed":catalog.seed,"day":day,
		"minute":minute,"receipts":[]},"new_explicit")

static func advance(state: Variant, trusted_catalog: Variant, day: int, minute: int, retire_old: bool = false) -> Dictionary:
	var catalog := _catalog(trusted_catalog)
	if catalog.is_empty():
		return _no("invalid_catalog")
	var current := _normal(state,catalog)
	var stamp := checkpoint_stamp(day,minute)
	if current.is_empty() or stamp < 0:
		return _no("invalid_checkpoint_or_clock")
	if stamp < checkpoint_stamp(current.day,current.minute) or day > int(current.day) + 1:
		return _no("stale_or_skipped_clock")
	var kept: Array[Dictionary] = []
	var retired: Array[Dictionary] = []
	for row: Dictionary in current.receipts:
		if int(row.day) < day - 1:
			retired.append(row)
		else:
			kept.append(row)
	if not retired.is_empty() and not retire_old:
		return _no("retirement_requires_confirmation")
	current.day = day
	current.minute = minute
	current.receipts = kept
	var out := _result(current,"advanced")
	if out.ok:
		out["retired"] = retired
	return out

static func append_observed(state: Variant, trusted_catalog: Variant, actual: Variant,
		confirms_observation: Callable) -> Dictionary:
	# Only the active authority may recognize a proposed receipt. The trusted
	# verifier receives a new copy, not mutable checkpoint/catalog data.
	var catalog := _catalog(trusted_catalog)
	if catalog.is_empty():
		return _no("invalid_catalog")
	var current := _normal(state,catalog)
	if current.is_empty():
		return _no("invalid_checkpoint_or_receipt")
	var row := _receipt(actual,catalog,current.day,current.minute)
	if row.is_empty() or row.day != current.day:
		return _no("invalid_or_replayed_observation")
	for prior: Dictionary in current.receipts:
		if _exact_key(prior) == _exact_key(row):
			if prior == row:
				return _result(current,"duplicate_unchanged")
			return _no("conflicting_receipt")
	if current.receipts.size() >= MAX_RECEIPTS:
		return _no("receipt_count")
	current.receipts.append(row)
	var proposed := _result(_normal(current,catalog),"accepted_observation")
	if not proposed.ok:
		return proposed
	if not confirms_observation.is_valid():
		return _no("authority_required")
	var attested: Variant = confirms_observation.call(row.duplicate(true))
	if not attested is bool or not attested:
		return _no("observation_not_confirmed")
	return proposed

static func encode(state: Variant, trusted_catalog: Variant) -> Dictionary:
	var catalog := _catalog(trusted_catalog)
	if catalog.is_empty():
		return _no("invalid_catalog")
	var normal := _normal(state,catalog)
	var out := _result(normal,"encoded")
	if not out.ok:
		return out
	var body := _json(normal)
	var digest := _digest(body)
	if digest.size() != DIGEST_BYTES:
		return _no("digest_failed")
	var bytes := MAGIC.to_ascii_buffer()
	bytes.append_array(digest)
	bytes.append_array(body)
	out["bytes"] = bytes
	return out

static func _bounded_printable(bytes: PackedByteArray) -> bool:
	var depth := 0
	var quoted := false
	for c: int in bytes:
		# Normalized schema contains no escapes or extended characters at all;
		# do not feed pathological strings/depth to a permissive JSON parser.
		if c < 32 or c > 126 or c == 92:
			return false
		if c == 34:
			quoted = not quoted
		elif not quoted:
			if c == 123 or c == 91:
				depth += 1
				if depth > 8:
					return false
			elif c == 125 or c == 93:
				depth -= 1
				if depth < 0:
					return false
	return depth == 0 and not quoted

static func decode(bytes: Variant, trusted_catalog: Variant, floor_stamp: int = -1) -> Dictionary:
	# No failure returns a replacement checkpoint or writes anything.
	var begin := MAGIC.length() + DIGEST_BYTES
	if not bytes is PackedByteArray or bytes.size() <= begin or bytes.size() > MAX_BYTES:
		return _no("packet_size")
	if bytes.slice(0,MAGIC.length()) != MAGIC.to_ascii_buffer():
		return _no("unsupported_envelope")
	if floor_stamp < -1 or floor_stamp > checkpoint_stamp(MAX_DAY,DAY_MINUTES):
		return _no("invalid_clock_floor")
	var body: PackedByteArray = bytes.slice(begin)
	if _digest(body) != bytes.slice(MAGIC.length(),begin):
		return _no("corrupt_digest")
	if not _bounded_printable(body):
		return _no("unsafe_json_shape")
	var catalog := _catalog(trusted_catalog)
	if catalog.is_empty():
		return _no("invalid_catalog")
	var parser := JSON.new()
	if parser.parse(body.get_string_from_ascii()) != OK:
		return _no("invalid_json")
	var normal := _normal(parser.data,catalog)
	if normal.is_empty() or _json(normal) != body:
		return _no("unsupported_or_noncanonical_state")
	var out := _result(normal,"decoded")
	if not out.ok or int(out.stamp) < floor_stamp:
		return _no("refused_stale_checkpoint")
	return out

static func open_extension(container_version: Variant, present: bool, bytes: Variant,
		trusted_catalog: Variant, floor_stamp: int = -1) -> Dictionary:
	# This is a proposed caller adapter only. It does not parse, rewrite or
	# upgrade any real legacy world envelope; neither absent case seeds data.
	if not container_version is int or container_version not in [1,2]:
		return _no("unsupported_container")
	if not present:
		if bytes != null:
			return _no("inconsistent_absent_extension")
		return {"ok":true,"status":"legacy_unchanged"}
	if container_version != 2:
		return _no("extension_not_allowed_in_v1")
	return decode(bytes,trusted_catalog,floor_stamp)
