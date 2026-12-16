extends SceneTree

const Provider = preload("res://demo_provider.gd")
const Compat = preload("res://compatibility.gd")
const Demo = preload("res://demo_cases.gd")
const Scene = preload("res://save_compat_ux.tscn")

var _checks: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(message)


func _sequence(state: Dictionary, actions: Array[String]) -> Dictionary:
	var result: Dictionary = state
	for key: String in actions:
		result = Compat.step(result, key)
	return result


func _provider(main: Variant, backup: Variant = null, prefs: Variant = null, slot: String = Demo.SLOT,
		status: int = Provider.ReadState.READABLE) -> Provider:
	return Provider.new(slot, Provider.Reading.new(status, main),
		Provider.Reading.new(Provider.ReadState.ABSENT if backup == null else Provider.ReadState.READABLE, backup),
		Provider.Reading.new(Provider.ReadState.ABSENT if prefs == null else Provider.ReadState.READABLE, prefs))


func _model_tests() -> void:
	var current: Dictionary = Compat.begin(Demo.make("current"))
	_check(current.main.status == "current" and current.appearance.status == "accepted", "independent positive schemas")
	var first: Dictionary = Compat.step(current, "open_main")
	var second: Dictionary = Compat.step(first, "next")
	var shown: Dictionary = Compat.view(Compat.step(second, "next"))
	_check(first.phase == "loading" and first.step == 1 and second.phase == "loading" and second.step == 2, "exact two loading steps")
	_check(shown.phase == "display" and shown.selected == "primary" and shown.record.preview.checkpoint_minute == 35, "display current fake record only")
	_check(Compat.step(first, "cancel").phase == "summary" and Compat.step(second, "cancel").phase == "summary", "both loading stages cancel")
	_check(Compat.view(current).record.is_empty(), "summary cannot expose the display payload by default")
	var legacy_source: Provider = Demo.make("legacy")
	var legacy: Dictionary = Compat.begin(legacy_source)
	var legacy_summary: String = JSON.stringify(legacy)
	var migrated: Dictionary = Compat.view(_sequence(legacy, ["open_main", "next", "next"]))
	_check(migrated.record.source_version == 1 and migrated.record.display_version == 2, "display projection marks version 1 and form 2 separately")
	_check(migrated.record.preview.checkpoint_minute == 30 and migrated.record.preview.location == "Теппаҳои намунавӣ", "legacy names mapped to native presentation")
	_check(legacy_source.main_snapshot().payload_copy().world.has("place"), "source legacy envelope never rewritten")
	_check(JSON.stringify(legacy) == legacy_summary, "legacy source state unchanged")
	_check(migrated.appearance == legacy.appearance, "legacy mapping leaves appearance untouched")
	var recovery: Dictionary = Compat.begin(Demo.make("recover"))
	_check(Compat.view(recovery).actions == ["review_backup"], "backup is opt-in, not selected automatically")
	_check(Compat.step(recovery, "open_backup") == recovery, "cannot bypass backup review")
	var inspected: Dictionary = Compat.step(recovery, "review_backup")
	_check(inspected.selected == "" and inspected.phase == "backup_review", "review is not recovery")
	_check(Compat.step(inspected, "cancel") == recovery, "cancel review preserves source state")
	var restoring: Dictionary = Compat.step(inspected, "open_backup")
	_check(restoring.phase == "loading" and restoring.selected == "backup", "explicit backup preview only")
	var recovered: Dictionary = Compat.view(_sequence(restoring, ["next", "next"]))
	_check(recovered.selected == "backup" and recovered.record.source_version == 1, "backup remains visibly separate")
	_check(Compat.step(restoring, "cancel") == recovery and recovery.main.status == "unreadable", "cancel distinct from fallback")
	for mode: String in ["future", "wrong_backup", "offline", "wrong_main", "empty"]:
		var hold: Dictionary = Compat.begin(Demo.make(mode))
		_check(Compat.view(hold).actions.is_empty(), "hold lacks any open action: " + mode)
		_check(Compat.step(hold, "open_backup") == hold and Compat.step(hold, "open_main") == hold, "cannot forge an open action: " + mode)
	var future: Dictionary = Compat.begin(Demo.make("future"))
	_check(future.main.status == "unsupported" and future.backup.status == "current" and future.appearance.status == "accepted",
		"valid backup and settings do not unlock a future primary")
	var offline: Dictionary = Compat.begin(Demo.make("offline"))
	var empty: Dictionary = Compat.begin(Demo.make("empty"))
	_check(offline.main.status == "unavailable" and empty.main.status == "absent", "unavailable is not empty")
	_check(Compat.begin(null).main.status == "unavailable", "missing provider distinct from empty slot")
	var false_slot: Dictionary = Compat.begin(_provider(Demo.world(), null, Demo.appearance(), "user-slot"))
	_check(false_slot.main.status == "identity_mismatch" and false_slot.appearance.status == "accepted", "fixture-only slot guard does not suppress settings")
	for mode: String in ["bad_settings", "future_settings"]:
		var pref_hold: Dictionary = Compat.begin(Demo.make(mode))
		_check(pref_hold.appearance.status in ["malformed","unsupported"] and pref_hold.main.status == "current",
			"non-world settings hold is independent: " + mode)
		_check(pref_hold.appearance.settings == Compat.APPEARANCE_DEFAULT and Compat.view(pref_hold).actions == ["open_main"],
			"default appearance does not bar preview")
	var current_pref_in_world: Dictionary = Compat.begin(_provider(Demo.appearance(), null, Demo.appearance()))
	_check(current_pref_in_world.main.status == "malformed" and current_pref_in_world.appearance.status == "accepted", "schemas are not interchangeable")
	var p: Dictionary = Demo.world()
	var frozen: Provider = _provider(p)
	p.world.location = "demo-hills"
	var detached: Dictionary = frozen.main_snapshot().payload_copy()
	detached.world.location = "demo-hills"
	_check(frozen.main_snapshot().payload_copy().world.location == "demo-shore", "provider does not alias caller or read copies")
	var malformed: Array[Variant] = [true, null, [], {}, Demo.appearance()]
	for pair: Array in [["version", 2.0], ["marker", ["orom.j4.fictional-world"]], ["version", true],
			["slot", {}], ["role", "backup"], ["world", 19],
			["world", {"location":"demo-shore","checkpoint_minute":1440}],
			["world", {"location":{"id":"demo-shore"},"checkpoint_minute":0}]]:
		var forged: Dictionary = Demo.world()
		forged[pair[0]] = pair[1]
		malformed.append(forged)
	for bad: Variant in malformed:
		var invalid: Dictionary = Compat.begin(_provider(bad))
		_check(invalid.main.status in ["malformed","identity_mismatch"] and Compat.view(invalid).actions.is_empty(), "malformed or wrong role stays held")
	var corrupt_enum: Dictionary = Compat.begin(_provider(Demo.world(), Demo.world("backup"), null, Demo.SLOT, 99))
	_check(corrupt_enum.main.status == "unavailable" and Compat.view(corrupt_enum).actions.is_empty(), "unknown provider state is not usable recovery authority")
	var unknown_with_backup: Dictionary = Compat.begin(_provider(Demo.world(), Demo.world("backup"), null, Demo.SLOT, Provider.ReadState.UNAVAILABLE))
	_check(Compat.view(unknown_with_backup).actions.is_empty(), "unavailable is not equivalent to corrupt or missing")
	var wrong_role: Dictionary = Compat.begin(_provider(null, Demo.world(), null, Demo.SLOT, Provider.ReadState.UNREADABLE))
	_check(wrong_role.backup.status == "identity_mismatch" and Compat.view(wrong_role).actions.is_empty(), "main record cannot masquerade as backup")
	for mode: String in Demo.CASES:
		var beginnings: Dictionary = Compat.begin(Demo.make(mode))
		for forbidden: String in ["save", "apply_world", "replace_main", "delete_backup", "host_restore"]:
			_check(Compat.step(beginnings, forbidden) == beginnings, "no action performed: %s / %s" % [mode, forbidden])


