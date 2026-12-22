extends SceneTree
## Uses the exact production codec and filesystem code with an isolated user path.
const Store := preload("res://game/yozgand/market_checkpoint.gd")
const SAVE := "user://market-checkpoint-isolated-qa.json"
class Clock extends RefCounted:
	var elapsed := 0.
	var docket_day := -1
	var last_completion_day := -1
	var payments := 0
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL ", label)

func _run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + ".pending"))
	var first := Clock.new()
	var store := Store.new()
	root.add_child(store)
	store.setup(first, SAVE)
	check(first.elapsed == 0. and first.docket_day == -1, "new profile uses original time")
	check(store.flush() and not FileAccess.file_exists(SAVE), "unchanged profile causes no write")
	first.elapsed = 1400.314
	first.docket_day = 0
	check(store.flush(), "write accepted ledger")
	check(not FileAccess.file_exists(SAVE + ".pending"), "no temp after atomic commit")
	var next := Clock.new()
	var reload := Store.new()
	store.queue_free()
	await process_frame
	root.add_child(reload)
	reload.setup(next, SAVE)
	check(is_equal_approx(next.elapsed, 1400.314), "sub-minute time restored")
	check(next.docket_day == 0 and next.payments == 0, "accepted receipt survives")
	next.docket_day = -1
	next.last_completion_day = 1
	next.payments = 1
	reload.notification(NOTIFICATION_APPLICATION_PAUSED)
	var last := Store.read_file(SAVE)
	check(last.payments == 1 and last.last_completion_day == 1 and last.docket_day == -1, "pause writes exactly one completed payment")
	next.elapsed += 9.
	reload.queue_free()
	await process_frame
	check(int(Store.read_file(SAVE).elapsed_ms) == 1409314, "exit writes unsaved time")
	var pending := FileAccess.open(SAVE + ".pending", FileAccess.WRITE)
	pending.store_string("{broken")
	pending.close()
	check(Store.read_file(SAVE).payments == 1, "interrupted temp cannot replace ledger")
	check(not Store.write_file(SAVE, {"version":2}), "unknown version refuses to write")
	check(Store.read_file(SAVE).payments == 1, "invalid write does not destroy ledger")
	var v := Store.read_file(SAVE)
	v.docket_day = 1
	check(Store.validated(v).is_empty(), "reject duplicate active/completed docket")
	v = Store.read_file(SAVE)
	v.docket_day = 99
	check(Store.validated(v).is_empty(), "reject future docket")
	v = Store.read_file(SAVE)
	v.elapsed_ms = INF
	check(Store.validated(v).is_empty(), "reject nonfinite time")
	v = Store.read_file(SAVE)
	v.payments = 1.5
	check(Store.validated(v).is_empty(), "reject fractional money count")
	v.payments = -1
	check(Store.validated(v).is_empty(), "reject negative money count")
	var bad := FileAccess.open(SAVE, FileAccess.WRITE)
	bad.store_string("not a ledger")
	bad.close()
	check(Store.read_file(SAVE).is_empty(), "invalid file falls back to default")
	bad = FileAccess.open(SAVE, FileAccess.WRITE)
	bad.store_string(" ".repeat(1025))
	bad.close()
	check(Store.read_file(SAVE).is_empty(), "oversized file rejected before reading")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + ".pending"))
	print("MARKET_CHECKPOINT ", passed, "/", passed + failed)
	quit(0 if failed == 0 else 1)
