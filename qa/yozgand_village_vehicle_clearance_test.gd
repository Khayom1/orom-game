extends SceneTree
## Native body sweep on every authored village street. This is geometry QA,
## not an Android performance or manually driven route test.
const VILLAGE := preload("res://game/yozgand/yozgand.json")
var probes := 0
var blocks := 0

func _initialize() -> void:
	run.call_deferred()

func is_building(node: Node) -> bool:
	while is_instance_valid(node):
		if node.name in [&"ExteriorOnlyBuildings", &"TwentyEnterableFamilyHomes", &"CivicDestinations"]:
			return true
		node = node.get_parent()
	return false

func run() -> void:
	var area: Node3D = (load("res://game/yozgand/yozgand_real.tscn") as PackedScene).instantiate()
	root.add_child(area)
	for _frame in 1200:
		await physics_frame
		if area.build_ok:
			break
	if not area.build_ok:
		printerr("VILLAGE_CLEARANCE_FAIL district not ready")
		quit(1)
		return
	var family_count: int = int(area.counts.family_interiors)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.75, 1.35, 1.1)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	var state := root.get_world_3d().direct_space_state
	for road: Dictionary in VILLAGE.data.roads:
		for i in range(1, road.points.size()):
			var a := Vector2(float(road.points[i-1][0]), float(road.points[i-1][1]))
			var b := Vector2(float(road.points[i][0]), float(road.points[i][1]))
			var direction := (b - a).normalized()
			if direction.is_zero_approx():
				continue
			var side := Vector2(-direction.y, direction.x)
			var count := maxi(1, ceili(a.distance_to(b) / 0.8))
			var lane_offset := maxf(0.0, float(road.width_m) * 0.5 - 1.1)
			var orientation := Basis.looking_at(Vector3(direction.x, 0, direction.y), Vector3.UP)
			for j in range(count + 1):
				var sample := a.lerp(b, float(j) / count)
				if j % 12 == 0:
					area.set_visit_focus(Vector3(sample.x, area.visit_floor_at(sample.x, sample.y), sample.y))
					await physics_frame
					await physics_frame
				for lateral: float in [-lane_offset, 0.0, lane_offset]:
					var p := sample + side * lateral
					query.transform = Transform3D(orientation, Vector3(p.x, area.visit_floor_at(p.x, p.y) + 0.83, p.y))
					probes += 1
					for hit in state.intersect_shape(query, 24):
						if is_building(hit.get("collider")):
							blocks += 1
							if blocks <= 20:
								printerr("VILLAGE_BLOCK ", road.id, " at ", p, " body ", hit.collider.get_path())
							break
	print("VILLAGE_CLEARANCE roads=", VILLAGE.data.roads.size(), " probes=", probes, " building_blocks=", blocks, " family_houses=", family_count, " exterior_buildings=", area.counts.exteriors.buildings)
	quit(1 if blocks > 0 or probes < 1000 or family_count != 20 else 0)
