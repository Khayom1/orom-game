extends SceneTree
## Isolated real Sarband settlement. Exercise Player, TouchControls and the
## exact Interaction controller without reusing any external user state.
const Settlement = preload("res://game/settlement.gd")
const Layout = preload("res://game/village_layout.gd")
const Climate = preload("res://game/climate.gd")
const Player = preload("res://game/player.gd")
const Controls = preload("res://game/touch_controls.gd")
const Interaction = preload("res://game/interaction.gd")

var checks := 0
var failures := 0
var player: Player
var controls: Controls
var interaction: Interaction
var home: Node3D
var maximum_step := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	if not passed:
		failures += 1
	print("PASS " if passed else "FAIL ", label, " ", detail)

func frames(count: int) -> void:
	for frame in count:
		await physics_frame

func at(local: Vector3) -> Vector3:
	return home.to_global(local)

func hit(from: Vector3, to: Vector3, mask := 1) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, [player.get_rid()])
	return home.get_world_3d().direct_space_state.intersect_ray(query)

func clear_feet(feet: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = player.collision_shape.shape
	query.transform.origin = feet + Vector3.UP * 0.89
	query.collision_mask = 1 | 16
	return home.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func walk_to(local: Vector3, limit := 210) -> bool:
	var target := at(local)
	for tick in limit:
		var offset := target - player.global_position
		offset.y = 0.0
		if offset.length() <= 0.075:
			break
		var direction := Basis(Vector3.UP, -player.yaw) * offset.normalized()
		controls.move_vector = Vector2(direction.x, direction.z) * clampf(offset.length() * 1.5, 0.22, 0.62)
		var previous := player.global_position
		await physics_frame
		maximum_step = maxf(maximum_step, previous.distance_to(player.global_position))
	controls.move_vector = Vector2.ZERO
	await frames(10)
	var error := target - player.global_position
	return Vector2(error.x, error.z).length() < 0.15 and player.is_on_floor()

func look(world: Vector3) -> void:
	var offset := world - (player.global_position + Vector3.UP * 1.55)
	player.yaw = atan2(-offset.x, -offset.z)
	player.pitch = clampf(atan2(offset.y, Vector2(offset.x, offset.z).length()), -1.18, 0.68)
	await frames(40)
	interaction.refresh_context()

func run() -> void:
	for path in ["game/settlement.gd", "game/model.gd", "game/village_layout.gd",
			"game/interaction.gd", "game/player.gd", "qa/settlement_guest_room_test.gd"]:
		print(path, " ", FileAccess.get_sha256("res://" + path))
	var world := Node3D.new()
	root.add_child(world)
	var base := StaticBody3D.new()
	base.position = Vector3(0, Layout.LEVEL - .5, 154)
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(130, 1, 140)
	var floor_collision := CollisionShape3D.new()
	floor_collision.shape = floor_shape
	base.add_child(floor_collision)
	world.add_child(base)
	var village := Settlement.new()
	var climate := Climate.new()
	village.configure(func(_x: float, _z: float) -> float: return Layout.LEVEL, climate)
	world.add_child(village)
	home = village.buildings[1]
	var data: Dictionary = village.homes[1]
	check("same household, public geometry footprint and ten working doors", data.id == "home_02"
		and data.household == "family_02" and village.homes.size() == 3 and village.doors.size() == 10
		and village.community_seats.size() == 13)
	check("stable registered sofa and bed identities", data.seats[0].id == "home_02_sofa_a"
		and data.seats[1].id == "home_02_sofa_b" and data.beds[0].id == "home_02_bed_1"
		and data.beds[1].id == "home_02_bed_2")
	var first: Dictionary = data.seats[0]
	var second: Dictionary = data.seats[1]
	var side := home.to_local(second.feet)
	check("family alcove offers perpendicular, inward-facing seats in covered room",
		absf(angle_difference(first.yaw, second.yaw) - PI/2.0) < .01
		and side.distance_to(Vector3(1.90,.02,-2.44)) < .01
		and data.indoor_bounds.has_point(second.feet) and village.under_roof(second.feet + Vector3.UP))
	var ordinary: Dictionary = village.homes[0].seats[1]
	check("another household retains its original room and seat yaw",
		(village.buildings[0] as Node3D).to_local(ordinary.feet).distance_to(Vector3(1.62,.02,-1.03)) < .01
		and absf(angle_difference(village.homes[0].seats[0].yaw, ordinary.yaw)) < .01)
	controls = Controls.new()
	world.add_child(controls)
	player = Player.new()
	player.controls = controls
	player.first_person = true
	player.position = at(Vector3(-3.6,.02,-7.17))
	player.terrain_height = village.ground_height
	player.water_height = func(_x: float, _z: float) -> float: return -INF
	world.add_child(player)
	interaction = Interaction.new()
	interaction.setup(player, controls)
	world.add_child(interaction)
	await frames(15)
	var door: Node3D = village.doors[3]
	check("rotated entrance physically blocks the player until opened",
		not await walk_to(Vector3(-3.6,.02,-4.18), 70)
		and home.to_local(player.global_position).z < -5.50 and not door.is_open)
	await look(door.interaction_point())
	check("player aims at the original physical handle and opens the correct door",
		interaction.target == door and interaction.execute(&"door_open"))
	await frames(44)
	check("walks from porch through the door on an unbroken floor",
		await walk_to(Vector3(-3.6,.02,-4.14)) and maximum_step < .10)
	check("passage through the dining room reaches the right bedroom corridor",
		await walk_to(Vector3(3.55,.02,-4.05)) and await walk_to(Vector3(3.55,.02,-.20)))
	for seat in [first, second]:
		var feet: Vector3 = seat.feet
		var cushion := feet + Basis(Vector3.UP, seat.yaw) * Vector3(0,0,.46)
		var support := hit(cushion + Vector3.UP*.9, cushion + Vector3.UP*.15)
		check("safe capsule clearance and actual seat support: " + seat.id,
			clear_feet(feet) and not support.is_empty()
			and support.position.y - Layout.LEVEL > .47 and support.position.y - Layout.LEVEL < .67)
	var top := hit(at(Vector3(.42,1.2,-2.8)), at(Vector3(.42,.35,-2.8)))
	check("low dining table has collision aligned to the usable top",
		not top.is_empty() and absf(top.position.y - Layout.LEVEL - .61) < .015)
	var niche := hit(at(Vector3(-.13,1.15,-4.84)), at(Vector3(-.13,.2,-4.84)))
	check("window-side storage is solid without entering the main aisle",
		not niche.is_empty() and absf(niche.position.y - Layout.LEVEL - .76) < .025)
	# Walk around the furniture before using the new seat; no position reset.
	var approached := await walk_to(Vector3(3.55,.02,-3.92)) and await walk_to(Vector3(1.53,.02,-3.72)) and await walk_to(Vector3(1.53,.02,-2.70))
	check("enters the dining alcove around its furniture with the normal walking solver", approached, home.to_local(player.global_position))
	await look(second.feet + Vector3.UP*.25)
	# Real interaction visibility first; then the product's existing sit/stand.
	check("gaze chooses the perpendicular seat through unobstructed reach",
		interaction.target == home.get_node("home_02_sofa_b") and interaction.action == &"sit", interaction.action)
	check("seat can be used and left by the player without intersecting a prop",
		interaction.execute(&"sit") and player.sitting and clear_feet(player.global_position)
		and player.global_position.distance_to(second.feet) < .01 and interaction.execute(&"stand") and not player.sitting)
	var lamps: Array[OmniLight3D] = []
	for child in home.get_children():
		if child is OmniLight3D and child.position.is_equal_approx(Vector3(.62,2.52,-2.35)):
			lamps.append(child)
	village.set_observer(at(Vector3(.62,.02,-2.35)))
	var daylight := Climate.sample(11)
	village.update_climate(daylight)
	await frames(21)
	var day_energy: float = lamps[0].light_energy if lamps.size() == 1 else -1.0
	village.update_climate(Climate.sample(23))
	await frames(21)
	check("single warm alcove lamp responds at night with no shadow budget increase",
		lamps.size() == 1 and village.lights.size() == 16 and lamps[0].visible and not lamps[0].shadow_enabled
		and is_equal_approx(day_energy, .32 + float(daylight.cloud) * .52 * 1.35)
		and is_equal_approx(lamps[0].light_energy, 1.67) and lamps[0].light_energy > day_energy + .60,
		{"fixture_lamps": lamps.size(), "all_lamps": village.lights.size(), "day": day_energy,
			"night": lamps[0].light_energy if lamps.size() == 1 else null})
	village.set_observer(Vector3.ZERO)
	await frames(21)
	check("no district lamps stay active at a distant observer", village.diagnostics().active_lights == 0)
	print("OROM_SARBAND_HOUSING ", checks - failures, "/", checks, " peak_m=", maximum_step)
	world.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures > 0 else 0)