func _button(scene: Control, action: String) -> Button:
	return scene.find_child("Action_" + action, true, false) as Button


func _press(scene: Control, action: String) -> void:
	var button: Button = _button(scene, action)
	var active: bool = button != null and button.visible and not button.disabled
	_check(active, "native control enabled: " + action)
	if active:
		button.pressed.emit()


func _lifecycle_tests() -> void:
	var reused: Control = Scene.instantiate() as Control
	root.add_child(reused)
	await process_frame
	var old_picker: OptionButton = reused.find_child("Scenario", true, false) as OptionButton
	var old_next: Button = _button(reused, "next")
	var reused_progress: ProgressBar = reused.find_child("Progress", true, false) as ProgressBar
	var reused_status: Label = reused.find_child("Status", true, false) as Label
	old_picker.item_selected.emit(Demo.CASES.find("legacy"))
	_press(reused, "open_main")
	_check(reused_progress.value == 1 and reused_progress.visible, "real detach starts with loading step 1")
	root.remove_child(reused)
	_check(is_instance_valid(reused) and not old_next.is_inside_tree(), "real detach keeps retained native nodes alive")
	var canceled: Dictionary = reused.get("_state")
	_check(canceled.phase == "summary" and canceled.step == 0 and canceled.selected == "", "detach cancels pending display in model immediately")
	old_next.pressed.emit()
	old_picker.item_selected.emit(Demo.CASES.find("future"))
	_check(reused.get("_state") == canceled, "retained signals cannot change detached state or case selection")
	root.add_child(reused)
	await process_frame
	_check(old_picker.selected == Demo.CASES.find("legacy") and not reused_progress.visible, "reattach rerenders same case at summary with no loading")
	_check("нотамом бекор шуд" in reused_status.text and _button(reused, "open_main").visible, "reattached preview explains cancellation and remains usable")
	_press(reused, "open_main")
	_press(reused, "next")
	_check(reused_progress.value == 2 and reused_progress.visible, "fresh native input progresses after real reattach")
	root.remove_child(reused)
	var canceled_again: Dictionary = reused.get("_state")
	_check(canceled_again.phase == "summary" and canceled_again.step == 0, "detach also cancels loading step 2")
	reused.free()

	var holder: Control = Control.new()
	root.add_child(holder)
	var hidden: Control = Scene.instantiate() as Control
	holder.add_child(hidden)
	await process_frame
	var hidden_picker: OptionButton = hidden.find_child("Scenario", true, false) as OptionButton
	var hidden_status: Label = hidden.find_child("Status", true, false) as Label
	hidden_picker.item_selected.emit(Demo.CASES.find("recover"))
	_press(hidden, "review_backup")
	var retained_backup: Button = _button(hidden, "open_backup")
	holder.hide()
	_check(not retained_backup.is_visible_in_tree(), "ancestor hide really makes native callback invisible")
	var hidden_state: Dictionary = hidden.get("_state")
	_check(hidden_state.phase == "summary" and hidden_state.selected == "", "inherited hide cancels pending backup review")
	retained_backup.pressed.emit()
	hidden_picker.item_selected.emit(Demo.CASES.find("future"))
	_check(hidden.get("_state") == hidden_state, "hidden next action and picker signal cannot advance preview")
	holder.show()
	await process_frame
	_check("нотамом бекор шуд" in hidden_status.text and _button(hidden, "review_backup").visible,
		"revealed view retains same case and offers a fresh backup review")
	holder.queue_free()

	var queue_parent: Control = Control.new()
	root.add_child(queue_parent)
	var queued: Control = Scene.instantiate() as Control
	queue_parent.add_child(queued)
	await process_frame
	_press(queued, "open_main")
	var queued_next: Button = _button(queued, "next")
	var queued_picker: OptionButton = queued.find_child("Scenario", true, false) as OptionButton
	var pending: Dictionary = queued.get("_state")
	queue_parent.queue_free()
	_check(queue_parent.is_queued_for_deletion() and queued_next.is_inside_tree(), "queued ancestor is still attached for current frame")
	queued_next.pressed.emit()
	queued_picker.item_selected.emit(Demo.CASES.find("future"))
	_check(queued.get("_state") == pending and pending.step == 1, "queued ancestor blocks retained signals")
	await process_frame
	_check(not is_instance_valid(queued), "queued native Control then frees normally")

	var hidden_at_mount: Control = Scene.instantiate() as Control
	hidden_at_mount.hide()
	root.add_child(hidden_at_mount)
	await process_frame
	_check(hidden_at_mount.get("_state").phase == "summary", "hidden initial mount prepares summary without simulating input")
	hidden_at_mount.show()
	_check(_button(hidden_at_mount, "open_main").visible, "initial hidden mount opens normally when shown")
	hidden_at_mount.queue_free()


