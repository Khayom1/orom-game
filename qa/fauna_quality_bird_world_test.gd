extends SceneTree
## LR-039 production-path witness. Only the starting positions are staged.
## The player enters a real vehicle through context; AI advances naturally.
## Host row filtering and replica clocks below are local adapter scenarios,
## not a substitute for the two-process ENet or physical device gates.
const Main = preload("res://game/main.tscn")
var game: Node3D
var checks: Array[Dictionary] = []
var horn_events := 0

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))

func heard(_at: Vector3, _loudness: float, kind: StringName) -> void:
	if kind == &"horn":
		horn_events += 1

func adapters(bird: Node3D) -> void:
	var objects: Node = game.products.objects
	var lan: Node = game.products.lan
	# No network connection or RPC. Stage an accepted row in this synchronous
	# frame only, then prove filtering before ordinary simulation resumes.
	lan.state = "hosting"
	lan.peers[42] = {}
	var accepted: Dictionary = lan._player_data({"position": bird.position, "velocity": Vector3.RIGHT})
	accepted.host_tick = Time.get_ticks_msec()
	lan.player_states[42] = accepted
	var rows: Array = game.life.bird_authority_observers()
	check("host exposes a known fresh player's finite motion, not a profile", rows.size() == 1 and rows[0].size() == 3 and rows[0].peer_id == 42 and rows[0].position == bird.position)
	accepted.host_tick = Time.get_ticks_msec() - 3100
	check("stale location is absent", game.life.bird_authority_observers().is_empty())
	lan.peers.erase(42)
	lan.player_states.erase(42)
	var snapshot: Dictionary = objects.capture_state()
	var row: Dictionary = snapshot.birds[0]
	row.state = "fly"
	row.age = 0.5
	row.flight_elapsed = 0.45
	row.flight_duration = 1.0
	row.landing = "rest"
	row.rotation = Vector3(0, -PI + 0.03, 0)
	lan.state = "connected"
	objects.role_changed(true)
	bird.rotation = Vector3(0, PI - 0.03, 0)
	objects.receive_state({"stones": [], "birds": [row], "clock": snapshot.clock})
	var need: float = bird.hunger
	objects._tick_birds(0.02)
	objects._tick_birds(0.02)
	check("replica accumulates sample age and flight phase between snapshots", absf(bird.state_age - 0.54) < 0.0001 and absf(bird.flight_elapsed - 0.49) < 0.0001, [bird.state_age,bird.flight_elapsed])
	check("replica rotates by the short arc", absf(bird.rotation.y) > 3.1, bird.rotation.y)
	for field in ["age", "heading", "flight_duration", "flight_height", "flight_elapsed", "flight_start", "landing"]:
		var invalid := row.duplicate()
		invalid[field] = {"age": NAN, "heading": INF, "flight_duration": 0.0, "flight_height": -0.1, "flight_elapsed": -1, "flight_start": Vector3.INF, "landing": "sleep"}[field]
		objects.receive_state({"stones": [], "birds": [invalid]})
	check("corrupt samples cannot replace the previous target or reset age", objects._bird_targets[0] == row and absf(objects._bird_sample_age[0] - 0.04) < 0.0001)
	objects._tick_birds(0.60)
	game.life.notify_birds(bird.position, 1.0, &"horn")
	check("replica cannot decide landing, consume food, or queue private alarms", bird.flight_elapsed == 1.0 and bird.state == "fly" and bird.hunger == need and bird._senses.debug_snapshot().pending_count == 0 and not bird.is_processing())
	lan.state = "offline"
	objects.role_changed(false)
	check("disconnect clears stale targets and restores ordinary authority", objects._bird_targets[0].is_empty() and objects._bird_sample_age[0] == 0.0 and bird.is_processing() and bird.quality_snapshot().authority)

