extends RefCounted
## LR-106 optional surface/go-between data. Original ground/collision remains authoritative.
## No dependency on Main, homes, save data, world instances, or UI.
const CUT := "7b36ad06126304417e9453978838509971eb0a41"
const PROFILE := "lr106-travel-spine-source-v3"
const NORTH_START := 194.0
const NORTH_END := 216.0
const NORTH_HALF_WIDTH := 3.3
const NORTH_SHOULDER_HALF_WIDTH := 4.5
const BOG_JOIN := Vector3(-250.0, 34.0, 789.6)
const CHA_JOIN := Vector3(280.0, 92.0, 1536.0)
# Exact old interior orchard junction at 72/86, then a C1-tangent north bend
# sampled at i/12. The old entry/end remains intact; passive physics still held.
const BOG_JOIN_T := 72.0/86.0
const BOG_BEZIER_XZ := [Vector2(-308.0000000000,799.1860465116),Vector2(-294.0000000000,800.0000000000),Vector2(-294.0000000000,789.6000000000),Vector2(-281.0000000000,789.6000000000)]
const BOG_SPUR := [
	Vector3(-308.0000000000,33.5116279070,799.1860465116),
	Vector3(-304.7760416667,33.6236770697,799.1684189276),
	Vector3(-302.0416666667,33.7179125288,798.7585917313),
	Vector3(-299.7031250000,33.7977453107,798.0316133721),
	Vector3(-297.6666666667,33.8666117923,797.0625322997),
	Vector3(-295.8385416667,33.9295188415,795.9263969638),
	Vector3(-294.1250000000,33.9862133905,794.6982558140),
	Vector3(-292.4322916667,34.0000000000,793.4531572997),
	Vector3(-290.6666666667,34.0000000000,792.2661498708),
	Vector3(-288.7343750000,34.0000000000,791.2122819767),
	Vector3(-286.5416666667,34.0000000000,790.3666020672),
	Vector3(-283.9947916667,34.0000000000,789.8041585917),
	Vector3(-281.0000000000,34.0000000000,789.6000000000),
	BOG_JOIN
]
const CHA_SPUR := [Vector3(324.0,92.0,1530.0), Vector3(320.0,92.0,1533.0), Vector3(314.0,92.0,1535.4),
	Vector3(306.0,92.0,1536.0), Vector3(280.0,92.0,1536.0)]
const BOG_HALF_WIDTH := 2.6
const CHA_HALF_WIDTH := 2.5
const SOFT_EDGE_M := 1.2
const BOG_BOUNDS := Rect2(-313.0,785.0,68.0,20.0)
const CHA_BOUNDS := Rect2(275.0,1525.0,54.0,16.0)
const ALIASES := {"sarband":"Ёҳғанд", "bogiston":"Чикал", "chashmasor":"Дебланд"}
static var _armed := false

static func arm_before_scene(tree: SceneTree, profile: String, owner_cut: String, approved: bool = false) -> bool:
	# Structural local source gate only. An external reviewed launcher still owns real authority.
	# Main-thread setup before any world/worker exists; workers only read the frozen value.
	if not approved or _armed or not Thread.is_main_thread() or not is_instance_valid(tree) \
			or tree != Engine.get_main_loop() or is_instance_valid(tree.current_scene) \
			or not is_instance_valid(tree.root) or tree.root.get_child_count(true) != 0 \
			or profile != PROFILE or owner_cut != CUT:
		return false
	_armed = true
	return true

static func is_armed() -> bool:
	return _armed

static func north_contains(x: float, z: float, half_width: float) -> bool:
	return is_finite(x) and is_finite(z) and half_width > 0.0 \
		and z >= NORTH_START and z <= NORTH_END and absf(x) < half_width

static func _sample(points: Array, half_width: float, at: Vector2) -> Vector3:
	var best := Vector3(INF, 0.0, half_width)
	for i: int in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var start := Vector2(a.x, a.z)
		var span := Vector2(b.x - a.x, b.z - a.z)
		var t: float = clampf((at - start).dot(span) / span.length_squared(), 0.0, 1.0)
		var dist: float = at.distance_to(start + span * t)
		if dist < best.x:
			best = Vector3(dist, lerpf(a.y, b.y, t), half_width)
	return best

static func corridor_surface(previous: Vector3, at: Vector2) -> Vector3:
	# Query is pure and bounded. Terrain heights still use the existing stock sampler.
	var added: Vector3
	if BOG_BOUNDS.has_point(at):
		# Keep every already-classified legacy road sample untouched at crossings.
		if previous.x<previous.z:
			return previous
		added = _sample(BOG_SPUR, BOG_HALF_WIDTH, at)
	elif CHA_BOUNDS.has_point(at):
		added = _sample(CHA_SPUR, CHA_HALF_WIDTH, at)
	else:
		return previous
	# Compare signed verge distances, not bare distance across unequal widths.
	# Thus existing gravel stays gravel where the two roads overlap.
	if added.x >= added.z + SOFT_EDGE_M or previous.x - previous.z <= added.x - added.z:
		return previous
	return added

static func chikal_distance(at: Vector2) -> float:
	# Passive measurement only; this does not authorize access or activate a road.
	if not at.is_finite() or not BOG_BOUNDS.has_point(at):
		return INF
	return _sample(BOG_SPUR,BOG_HALF_WIDTH,at).x

static func surveyed_graph(stock_roads: Array) -> Array:
	# Read-only route work: keep the original route arrays, point order and positions.
	# Insert exactly two collinear T junctions into copies; no diagonal between hills.
	# This is not a traversability, tyre, save, or habitation proof.
	var roads: Array = stock_roads.duplicate(true)
	var valley_seen: bool = false
	var orchard_seen: bool = false
	var meadow_seen: bool = false
	for road: Dictionary in roads:
		var points: Array = road["points"]
		if road["id"] == "valley":
			if valley_seen or points.size() < 2 or points[0] != Vector3(0.0,6.5,194.0):
				return []
			var b: int = points.find(Vector3(-250.0,34.0,752.0))
			var c: int = points.find(Vector3(280.0,92.0,1482.0))
			if b < 0 or c <= b or b + 1 >= points.size() or c + 1 >= points.size():
				return []
			if points[b+1] != Vector3(-250.0,34.0,848.0) or points[c+1] != Vector3(280.0,92.0,1578.0):
				return []
			points.insert(c+1, CHA_JOIN)
			points.insert(b+1, BOG_JOIN)
			valley_seen = true
		elif road["id"] == "orchard":
			if orchard_seen or points.size()!=5 or points[-2]!=Vector3(-380.0,31.0,795.0) \
					or points[-1]!=Vector3(-294.0,34.0,800.0):
				return []
			var old_join: Vector3 = (points[-2] as Vector3).lerp(points[-1],BOG_JOIN_T)
			if not old_join.is_equal_approx(BOG_SPUR[0]):
				return []
			points.insert(points.size()-1,BOG_SPUR[0])
			orchard_seen = true
		elif road["id"] == "meadow":
			if meadow_seen or points.is_empty() or points.back() != CHA_SPUR[0]:
				return []
			meadow_seen = true
	if not valley_seen or not orchard_seen or not meadow_seen:
		return []
	roads.append({"id":"lr106_chikal_west_north_v3", "name":"Пайванди шимолу ғарбии Чикал", "width":BOG_HALF_WIDTH, "points":BOG_SPUR.duplicate()})
	roads.append({"id":"lr106_debland_east", "name":"Пайванди шарқии Дебланд", "width":CHA_HALF_WIDTH, "points":CHA_SPUR.duplicate()})
	return roads

