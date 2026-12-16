extends RefCounted
## LR-113-A inert classifier proposal for OROM's authored water membership,
## scoped upright sole evidence and the existing SwimMotion hysteresis.
## No runtime hook, physics provider, motion, contact effect or persistence.
const SCHEMA := "orom.lr113.inert-swim-ownership/2"
const START_SCHEMA := "orom.lr113.detached-swim-fixture-start/1"
const START_KIND := "detached_portable_fixture"
const ENTER_DEPTH := 1.24
const EXIT_DEPTH := 1.03
const ENTER_IMMERSION := 0.94
const EXIT_IMMERSION := 0.66
const WET_DEPTH := 0.08
const SURFACE_MARGIN := 0.10
const FOOT_CONTACT_Y_M := 0.08
# Stock capsule dimensions are source references, not clearance measurements.
# Even NPC's wider native capsule does not enlarge this fixture evidence cap.
const SOLE_FIXTURE_RADIUS_CAP_M := 0.29
const PLAYER_CAPSULE_RADIUS_M_REFERENCE := 0.29
const NPC_CAPSULE_RADIUS_M_REFERENCE := 0.30
const PLAYER_FLOOR_NORMAL_MIN := 0.6691306063588582 # cos(48°), #90 Player
const NPC_FLOOR_NORMAL_MIN := 0.7071067811865476 # cos(45°), #90 NPC
const MAX_TICK := 2147483646
const FRAME_KEYS := ["receiver","world","epoch","tick","role","origin","upright","water","sole"]
const WATER_KEYS := ["kind","receiver","world","epoch","tick","role","origin","level","bed"]
const SOLE_KEYS := ["kind","receiver","world","epoch","tick","role","origin","position","normal","confirmed"]
const HISTORY_KEYS := ["schema","receiver","world","epoch","tick","role","wet","active","entries","exits"]
const START_KEYS := ["schema","kind","receiver","world","epoch","tick","role","origin"]
# Exact authored #90 centreline order. Full segment traversal is read-only;
# stock spatial pruning retains this order and has a 0.25 m rounding slack.
const STREAM := [Vector3(510,108.6,1790),Vector3(485,101.6,1680),Vector3(425,90,1530),
	Vector3(415,79,1415),Vector3(385,74.6,1325),Vector3(260,65,1205),Vector3(135,50,1095),
	Vector3(-150,38,1000),Vector3(-95,27,900),Vector3(-140,23,735),Vector3(-155,18,600),
	Vector3(-110,13,460),Vector3(-45,6.5,320),Vector3(65,1.0,270),
	Vector3(190,.95,270),Vector3(230,.8,205),Vector3(250,.6,140),Vector3(250,.25,40),Vector3(240,0,5),Vector3(234,0,-24)]
const STREAM_HALF_WIDTH := 1.65

static func _fields(row: Dictionary, keys: Array) -> bool:
	if row.size()!=keys.size():
		return false
	for key in keys:
		if not row.has(key):
			return false
	return true

static func _key(value: Variant) -> bool:
	if typeof(value)!=TYPE_STRING or value.length()<1 or value.length()>48:
		return false
	for i in range(value.length()):
		var ch: int = value.unicode_at(i)
		if not ((ch>=97 and ch<=122) or (i>0 and ((ch>=48 and ch<=57) or ch==95))):
			return false
	return true

static func _counter(v: Variant, low: int) -> bool:
	return typeof(v)==TYPE_INT and v>=low and v<=MAX_TICK

static func _number(v: Variant) -> bool:
	return (typeof(v)==TYPE_INT or typeof(v)==TYPE_FLOAT) and is_finite(float(v)) and absf(float(v))<=4096.0

static func _pos(v: Variant) -> bool:
	return typeof(v)==TYPE_VECTOR3 and v.is_finite() and absf(v.x)<=4096.0 and absf(v.y)<=4096.0 and absf(v.z)<=4096.0

