extends SceneTree
## UNRUN fixture. Requires the exact patched review tree and a fresh disposable
## Godot user-data root. Never point this at an installed game or a real slot.
const Scene = preload("res://game/main.tscn")
const Save = preload("res://game/world_save.gd")
const MARKER := ".orom-checkpoint-native-exclusive-fixture"
const SLOT := "user://OROM-world-v2-slot-08.save"
const POSE := Vector3(0.0, 6.5, 154.0)
const MODES := ["valid", "quarantine", "missing", "timeout", "guest"]

var game: Node3D
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool) -> void:
	if not ok:
		failed += 1
	print(("PASS " if ok else "FAIL ") + label)

func _safe_fixture_root(mode: String) -> bool:
	var expected := OS.get_environment("OROM_CHECKPOINT_NATIVE_FIXTURE_HOME")
	var actual := OS.get_user_data_dir().simplify_path()
	var nonce := OS.get_environment("OROM_CHECKPOINT_NATIVE_FIXTURE_NONCE")
	if expected.is_empty() or expected.simplify_path() != actual or not actual.get_file().begins_with("orom-checkpoint-native-fixture-"):
		return false
	if nonce.length() < 32 or mode not in MODES:
		return false
	var dir := DirAccess.open("user://")
	if dir == null or dir.is_link(MARKER):
		return false
	dir.include_hidden = true
	if dir.list_dir_begin() != OK:
		return false
	var found := []
	var entry := dir.get_next()
	while not entry.is_empty():
		found.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	return found == [MARKER] and FileAccess.get_file_as_string("user://" + MARKER) == nonce

func _write_fixture(path: String, value: String) -> bool:
	# Only caller-defined files in the already-proved exclusive fixture root.
	if path not in [SLOT, SLOT + ".rejected"]:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(value)
	file.flush()
	file.close()
	return true

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := str(args[0]) if args.size() == 1 else ""
	if not _safe_fixture_root(mode):
		push_error("Wrong or nonempty user-data root; refusing checkpoint fixture.")
		quit(3)
		return
	# Inspection is stock QA behavior: prevent all original startup saves.
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	if not is_instance_valid(game.world_save) or not is_instance_valid(game.products):
		quit(4)
		return
	game.frame_sampling_active = false
	var original: Node = game.world_save
	var seeded: Dictionary = original.capture_state()
	if mode != "missing" and mode != "guest":
		seeded.erase("ridge_revision")
		seeded.player.position = POSE
		seeded.player.yaw = 0.375
		seeded.player.first_person = true
		check("valid old-format fixture bytes are written only in scratch", original._valid(seeded) and Save.write_file(SLOT, seeded) == OK)
		if mode == "quarantine":
			check("valid scratch backup exists", Save.write_file(SLOT, seeded) == OK and not Save.read_file(SLOT + ".bak").is_empty())
			check("scratch primary corruption and occupied quarantine are distinct", _write_fixture(SLOT, "BAD-PRIMARY") and _write_fixture(SLOT + ".rejected", "DO-NOT-REPLACE"))
	var primary := FileAccess.get_file_as_bytes(SLOT) if FileAccess.file_exists(SLOT) else PackedByteArray()
	var backup := FileAccess.get_file_as_bytes(SLOT + ".bak") if FileAccess.file_exists(SLOT + ".bak") else PackedByteArray()
	var rejected := FileAccess.get_file_as_bytes(SLOT + ".rejected") if FileAccess.file_exists(SLOT + ".rejected") else PackedByteArray()
	original.free()
	# Fixture-only stock input suppression; production requires the real
	# reviewed ProductWorld/Main input arbiter and menu-issued slot lease.
	game.settings_panel.visible = true
	game.inspection = false
	var receiver: Node = Save.new()
	var prepared: bool = receiver.prepare_managed_start("lan_guest" if mode == "guest" else "continue", "" if mode == "guest" else SLOT)
	check("managed receiver armed while detached", prepared)
	game.world_save = receiver
	game.add_child(receiver)
	receiver.setup(game)
	check("setup remains held with neither payload decode nor movement", receiver.managed_startup_status() == "held" and receiver.restores == 0 and receiver._pending.is_empty() and not receiver.enabled and not game.player.enabled and not game.controls.enabled)
	receiver.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	receiver.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check("early Continue admission refuses", not receiver.admit_managed_solo(SLOT, "checkpoint_restored"))
	var queued: bool = receiver.start_managed_continue(SLOT, "checkpoint")
	if mode == "guest":
		check("dedicated LAN receiver never uses solo slot", not queued and receiver.save_now() == ERR_UNAVAILABLE and receiver.restores == 0)
	elif mode == "missing":
		check("missing save never proceeds as a New game", not queued and receiver.managed_startup_status() == "blocked" and not game.player.enabled and not game.controls.enabled and receiver.save_now() == ERR_UNAVAILABLE)
	elif mode == "timeout":
		check("authorized Continue queued prior to abort fixture", queued)
		receiver._abort_restore("ground_restore_timeout")
		check("explicit real abort handler retains all locks", receiver.managed_startup_status() == "blocked" and receiver._restore_blocked and not receiver.enabled and not game.player.enabled and not game.controls.enabled and receiver.save_now() == ERR_UNAVAILABLE)
	else:
		check("authorized selected existing old slot enters real restore pipeline", queued and receiver.managed_startup_status() == "applying")
		var deadline := Time.get_ticks_msec() + 33000
		while receiver.managed_startup_status() == "applying" and Time.get_ticks_msec() < deadline:
			await process_frame
		check("actual legacy-format restore completed with saved pose and controls held", receiver.managed_startup_status() == "restored" and receiver.restores == 1 and game.player.global_position.distance_to(POSE + Vector3.UP * .06) < .025 and absf(game.player.yaw - .375) < .001 and game.player.first_person and not receiver.enabled and not game.player.enabled and not game.controls.enabled)
		var admitted: bool = receiver.admit_managed_solo(SLOT, "checkpoint_restored")
		check("only explicit caller admits completed restore; writer keeps disk error semantics", admitted and receiver.enabled == (mode == "valid") and not game.player.enabled and not game.controls.enabled)
		if mode == "quarantine":
			check("occupied quarantine remains read-only", receiver.save_now() == ERR_UNAVAILABLE)
	check("whole fixture leaves original primary, backup and quarantine byte-exact",
		(FileAccess.get_file_as_bytes(SLOT) if FileAccess.file_exists(SLOT) else PackedByteArray()) == primary and
		(FileAccess.get_file_as_bytes(SLOT + ".bak") if FileAccess.file_exists(SLOT + ".bak") else PackedByteArray()) == backup and
		(FileAccess.get_file_as_bytes(SLOT + ".rejected") if FileAccess.file_exists(SLOT + ".rejected") else PackedByteArray()) == rejected)
	# This fixture deliberately never enables inputs or runs/joins a LAN socket.
	receiver.enabled = false
	game.soundscape.shutdown()
	game.queue_free()
	await process_frame
	quit(0 if failed == 0 else 1)
