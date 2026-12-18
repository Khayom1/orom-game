extends SceneTree
# Optional OROM_ORIENTATION_PATH lets reviewers test a candidate outside the project.
var errors: Array[String] = []
var checks: int = 0
var largest_error_m: float = 0.0
func _initialize() -> void:
	call_deferred("_verify")

func ok(pass_test: bool, msg: String) -> void:
	checks += 1
	if not pass_test:
		errors.append(msg)

func point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])

func _verify() -> void:
	var dir := OS.get_environment("OROM_ORIENTATION_PATH")
	if dir.is_empty(): dir = "res://game/yozgand"
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "/orientation.json"))
	ok(doc is Dictionary, "missing baked orientation")
	var adapter: Script = load(dir + "/region_orientation.gd")
	ok(is_instance_valid(adapter), "orientation adapter missing")
	if not errors.is_empty():
		_finish()
		return
	var orient: RefCounted = adapter.new()
	ok(orient.setup(doc), "orientation rejected")
	ok(orient.road_title_at(550.0) == "РБ08", "primary route name")
	ok(orient.road_title_at(6900.0) == "Кӯчаи Чапаев", "named town approach")
	ok(orient.road_title_at(7198.0) == "Шаҳраки Панҷ", "no false maneuver at snap")
	ok(orient.points_for("dehbaland_future").is_empty(), "future area implies selectable pin")
	ok(not orient.gate_for("dehbaland_future").is_finite(), "future area implies destination")
	var packed: PackedScene = load("res://game/yozgand/yozgand_real.tscn")
	var world: Node3D = packed.instantiate()
	root.add_child(world)
	var road: Node3D = world.corridor
	var panj: Node3D = world.panj
	ok(world.build_ok and is_instance_valid(road) and is_instance_valid(panj), "the actual visit did not build")
	if not is_instance_valid(road) or not is_instance_valid(panj):
		_finish()
		return
	ok(absf(float(road.length_m) - float(doc.road_length_m)) < 0.018, "geographic route length inconsistent")
	panj.build_now()
	ok(panj.built, "civic art not built")
	ok(orient.points_for("panj").size() == 6, "town list size")
	for p: Dictionary in orient.points_for("panj"):
		var expected: Vector3 = panj.gates.get(str(p.kind), Vector3.INF)
		var q := point(p.anchor_xz)
		if expected.is_finite():
			largest_error_m = maxf(largest_error_m, q.distance_to(Vector2(expected.x,expected.z)))
		ok(expected.is_finite() and q.distance_to(Vector2(expected.x,expected.z)) <= 0.005, "gate misaligned %s" % str(p.id))
		ok(panj.contains_ground(q.x, q.y), "gate outside civic pad %s" % str(p.id))
		var join := point(p.approach_xz)
		ok(panj.contains_ground(join.x, join.y), "approach off civic pad %s" % str(p.id))
	ok(orient.points_for("yozgand").size() == 8, "village list size")
	for p: Dictionary in orient.points_for("yozgand"):
		var q := point(p.anchor_xz)
		var y: float = world.visit_floor_at(q.x,q.y)
		ok(is_finite(y) and world.valid_visit_position(Vector3(q.x,y,q.y)), "village marker outside visit %s" % str(p.id))
		var path := "CivicDestinations/" + str(p.kind)
		ok(world.has_node(path), "village asset missing %s" % str(p.id))
	var d: Dictionary = doc.duplicate(true)
	d.zones[-1].anchor_xz = [0.0,0.0]
	ok(not orient.setup(d), "future area invalid pin admitted")
	world.queue_free()
	await process_frame
	_finish()

func _finish() -> void:
	print("%d/%d orientation checks; max native gate alignment error %.6f m" % [checks-errors.size(),checks,largest_error_m])
	for e in errors:
		printerr(e)
	quit(0 if errors.is_empty() else 1)