static func _same_sample(frame: Dictionary, row: Dictionary) -> bool:
	return typeof(row["receiver"])==TYPE_STRING and row["receiver"]==frame["receiver"] and \
		typeof(row["world"])==TYPE_STRING and row["world"]==frame["world"] and \
		_counter(row["epoch"],1) and row["epoch"]==frame["epoch"] and \
		_counter(row["tick"],0) and row["tick"]==frame["tick"] and \
		typeof(row["role"])==TYPE_STRING and row["role"]==frame["role"] and \
		_pos(row["origin"]) and row["origin"]==frame["origin"]

static func _matches_fixture_start(frame: Dictionary, start: Dictionary) -> bool:
	return _fields(start,START_KEYS) and typeof(start["schema"])==TYPE_STRING and start["schema"]==START_SCHEMA and \
		typeof(start["kind"])==TYPE_STRING and start["kind"]==START_KIND and _same_sample(frame,start)

static func _canonical_history(frame: Dictionary, old: Dictionary) -> bool:
	if not _fields(old,HISTORY_KEYS) or not _counter(old["tick"],0) or not _counter(old["epoch"],1):
		return false
	return typeof(old["schema"])==TYPE_STRING and old["schema"]==SCHEMA and \
		typeof(old["receiver"])==TYPE_STRING and old["receiver"]==frame["receiver"] and \
		typeof(old["world"])==TYPE_STRING and old["world"]==frame["world"] and \
		old["epoch"]==frame["epoch"] and old["tick"]+1==frame["tick"] and \
		typeof(old["role"])==TYPE_STRING and old["role"]==frame["role"] and \
		typeof(old["active"])==TYPE_BOOL and typeof(old["wet"])==TYPE_BOOL and \
		(not old["active"] or old["wet"]) and _counter(old["entries"],0) and _counter(old["exits"],0) and \
		old["entries"]-old["exits"]==int(old["active"])

static func _owned_upright_sole(frame: Dictionary, shell: Dictionary) -> bool:
	if not frame["upright"] or not _fields(shell,SOLE_KEYS) or not _same_sample(frame,shell):
		return false
	if typeof(shell["kind"])!=TYPE_STRING or shell["kind"] not in ["terrain","static_deck","static_rock"]:
		return false
	if typeof(shell["confirmed"])!=TYPE_BOOL or not shell["confirmed"] or not _pos(shell["position"]) or not _pos(shell["normal"]):
		return false
	var n: Vector3 = shell["normal"]
	var point: Vector3 = shell["position"]
	var feet: Vector3 = frame["origin"]
	var magnitude := n.length()
	if n.y<=0.0 or magnitude<=0.0 or absf(magnitude-1.0)>.001:
		return false
	var min_normal_y: float = PLAYER_FLOOR_NORMAL_MIN if frame["role"]=="local_player" else NPC_FLOOR_NORMAL_MIN
	return n.y>=min_normal_y*magnitude and absf(point.y-feet.y)<=FOOT_CONTACT_Y_M and \
		Vector2(point.x-feet.x,point.z-feet.z).length()<=SOLE_FIXTURE_RADIUS_CAP_M

static func authored_membership(at: Vector3) -> Dictionary:
	if not _pos(at):
		return {"kind":"unknown","level":-INF}
	if at.x>=-280.0 and at.x<=280.0 and at.z>=-280.0 and at.z<=5.0:
		return {"kind":"lake","level":0.0}
	var p := Vector2(at.x,at.z)
	var nearest := Vector2(100000.0,0.0)
	for i in range(STREAM.size()-1):
		var a: Vector3 = STREAM[i]
		var b: Vector3 = STREAM[i+1]
		var start := Vector2(a.x,a.z)
		var span := Vector2(b.x-a.x,b.z-a.z)
		var t := clampf((p-start).dot(span)/maxf(span.length_squared(),0.001),0.0,1.0)
		var hit := Vector2(p.distance_to(start+span*t),t)
		if hit.x<nearest.x:
			nearest=Vector2(hit.x,lerpf(a.y,b.y,hit.y))
	if nearest.x<=STREAM_HALF_WIDTH:
		return {"kind":"stream","level":nearest.y}
	return {"kind":"dry","level":-INF}