func run() -> void:
	root.size = Vector2i(1280, 720)
	game = Main.instantiate()
	game.inspection = true
	root.add_child(game)
	var birds: Array = game.life.birds
	var car: RigidBody3D = game.products.fleet[0]
	var bird: Node3D = birds[0]
	check("main creates four goat records and seven independent imported sparrow rigs", game.rural_fauna.records.size() == 4 and birds.size() == 7 and birds.all(func(b): return b.skeleton != null and b.skeleton.get_bone_count() == 41))
	check("every active vehicle routes actual horn events to bird perception", game.products.fleet.all(func(c): return c.wildlife_disturbed.is_connected(game.life.notify_birds)), game.products.fleet.size())
	car.wildlife_disturbed.connect(heard)
	game.products.handle_action(&"horn")
	check("non-driver horn command does not reach birds", horn_events == 0)
	# Place one of the existing seven sparrows beside the beach (no new spawn,
	# synthetic colliders, privileged actor assignment or fake horn event).
	var shore: Vector3 = game.life.bird_ground_point(Vector3(7.0,0,9.5))
	bird.global_position = shore
	bird.goal = shore
	bird.state = "rest"
	bird.state_duration = 30.0
	var point: Vector3 = car.global_transform * Vector3(-1.7,0,.1)
	point.y = game._shore_height(point.x, point.z) + 0.04
	game.player.global_position = point
	game.player.reset_motion()
	game.player.first_person = true
	await frames(35)
	var direction: Vector3 = car.doors[0].interaction_point() - game.player.camera.global_position
	game.player.yaw = atan2(-direction.x,-direction.z)
	game.player.pitch = clampf(asin(direction.normalized().y),-1.18,.68)
	await frames(15)
	game.interaction.refresh_context()
	check("player sees reachable driver door", game.interaction.target == car.doors[0] and game.interaction.action == &"vehicle_enter")
	game.interaction.capture_context_target()
	game.products.handle_action(&"vehicle_enter")
	await frames(90)
	check("context boards player in actual driver seat", game.products.seat == 0 and car.seat_of(game.player) == 0 and not game.products.transition)
	var before := bird.global_position
	var settled: Dictionary = bird.quality_snapshot()
	check("actual beach supports both feet before horn", bird.state == "rest" and settled.contact.get("contact_valid", false), [before, settled.state, settled.contact.get("reason","")])
	game.products.handle_action(&"horn")
	var pending: Dictionary = bird._senses.debug_snapshot().pending
	var expected := 1.0 - before.distance_to(car.global_position) / 18.0
	check("muted inspection still delivers one typed distance-attenuated horn", not car.audio_enabled and horn_events == 1 and pending.get("kind") == &"horn" and absf(float(pending.get("strength", -1.0)) - expected) < 0.0001, [pending,expected])
	await frames(72)
	var info: Dictionary = bird._senses.debug_snapshot()
	var rise := bird.global_position.y - before.y
	check("sparrow leaves the playable shore after the driver's horn", bird.state == "fly" and rise > 0.25 and info.last_delivery.get("kind") == &"horn" and bird.quality_metrics.flight_steps > 0, [rise,bird.state,info.last_delivery,bird.quality_metrics])
	car.set_network_authority(false)
	car.honk()
	check("non-authoritative vehicle does not rebroadcast", horn_events == 1)
	car.set_network_authority(true)
	adapters(bird)
	var passed := checks.all(func(c): return c.passed)
	var report := {"passed":passed,"checks":checks,"engine":Engine.get_version_info().string, "scope":"Production game context + physical departure. Adapter rows staged locally; no network, visible render, audition, phone or performance claim."}
	DirAccess.make_dir_recursive_absolute("res://build")
	var file := FileAccess.open("res://build/fauna-quality-bird-world.json",FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("OROM_FAUNA_QUALITY_BIRD_WORLD_OK" if passed else "OROM_FAUNA_QUALITY_BIRD_WORLD_FAILED")
	game.queue_free()
	await frames(4)
	quit(0 if passed else 1)
