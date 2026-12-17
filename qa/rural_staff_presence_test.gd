extends SceneTree
## Actual Main wiring and production code, with controlled actor records.
const Main = preload("res://game/main.tscn")
const Climate = preload("res://game/climate.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world := Main.instantiate()
	world.inspection = true
	root.add_child(world)
	for i in 24:
		await physics_frame
	var life: Node3D = world.rural_life
	life.set_process(false)
	life.apply_conditions(Climate.sample(10.0))
	var baker: Dictionary = life.records.bog_rustam
	var service: Dictionary = life.services.bogiston
	var at: Vector3 = life.anchors.bogiston.goals.bogiston_staff.at
	baker.activity = "work"
	baker.arrived = true
	baker.goal = "bogiston_staff"
	baker.position = at + Vector3.RIGHT * 3.0
	var initial_stock: int = service.stock
	var checks := {}
	life._step_activity(baker, 30.0)
	checks.away = baker.work_seconds == 0.0 and service.stock == initial_stock and not life.service_status("bogiston").open

	# A seat or waypoint at another post cannot stand in for the assigned post.
	baker.position = at
	baker.goal = "bogiston_assistant"
	life._step_activity(baker, 30.0)
	checks.other_post = baker.work_seconds == 0.0 and service.stock == initial_stock and not life.service_status("bogiston").open

	# Start each case from the same counters, even on the known failing baseline.
	baker.work_seconds = 0.0
	service.stock = initial_stock
	service.production_seconds = 0.0
	service.produced_today = 0
	baker.goal = "bogiston_staff"
	life._step_activity(baker, 30.0)
	checks.assigned = baker.work_seconds == 30.0 and service.stock == initial_stock + 4 and life.service_status("bogiston").open
	life.apply_conditions(Climate.sample(20.0))
	life._step_activity(baker, 30.0)
	checks.closed = baker.work_seconds == 30.0 and service.stock == initial_stock + 4 and not life.service_status("bogiston").open
	world.world_stream.shutdown()
	world.queue_free()
	await process_frame
	await process_frame
	print("OROM_RURAL_STAFF_PRESENCE ", JSON.stringify(checks))
	quit(0 if checks.values().all(func(result: bool) -> bool: return result) else 1)