static func _no_effects(reason: String) -> Dictionary:
	return {"schema":SCHEMA,"status":"hold","reason":reason,"state":{}, "mode":"unobserved",
		"foot_contact_reference":false,"dry_footing_reference":false,"native_observed":false,"may_apply_motion":false,
		"may_emit_contact":false,"may_write_position_or_save":false,"may_claim_live_authority":false}

static func classify(frame: Dictionary, previous: Dictionary, fixture_start: Dictionary) -> Dictionary:
	if not _fields(frame,FRAME_KEYS) or not _key(frame["receiver"]) or not _key(frame["world"]) or \
			not _counter(frame["epoch"],1) or not _counter(frame["tick"],0) or not _pos(frame["origin"]) or \
			typeof(frame["upright"])!=TYPE_BOOL or typeof(frame["role"])!=TYPE_STRING or \
			typeof(frame["water"])!=TYPE_DICTIONARY or typeof(frame["sole"])!=TYPE_DICTIONARY:
		return _no_effects("invalid_fixture_frame")
	if frame["role"] not in ["local_player","local_npc"]:
		return _no_effects("nonlocal_pose_only")
	if previous.is_empty():
		if fixture_start.is_empty():
			if frame["tick"]!=0:
				return _no_effects("late_frame_requires_typed_fixture_start")
		elif not _matches_fixture_start(frame,fixture_start):
			return _no_effects("foreign_or_invalid_fixture_start")
	elif not fixture_start.is_empty():
		return _no_effects("fixture_start_conflicts_with_history")
	elif not _canonical_history(frame,previous):
		return _no_effects("stale_or_foreign_history")
	var water: Dictionary = frame["water"]
	if not _fields(water,WATER_KEYS) or not _same_sample(frame,water) or \
			typeof(water["kind"])!=TYPE_STRING or water["kind"] not in ["lake","stream","dry"] or not _number(water["bed"]):
		return _no_effects("authored_membership_or_bed_unproved")
	var member: bool = water["kind"]!="dry"
	if (member and not _number(water["level"])) or (not member and (typeof(water["level"])!=TYPE_FLOAT or water["level"]!=-INF)):
		return _no_effects("contradictory_or_missing_local_surface")
	var origin: Vector3 = frame["origin"]
	var authored := authored_membership(origin)
	if water["kind"]!=authored["kind"] or water["level"]!=authored["level"]:
		return _no_effects("wetness_not_bound_to_authored_membership")
	var foot: bool = _owned_upright_sole(frame,frame["sole"])
	var local_bed: float = float(water["bed"])
	if foot:
		local_bed = frame["sole"]["position"].y
	var level: float = float(water["level"])
	var depth: float = maxf(level-local_bed,0.0) if member else 0.0
	var immersion: float = maxf(level-origin.y,0.0) if member else 0.0
	var wet := member and depth>WET_DEPTH and origin.y<level+SURFACE_MARGIN
	var was_active: bool = previous.get("active",false)
	var active := member and (depth>EXIT_DEPTH and immersion>EXIT_IMMERSION if was_active else depth>=ENTER_DEPTH and immersion>=ENTER_IMMERSION)
	var entered := not was_active and active
	var exited := was_active and not active
	var entries: int = int(previous.get("entries",0))+int(entered)
	var exits: int = int(previous.get("exits",0))+int(exited)
	if entries>MAX_TICK or exits>MAX_TICK:
		return _no_effects("fixture_history_capacity")
	var result := _no_effects("fixture_source_classification_only")
	result["status"]="advice"
	result["mode"]="swim" if active else ("wade" if wet and foot else ("in_water_unproved_standing" if wet else ("dry_supported" if foot else "dry_unproved_standing")))
	result["state"]={"schema":SCHEMA,"receiver":frame["receiver"],"world":frame["world"],"epoch":frame["epoch"],"tick":frame["tick"],"role":frame["role"],"wet":wet,"active":active,"entries":entries,"exits":exits}
	result["authored_bed_reference"]=float(water["bed"])
	result["decision_bed_reference"]=local_bed
	result["sole_used"]=foot
	result["foot_contact_reference"]=foot and not active
	result["dry_footing_reference"]=foot and not wet and not active
	result["depth"]=depth
	result["immersion"]=immersion
	return result