func _run() -> void:
	_model_tests()
	var scene: Control = Scene.instantiate() as Control
	root.add_child(scene)
	await process_frame
	var picker: OptionButton = scene.find_child("Scenario", true, false) as OptionButton
	var status: Label = scene.find_child("Status", true, false) as Label
	var backup: Label = scene.find_child("Backup", true, false) as Label
	var info: Label = scene.find_child("Info", true, false) as Label
	var prefs: Label = scene.find_child("Appearance", true, false) as Label
	var progress: ProgressBar = scene.find_child("Progress", true, false) as ProgressBar
	var mounted: bool = picker != null and status != null and backup != null and info != null and prefs != null and progress != null
	_check(mounted, "actual scene mounts native nodes")
	if mounted:
		_check(picker.item_count == Demo.CASES.size() and picker.custom_minimum_size.y >= 48, "native scenario choices and minimum")
		picker.item_selected.emit(Demo.CASES.find("legacy"))
		_press(scene, "open_main")
		_check(progress.visible and progress.value == 1 and progress.max_value == 2 and "1 аз 2" in info.text, "visible step 1 of 2")
		_press(scene, "next")
		_check(progress.visible and progress.value == 2 and "2 аз 2" in info.text, "visible step 2 of 2")
		_press(scene, "next")
		_check(not progress.visible and "манбаъ: 1" in info.text and "намоиш: 2" in info.text, "native legacy compatibility only")
		_check("125%" in prefs.text and info.get_theme_font_size("font_size") == 20, "isolated appearance applied only to preview text")
		picker.item_selected.emit(Demo.CASES.find("recover"))
		_press(scene, "review_backup")
		_check("кӯҳнатар" in status.text and _button(scene, "open_backup").visible, "native backup warning and explicit button")
		_press(scene, "cancel")
		_check(not _button(scene, "open_backup").visible and "хонда нашуд" in status.text, "native backup cancellation")
		_press(scene, "review_backup")
		_press(scene, "open_backup")
		_press(scene, "next")
		_press(scene, "next")
		_check("эҳтиётии намунавӣ" in info.text and "сабт ё барқарор нашуд" in status.text, "native backup is preview, not restore")
		picker.item_selected.emit(Demo.CASES.find("wrong_backup"))
		_check("ҷой ё нақши дигар" in backup.text and not _button(scene, "review_backup").visible, "native mismatched backup cannot be reviewed")
		picker.item_selected.emit(Demo.CASES.find("future"))
		_check("дастгирӣ намешавад" in status.text and "намоиши нусха баста аст" in backup.text, "native future version safe hold")
		picker.item_selected.emit(Demo.CASES.find("bad_settings"))
		_check("пешфарз" in prefs.text and _button(scene, "open_main").visible, "native settings failure does not disable snapshot preview")
		_press(scene, "open_main")
		scene.inject_demo(null)
		_button(scene, "next").pressed.emit()
		_check(picker.selected == -1 and not progress.visible and "дастнорас" in status.text, "new injected source invalidates in-flight native action")
	await _lifecycle_tests()
	await process_frame
	for why: String in _failures:
		printerr("FAIL: " + why)
	print("LR121-C typed save compatibility: %d passed / %d failed; Godot %s; display %s" % [
		_checks - _failures.size(), _failures.size(), Engine.get_version_info().string, DisplayServer.get_name()
	])
	quit(0 if _failures.is_empty() else 1)
