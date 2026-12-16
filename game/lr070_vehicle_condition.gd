extends RefCounted
## Isolated fictional-game cosmetic state. No node, body, file, timer, clock,
## network or force API. Caller supplies already observed local contacts only.
const ZONES := [&"front",&"rear",&"left",&"right"]
const MAX_CONTACTS := 8
const MAX_RECENT := 24
const MAX_MARK_LEVEL := 5
const MAX_CLOCK_MS := 864000000
const MAX_WITNESS_AGE_MS := 190
const SAME_BODY_GAP_MS := 360
const RECENT_WINDOW_MS := 1600
const MIN_MOTION_SIGNAL := .24
const MIN_IMPULSE_SIGNAL := .26
const FIELDS := ["other","episode","onset_ms","face_point","inward","ground_axis","motion","impulse"]

var _strength: Array[int] = [0,0,0,0]
var _recent: Dictionary = {}
var _last_ms := -1
var _cleared_ms := -1

static func _checked_number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func _whole_id(value: Variant, low: int, high: int) -> bool:
	return value is int and int(value) >= low and int(value) <= high

static func _valid_shape(row: Variant, timestamp: int) -> bool:
	if not row is Dictionary or row.size() != FIELDS.size():
		return false
	for field: String in FIELDS:
		if not row.has(field):
			return false
	if not _whole_id(row.other,1,2147483647) or not _whole_id(row.episode,1,2147483647) \
			or not _whole_id(row.onset_ms,0,timestamp) or not row.face_point is Vector3 or not row.inward is Vector3:
		return false
	var p: Vector3 = row.face_point
	var n: Vector3 = row.inward
	return p.is_finite() and n.is_finite() \
		and maxf(absf(p.x),maxf(absf(p.y),absf(p.z))) <= 1.45 \
		and n.length_squared() >= .90 and n.length_squared() <= 1.10 \
		and _checked_number(row.ground_axis,-1.001,1.001) \
		and _checked_number(row.motion,0.0,1.0) and _checked_number(row.impulse,0.0,1.0)

static func _zone(face_point: Vector3, inward_direction: Vector3, ground_axis: float) -> int:
	# Points use body-relative unit extents; -Z is forward. Local inward
	# normal must corroborate the face. Roof, underbody and ground are ignored.
	if absf(face_point.y) >= .88 or absf(ground_axis) > .40 or absf(inward_direction.y) > .50:
		return -1
	if face_point.z <= -.72 and inward_direction.z >= .76:
		return 0
	if face_point.z >= .72 and inward_direction.z <= -.76:
		return 1
	if face_point.x <= -.72 and inward_direction.x >= .76:
		return 2
	if face_point.x >= .72 and inward_direction.x <= -.76:
		return 3
	return -1

static func _better(a: Dictionary, b: Dictionary) -> bool:
	if a.score != b.score:
		return float(a.score) > float(b.score)
	if a.zone != b.zone:
		return int(a.zone) < int(b.zone)
	return int(a.episode) < int(b.episode)

func observe_batch(stamp_ms: int, contacts: Variant, local_authority: bool) -> Dictionary:
	if not local_authority:
		return {"ok":false,"reason":"authority","changes":0}
	if stamp_ms <= _last_ms or not _whole_id(stamp_ms,0,MAX_CLOCK_MS):
		return {"ok":false,"reason":"clock","changes":0}
	if not contacts is Array or contacts.size() > MAX_CONTACTS:
		return {"ok":false,"reason":"batch_limit","changes":0}
	for row: Variant in contacts:
		if not _valid_shape(row,stamp_ms):
			return {"ok":false,"reason":"sample","changes":0}
	# A truly empty tick doesn't change visual state and performs no contact
	# processing. Epoch bookkeeping is pruned only on an authoritative event.
	_last_ms = stamp_ms
	if contacts.is_empty():
		return {"ok":true,"reason":"idle","changes":0}
	var expired: Array[int] = []
	for other: int in _recent:
		var prior: Dictionary = _recent[other]
		if stamp_ms - int(prior.last_ms) > RECENT_WINDOW_MS:
			expired.append(other)
	for other: int in expired:
		_recent.erase(other)
	var winners := {}
	for row: Dictionary in contacts:
		if int(row.onset_ms) <= _cleared_ms or stamp_ms - int(row.onset_ms) > MAX_WITNESS_AGE_MS:
			continue
		if float(row.motion) < MIN_MOTION_SIGNAL or float(row.impulse) < MIN_IMPULSE_SIGNAL:
			continue
		var region := _zone(row.face_point,row.inward,float(row.ground_axis))
		if region < 0:
			continue
		var collider: int = row.other
		var earlier: Dictionary = _recent.get(collider,{})
		if not earlier.is_empty() and (int(row.episode) <= int(earlier.episode) \
				or stamp_ms - int(earlier.last_ms) < SAME_BODY_GAP_MS):
			continue
		var salience := minf(float(row.motion),float(row.impulse))
		var event := {"score":salience,"zone":region,"episode":int(row.episode)}
		if not winners.has(collider) or _better(event,winners[collider]):
			winners[collider] = event
	var order := winners.keys()
	order.sort()
	var changed := 0
	var qualifying := 0
	for collider: int in order:
		if not _recent.has(collider) and _recent.size() >= MAX_RECENT:
			continue
		var event: Dictionary = winners[collider]
		var region: int = event.zone
		var quantized := 1 + floori(clampf((float(event.score)-MIN_IMPULSE_SIGNAL)/(1.0-MIN_IMPULSE_SIGNAL),0.0,1.0) * 3.0)
		var next := mini(MAX_MARK_LEVEL,_strength[region] + quantized)
		qualifying += 1
		_recent[collider] = {"episode":event.episode,"last_ms":stamp_ms}
		if next != _strength[region]:
			_strength[region] = next
			changed += 1
	return {"ok":true,"reason":"observed","changes":changed,"qualified":qualifying}

func reset_preview(stamp_ms: int, local_authority: bool) -> bool:
	if not local_authority or stamp_ms <= _last_ms or not _whole_id(stamp_ms,0,MAX_CLOCK_MS):
		return false
	_last_ms = stamp_ms
	_cleared_ms = stamp_ms
	_strength.fill(0)
	_recent.clear()
	return true

func overlay_style(zone: StringName) -> Dictionary:
	var index := ZONES.find(zone)
	if index < 0:
		return {}
	var n := _strength[index]
	var ratio := float(n) / float(MAX_MARK_LEVEL)
	var colour := Color(.27,.23,.18,ratio * .69)
	return {"level":n,"visible":n>0,"tint":colour,"roughness":lerpf(.61,.97,ratio)}

func diagnostics() -> Dictionary:
	# No caller-visible body identities, session identifiers or mutable arrays.
	return {"levels":_strength.duplicate(),"active_recent":_recent.size()}
