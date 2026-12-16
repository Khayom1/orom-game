extends SceneTree
## Future isolated actual retained-scene-detach probe. Not on the normal project paths.
## Start only through the separate approved graphical launcher and exact fixture lease.
const ENTRY := "res://game/lr103_desktop/desktop_entry.tscn"
const CASE := "managed-desktop-new-detach-refusal-v1"
const MARKER := "OROM_LR103_DESKTOP_DETACH_RESULT "

var _events: Array = []
var _seen_result := false

func _initialize() -> void:
	_run.call_deferred()

func _finish(status: String, reason: String) -> void:
	if _seen_result:
		return
	_seen_result=true
	print(MARKER+JSON.stringify({"schema":"orom.lr103.desktop-detach-observation/1","case":CASE,
		"source_fixture":true,"status":status,"reason":reason,"events":_events},"",true,true))
	quit(0 if status=="observed" else 2)

func _click(node: Control, role: String) -> bool:
	var controls: Variant = node.get("focusables")
	if not controls is Array:
		return false
	for c: Variant in controls:
		if not c is Button or c.get_meta("lr099_focus","")!=role or c.disabled or not c.is_visible_in_tree():
			continue
		var center: Vector2 = c.get_global_rect().get_center()
		if not get_root().get_visible_rect().has_point(center):
			return false
		for pressed: bool in [true,false]:
			var event := InputEventMouseButton.new()
			event.position=center
			event.global_position=center
			event.button_index=MOUSE_BUTTON_LEFT
			event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
			event.pressed=pressed
			get_root().push_input(event,true)
		return true
	return false

func _run() -> void:
	if OS.get_name()!="Linux" or DisplayServer.get_name()=="headless" \
			or OS.get_environment("OROM_LR103_DESKTOP_FIXTURE_CASE")!=CASE:
		_finish("refused","explicit_graphical_detach_fixture_not_authorized")
		return
	# The actual entry owns and independently verifies the external live lease.
	if change_scene_to_file(ENTRY)!=OK:
		_finish("refused","exact_entry_scene_missing")
		return
	await scene_changed
	var old: Node=current_scene
	var start: int=Time.get_ticks_msec()
	while is_instance_valid(old) and current_scene==old and old.get("_phase")=="awaiting_initial_foreground" \
			and Time.get_ticks_msec()-start<8000:
		await process_frame
	if not is_instance_valid(old) or current_scene!=old or old.get("_phase")!="menu" \
			or not old.call("_owns_entire_root") or not old.call("_foreground_ready"):
		_finish("refused","no_exact_foreground_entry_menu")
		return
	var menu: Control=old.get("_menu")
	if not is_instance_valid(menu) or not _click(menu,"solo"):
		_finish("refused","real_solo_button_not_reached")
		return
	await process_frame
	if not _click(menu,"new_game"):
		_finish("refused","real_new_button_not_reached")
		return
	await process_frame
	if not _click(menu,"confirm_new") or old.get("_phase")!="requested" or int(old.get("_active_ticket"))<=0:
		_finish("refused","actual_confirmed_new_not_queued")
		return
	var before_boot: int=int(old.get("_boot_generation"))
	_events.append("actual_menu_requested_new_without_mount")
	# Queue the real close handler while old still owns policy, then physically
	# detach the same object before its deferred cleanup or mounting may run.
	old.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	if old.get("_phase")!="closing" or old.get("_quit_requested")!=true:
		_finish("refused","actual_close_not_queued")
		return
	get_root().remove_child(old)
	if old.is_inside_tree():
		_finish("refused","old_scene_did_not_detach")
		old.free()
		return
	var successor := Node.new()
	successor.name="DetachPolicySentinel"
	get_root().add_child(successor)
	current_scene=successor
	# Independent actual values, deliberately unlike old shell's managed policy.
	auto_accept_quit=true
	quit_on_go_back=true
	_events.append("old_entry_detached_and_distinct_successor_installed")
	await process_frame
	await process_frame
	if not is_instance_valid(old) or current_scene!=successor or not auto_accept_quit or not quit_on_go_back \
			or old.get("_phase")!="closed" or int(old.get("_boot_generation"))<=before_boot \
			or old.get("_world")!=null or old.get("_receiver")!=null or old.get("_active_ticket")!=0 \
			or old.get("_quit_policy_tree")!=null or old.get("_quit_requested")!=false:
		_finish("refused","stale_detached_cleanup_affected_successor")
		if is_instance_valid(old):
			old.free()
		return
	_events.append("deferred_old_cleanup_done_without_successor_policy_or_quit")
	old.free()
	_finish("observed","exact_retained_detached_cleanup_negative")

