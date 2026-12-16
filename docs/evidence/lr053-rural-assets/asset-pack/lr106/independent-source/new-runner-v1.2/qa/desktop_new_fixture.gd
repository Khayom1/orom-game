extends SceneTree
## Future graphical New-only observation runner. This source has never been executed by Godot.
## It requires a separately qualified carrier, exact fixture lease and verified graphics hydration.
const CASE := "managed-desktop-new-read-only-v1"
const PREFIX := "OROM_LR103_DESKTOP_NEW_RESULT "
const SCHEMA := "orom.lr103.managed-desktop-new-observation/1"
const ENTRY := "res://game/lr103_desktop/desktop_entry.tscn"
const LEASE := "res://game/lr103_desktop/desktop_lease.gd"
const FIXTURE_MARKER := ".orom-lr103-new-only-fixture"
const TREE := "0c9a617ddb9370a54f001a933ec18acb758b7b3f"
const MANIFEST := "ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f"
const RECEIPT := "0d2631604174fb91b4d379979493746b51475efc08eec4c57c99885df53d3c42"
const REQUIRED := ["assets/visual/lighting.hdr","assets/visual/ground_diff.jpg","assets/visual/ground_normal.jpg",
	"assets/visual/ground_rough.jpg","assets/visual/rock/rock.glb"]
const VARIANTS := ["new-close","requested-pause","admitted-pause"]
const MAX_BOOT_MS := 48000

var _lease
var _entry: Control
var _menu: Control
var _variant: String = ""
var _profile: String = ""
var _audit: Dictionary = {}
var _details: Dictionary = {"event_origin":"qa_injected_real_engine_control_dispatch",
	"outer_mutation_monitor_required":true,"native_continue_exercised":false,"landed_device_claimed":false}
var _finished := false
var _started := false
var _waiting_close := false
var _owned_close_latched := false
var _held_seen := false
var _held_bad := false
var _held_w_absent := false
var _menu_intents := 0
var _menu_exact_commit := 0
var _menu_signal_before_forward := false
var _expected_ui_ticket: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _hex64(x: Variant) -> bool:
	if not x is String or x.length()!=64:
		return false
	for i: int in range(x.length()):
		if not "0123456789abcdef".contains(x[i]):
			return false
	return true

func _path_bytes(base: String, leaf: String, maximum: int) -> PackedByteArray:
	if leaf.is_empty() or leaf.contains("/") or leaf.contains("\\") or leaf in [".",".."]:
		return PackedByteArray()
	var dir := DirAccess.open(base)
	if dir==null or dir.is_link(leaf) or dir.dir_exists(leaf):
		return PackedByteArray()
	var f := FileAccess.open(base.path_join(leaf),FileAccess.READ)
	if f==null or f.get_length()<=0 or f.get_length()>maximum:
		return PackedByteArray()
	var data: PackedByteArray = f.get_buffer(f.get_length())
	return data if data.size()==f.get_length() else PackedByteArray()

func _sha(data: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256)!=OK or hashing.update(data)!=OK:
		return ""
	return hashing.finish().hex_encode()

func _profile_snapshot() -> Dictionary:
	if _profile.is_empty() or OS.get_user_data_dir().trim_suffix("/")!=_profile:
		return {}
	var directory := DirAccess.open(_profile)
	if directory==null:
		return {}
	directory.include_hidden=true
	if directory.list_dir_begin()!=OK:
		return {}
	var seen: Array[String] = []
	while true:
		var name: String = directory.get_next()
		if name.is_empty():
			break
		if name in [".",".."]:
			continue
		seen.append(name)
		if seen.size()>2:
			break
	directory.list_dir_end()
	if seen!=[FIXTURE_MARKER] or directory.is_link(FIXTURE_MARKER) or directory.dir_exists(FIXTURE_MARKER):
		return {}
	var expected: String = OS.get_environment("OROM_LR103_DESKTOP_FIXTURE_MARKER_SHA256")
	var data: PackedByteArray = _path_bytes(_profile,FIXTURE_MARKER,64)
	var marker: String = data.get_string_from_utf8()
	var mode: int = int(FileAccess.get_unix_permissions(_profile.path_join(FIXTURE_MARKER)))
	if mode!=256 or not _hex64(marker) or not _hex64(expected) or _sha(data)!=expected:
		return {}
	return {"entry_count":1,"marker_sha256":expected,"mode":mode,"bytes":data.size(),
		"sampled_modified_time":FileAccess.get_modified_time(_profile.path_join(FIXTURE_MARKER))}

func _authorize() -> String:
	if OS.get_name()!="Linux" or DisplayServer.get_name()=="headless" or OS.get_environment("OROM_LR103_DESKTOP_FIXTURE_CASE")!=CASE:
		return "no_approved_graphical_case"
	_variant=OS.get_environment("OROM_LR103_DESKTOP_FIXTURE_VARIANT")
	if _variant.is_empty():
		_variant="new-close"
	if _variant not in VARIANTS:
		return "unregistered_variant"
	if current_scene!=null or not root.get_children(true).is_empty():
		return "unexpected_preexisting_scene"
	var lease_script: Variant = load(LEASE)
	if not lease_script is Script:
		return "exact_lease_module_missing"
	_lease=lease_script.new()
	if _lease==null or not _lease.open_from_desktop():
		return "external_pid_source_profile_lease_refused"
	if str(_lease.record.get("candidate_tree",""))!=TREE or str(_lease.record.get("candidate_manifest_sha256",""))!=MANIFEST:
		return "not_the_exact_frozen_new_only_source"
	var candidate_root: String = str(_lease.record["project_root"]).get_base_dir()
	var receipt: PackedByteArray = _path_bytes(candidate_root,"assembly-receipt.json",32768)
	if receipt.is_empty() or _sha(receipt)!=RECEIPT or not _lease.critical_sources_current():
		return "exact_parent_source_receipt_or_critical_preimage_refused"
	_profile=OS.get_user_data_dir().trim_suffix("/")
	_audit=_profile_snapshot()
	if _audit.is_empty():
		return "isolated_profile_marker_or_initial_zero_save_inventory_refused"
	var hydration: String = _verify_hydration()
	if not hydration.is_empty():
		return hydration
	_details["fixture_marker_bound"]=true
	_details["required_graphics_bound"]=true
	_details["initial_save_count"]=0
	return ""

func _project_visual(project: String, relative: String, limit: int) -> PackedByteArray:
	var components: PackedStringArray = relative.split("/",false)
	var current: String = project
	for i: int in range(components.size()-1):
		var dir := DirAccess.open(current)
		if dir==null or dir.is_link(components[i]) or not dir.dir_exists(components[i]):
			return PackedByteArray()
		current=current.path_join(components[i])
	return _path_bytes(current,components[-1],limit)

func _verify_hydration() -> String:
	var expected: String = OS.get_environment("OROM_LR103_DESKTOP_HYDRATION_SHA256")
	if not _hex64(expected):
		return "required_graphics_hydration_receipt_absent"
	var raw: PackedByteArray = _path_bytes(str(_lease.root),"required-hydration.json",16384)
	if raw.is_empty() or _sha(raw)!=expected:
		return "required_graphics_hydration_receipt_mismatch"
	var p: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not p is Dictionary or p.size()!=5 or p.get("schema")!="orom.lr103.required-graphics-fixture/1" \
			or p.get("stage_tree")!=TREE or p.get("source_manifest_sha256")!=MANIFEST \
			or not p.get("separately_approved") is bool or not p["separately_approved"] \
			or not p.get("files") is Dictionary or p["files"].size()!=REQUIRED.size():
		return "unqualified_graphics_hydration_receipt"
	for path: String in REQUIRED:
		var entry: Variant = p["files"].get(path)
		if not entry is Dictionary or entry.size()!=2 or not _hex64(entry.get("sha256")) \
				or not entry.get("bytes") is String or not entry["bytes"].is_valid_int():
			return "required_graphics_receipt_file_unbound"
		var claimed: int = int(entry["bytes"])
		if claimed<=0 or claimed>33554432 or str(claimed)!=entry["bytes"]:
			return "unbounded_graphics_file"
		var source: PackedByteArray = _project_visual(str(_lease.record["project_root"]),path,claimed)
		if source.size()!=claimed or _sha(source)!=entry["sha256"] or not ResourceLoader.exists("res://"+path):
			return "required_graphics_exact_source_or_import_missing"
	return ""

func _click(role: String) -> bool:
	if not is_instance_valid(_menu) or not _entry_guard():
		return false
	var focuses: Variant = _menu.get("focusables")
	if not focuses is Array:
		return false
	var found: Button
	for candidate: Variant in focuses:
		if candidate is Button and candidate.get_meta("lr099_focus","")==role:
			if found!=null:
				return false
			found=candidate
	if not is_instance_valid(found) or found.disabled or not found.is_visible_in_tree():
		return false
	var at: Vector2 = found.get_global_rect().get_center()
	if not root.get_visible_rect().has_point(at):
		return false
	var v: Rect2 = root.get_visible_rect()
	var scroll: Variant = _menu.get("viewport_list")
	if scroll is Control:
		v=v.intersection(scroll.get_global_rect())
	if not v.has_point(at):
		return false
	for pressed: bool in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.pressed=pressed
		click.position=at
		click.global_position=at
		root.push_input(click,true)
	return true

func _key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.pressed=pressed
	event.keycode=KEY_W
	event.physical_keycode=KEY_W
	root.push_input(event,true)

func _entry_guard() -> bool:
	return is_instance_valid(_entry) and current_scene==_entry and _entry.call("_owns_entire_root")==true \
		and _entry.call("_foreground_ready")==true and _lease.alive()

func _savers() -> bool:
	if not is_instance_valid(_entry):
		return false
	var game: Variant = _entry.get("_world")
	var cp: Variant = _entry.get("_checkpoint")
	if not game is Node3D or not is_instance_valid(game) or not cp is Node or not is_instance_valid(cp) \
			or cp!=game.get("world_save") or cp.get_parent()!=game or cp.get("enabled")!=false:
		return false
	var living: Variant = game.get("life")
	var residents: Variant = game.get("village")
	return is_instance_valid(living) and is_instance_valid(residents) and living.get_parent()==game \
		and residents.get_parent()==game and living.get("save_enabled")==false and residents.get("save_enabled")==false

func _controls() -> Node:
	var g: Variant = _entry.get("_world") if is_instance_valid(_entry) else null
	if not is_instance_valid(g):
		return null
	var result: Variant = g.get("controls")
	return result if result is Node else null

func _same_world_input_braked(world: Node3D, player: Node, controls: Node) -> bool:
	if not is_instance_valid(world) or not is_instance_valid(player) or not is_instance_valid(controls) \
			or world.get("player")!=player or world.get("controls")!=controls \
			or player.get("enabled")!=false or player.is_physics_processing() \
			or controls.get("enabled")!=false or controls.is_processing_input() or controls.is_processing():
		return false
	var keys: Variant = controls.get("keyboard_keys")
	var movement: Variant = controls.call("movement")
	return keys is Dictionary and keys.is_empty() and movement is Vector2 and movement.is_zero_approx()

func _held_probe() -> void:
	if _held_seen or _held_bad or not is_instance_valid(_entry) or _entry.get("_phase")!="held":
		return
	if not _entry_guard() or not _savers() or _entry.get("_forward")!=false:
		_held_bad=true
		return
	var controls: Node = _controls()
	var g: Variant = _entry.get("_world")
	var player: Variant = g.get("player")
	if not is_instance_valid(controls) or not is_instance_valid(player) or controls.get("enabled")!=false \
			or player.get("enabled")!=false or controls.is_processing_input() or player.is_physics_processing():
		_held_bad=true
		return
	_held_seen=true
	_key(true)
	var keys: Variant = controls.get("keyboard_keys")
	_held_w_absent=keys is Dictionary and not keys.has(KEY_W)
	_key(false)

func _intent(kind: StringName, ticket: int, payload: Dictionary) -> void:
	if kind!=&"new_game":
		return
	_menu_intents+=1
	if ticket>0 and payload.get("save_mode")=="create_distinct_new_slot" and payload.get("preserve_previous")==true:
		_expected_ui_ticket=ticket

func _approval(kind: StringName, ticket: int, _profile_data: Dictionary) -> void:
	_menu_exact_commit+=1
	var world_view: Variant = _entry.get("_underlying") if is_instance_valid(_entry) else null
	_menu_signal_before_forward=kind==&"new_game" and ticket==_expected_ui_ticket and _entry.get("_phase")=="pairing" \
		and _entry.get("_forward")==false and world_view is SubViewport and world_view.gui_disable_input and _savers()

func _live_new() -> bool:
	if not _entry_guard() or _entry.get("_phase")!="admitted" or _entry.get("_forward")!=true or not _savers():
		return false
	var receiver: Variant = _entry.get("_receiver")
	var broker: Variant = _entry.get("_broker")
	if not is_instance_valid(receiver) or receiver.call("status")!="admitted" or receiver.get("_witness")!="place_once" \
			or receiver.call("guard_live_read_only_entry")!=true or not is_instance_valid(broker):
		return false
	var pin: Variant = broker.get("_pin")
	if not pin is Dictionary or pin.get("slot")!="01" or pin.get("path")!="user://OROM-world-v2-slot-01.save" \
			or pin.get("intent")!="new" or pin.get("ui_ticket")!=_expected_ui_ticket:
		return false
	var ticket: Variant = broker.call("inspect_current_solo_reservation",pin)
	var cp: Variant = _entry.get("_checkpoint")
	var scene: Variant = _entry.get("_world")
	var player: Variant = scene.get("player")
	if not ticket is Dictionary or ticket.get("ticket")!=pin.get("ticket") or ticket.get("slot_proof")!=pin.get("slot_proof") \
			or ticket.get("classification")!="empty" or ticket.get("checkpoint_name")!="" or ticket.get("exclusive")!=true \
			or ticket.get("read_only")!=true or cp.call("managed_startup_status")!="held" or cp.get("path")!=pin["path"] \
			or scene.call("startup_input_status")!="admitted" or not is_instance_valid(player):
		return false
	var feet: Vector3 = player.global_position
	if Vector2(feet.x,feet.z).distance_to(Vector2(-8.75,154.0))>0.15 or absf(feet.y-6.56)>0.30:
		return false
	_details["numbered_slot"]="01"
	_details["same_live_ticket_and_slot"]=true
	_details["read_only_checkpoint_held_and_resident_writers_off"]=true
	_details["placement_witness"]="place_once"
	_details["placement_metres"]=[snappedf(feet.x,0.001),snappedf(feet.y,0.001),snappedf(feet.z,0.001)]
	return true

func _arm_owned_close() -> bool:
	# This stays an observer of the unchanged Stage3. Its exact _dispose
	# restores policy and privately hides its status label before it quits.
	if _waiting_close or _owned_close_latched or not _entry_guard() or _entry.get("_phase")!="admitted" \
			or _entry.get("_forward")!=true or _entry.get("_active_ticket")!=_expected_ui_ticket \
			or _expected_ui_ticket<=0 or not _savers() or _entry.call("_current_policy_tree")!=self:
		return false
	var notice: Variant = _entry.get("_notice")
	var view: Variant = _entry.get("_underlying")
	var world: Variant = _entry.get("_world")
	var cp: Variant = _entry.get("_checkpoint")
	if not notice is Label or not notice.is_visible_in_tree() or notice.text.is_empty() \
			or notice.get_parent()!=_entry or not view is SubViewport or view.get_parent()!=_entry \
			or not world is Node3D or world.get_parent()!=view or not cp is Node or cp.get_parent()!=world:
		return false
	var boot: int = int(_entry.get("_boot_generation"))
	var menu_generation: int = int(_entry.get("_view_generation"))
	var previous_quit: bool = _entry.get("_prior_auto_quit")==true
	var previous_back: bool = _entry.get("_prior_go_back")==true
	var cb := _latch_owned_close.bind(notice, weakref(view), weakref(world), weakref(cp), boot, menu_generation, previous_quit, previous_back)
	# No CONNECT_DEFERRED. If an unrelated visibility change consumes the single
	# registration, we refuse instead of waiting for a more convenient callback.
	return notice.visibility_changed.connect(cb, Object.CONNECT_ONE_SHOT)==OK

func _latch_owned_close(notice: Label, saved_view: WeakRef, saved_world: WeakRef, saved_cp: WeakRef, boot: int,
		menu_generation: int, previous_quit: bool, previous_back: bool) -> void:
	if _owned_close_latched or not _waiting_close or _variant!="new-close" or not _started \
			or _details.get("synchronous_close_writers_held")!=true or not _entry_guard():
		return
	if not is_instance_valid(notice) or notice!=_entry.get("_notice") or notice.get_parent()!=_entry \
			or not notice.is_inside_tree() or notice.visible or notice.is_visible_in_tree() or not notice.text.is_empty():
		return
	# The callback must run while the exact owner is still alive, and after
	# all its live scene references, generations and global quit policy retire.
	if _entry.get("_phase")!="closed" or _entry.get("_closing")!=false or _entry.get("_forward")!=false \
			or _entry.get("_active_ticket")!=0 or _entry.get("_quit_requested")!=false or _entry.get("_quit_policy_tree")!=null \
			or _entry.get("_boot_generation")!=boot+1 or _entry.get("_view_generation")!=menu_generation+1 \
			or auto_accept_quit!=previous_quit or quit_on_go_back!=previous_back:
		return
	for key: String in ["_menu","_receiver","_checkpoint","_world","_screen","_underlying"]:
		if _entry.get(key)!=null:
			return
	var view: Variant = saved_view.get_ref()
	var world: Variant = saved_world.get_ref()
	var cp: Variant = saved_cp.get_ref()
	if not is_instance_valid(view) or not view is SubViewport or view.get_parent()!=null or view.is_inside_tree() \
			or not view.is_queued_for_deletion() \
			or not is_instance_valid(world) or not world is Node3D or world.get_parent()!=view or world.is_inside_tree() \
			or not is_instance_valid(cp) or not cp is Node or cp.get_parent()!=world or cp.is_inside_tree() or cp.get("enabled")!=false:
		return
	var living: Variant = world.get("life")
	var residents: Variant = world.get("village")
	var broker: Variant = _entry.get("_broker")
	if not is_instance_valid(living) or not is_instance_valid(residents) or living.get_parent()!=world \
			or residents.get_parent()!=world or living.is_inside_tree() or residents.is_inside_tree() \
			or living.get("save_enabled")!=false or residents.get("save_enabled")!=false \
			or not is_instance_valid(broker) or broker.call("ticket")!=0 or broker.call("capability")!=null \
			or _profile_snapshot()!=_audit:
		return
	# Only primitive evidence crosses the root teardown. No quit or scene mutation here.
	_owned_close_latched=true
	_details["desktop_cleanup_completed"]=true
	_details["owned_close_cleanup_latched_while_live"]=true
	_details["close_witness_contract"]="live_notice_gate_before_quit"

func _run() -> void:
	var blocked: String = _authorize()
	if not blocked.is_empty():
		_finish(false,blocked)
		return
	_started=true
	_details["variant"]=_variant
	physics_frame.connect(_held_probe)
	if change_scene_to_file(ENTRY)!=OK:
		_finish(false,"exact_managed_scene_not_loadable")
		return
	var started: int = Time.get_ticks_msec()
	while Time.get_ticks_msec()-started<8000:
		await process_frame
		if current_scene is Control and current_scene.scene_file_path==ENTRY and current_scene.get("_phase")=="menu":
			_entry=current_scene
			break
	if not _entry_guard():
		_finish(false,"actual_sole_foreground_menu_not_observed")
		return
	_menu=_entry.get("_menu")
	if not is_instance_valid(_menu):
		_finish(false,"actual_menu_missing")
		return
	_menu.connect("intent_requested",_intent)
	_menu.connect("world_entry_approved",_approval)
	if not _click("solo"):
		_finish(false,"actual_solo_button_not_reached")
		return
	await process_frame
	if not _click("new_game"):
		_finish(false,"actual_new_button_not_reached")
		return
	await process_frame
	if not _click("confirm_new") or _entry.get("_phase")!="requested" or _expected_ui_ticket<=0 or _menu_intents!=1:
		_finish(false,"actual_numbered_new_request_not_observed")
		return
	var old_generation: int = int(_entry.get("_boot_generation"))
	_details["single_actual_menu_confirmed_new"]=true
	if _variant=="requested-pause":
		_entry.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		_entry.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		_entry.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		await process_frame
		await physics_frame
		await process_frame
		var stale_held: bool = _entry.get("_world")==null and _entry.get("_phase")=="closed" and _entry.get("_forward")==false \
			and int(_entry.get("_boot_generation"))>old_generation and _menu_exact_commit==0 and not _held_seen
		_details["handler_injection"]="requested_pause_then_resume_not_os_lifecycle"
		_details["stale_requested_mount_refused"]=stale_held
		_finish(stale_held,"requested_pause_stale_mount_observation")
		return
	while Time.get_ticks_msec()-started<MAX_BOOT_MS and is_instance_valid(_entry):
		await process_frame
		if _entry.get("_phase")=="closed":
			break
		if _entry.get("_phase")=="admitted" and _entry.get("_forward")==true:
			break
	if not _held_seen or _held_bad or not _held_w_absent or _menu_exact_commit!=1 \
			or not _menu_signal_before_forward or not _live_new():
		_finish(false,"exact_held_and_admitted_new_observation_not_completed")
		return
	var controls: Node = _controls()
	_key(true)
	var pressed_keys: Variant = controls.get("keyboard_keys")
	var pressed: bool = pressed_keys is Dictionary and pressed_keys.get(KEY_W)==true
	var move: Variant = controls.call("movement")
	_key(false)
	var released_keys: Variant = controls.get("keyboard_keys")
	var released: bool = released_keys is Dictionary and not bool(released_keys.get(KEY_W,false))
	if not pressed or not released or not move is Vector2 or move.y>=-0.9 or not _savers():
		_finish(false,"post_admission_actual_control_dispatch_not_observed")
		return
	_details["held_event_excluded"]=true
	_details["input_forward_after_menu_and_frame_guard"]=true
	_details["actual_keyboard_control_observed"]=true
	_details["exact_synchronous_menu_event"]=true
	if _profile_snapshot()!=_audit:
		_finish(false,"isolated_save_inventory_changed_before_shutdown")
		return
	var active_world: Node3D = _entry.get("_world")
	var active_player: Node = active_world.get("player") if is_instance_valid(active_world) else null
	if not is_instance_valid(active_world) or not is_instance_valid(active_player) or not is_instance_valid(controls):
		_finish(false,"active_world_input_identity_lost_before_revocation")
		return
	if _variant=="admitted-pause":
		_entry.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		var synchronous: bool = _entry.get("_phase")=="closing" and _entry.get("_forward")==false and _savers() \
			and _same_world_input_braked(active_world,active_player,controls)
		_key(true)
		var press_excluded: bool = _same_world_input_braked(active_world,active_player,controls)
		_key(false)
		_entry.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		_entry.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		await process_frame
		await physics_frame
		await process_frame
		var paused_ok: bool = synchronous and press_excluded and _entry.get("_phase")=="closed" and _entry.get("_world")==null \
			and _entry.get("_forward")==false and _menu_exact_commit==1
		_details["handler_injection"]="admitted_pause_then_resume_not_os_lifecycle"
		_details["no_activation_after_pause"]=paused_ok
		_details["same_player_and_controls_braked"]=synchronous and press_excluded
		_finish(paused_ok,"admitted_pause_read_only_observation")
		return
	if not _arm_owned_close():
		_finish(false,"live_owned_close_observer_could_not_be_armed")
		return
	_waiting_close=true
	_entry.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var stopped: bool = _same_world_input_braked(active_world,active_player,controls)
	var safe_close: bool = _entry.get("_phase")=="closing" and _entry.get("_forward")==false and _savers() and stopped \
		and _entry.get("_quit_requested")==true
	_details["handler_injection"]="wm_close_notification_not_os_window_event"
	_details["synchronous_close_writers_held"]=safe_close
	_details["same_player_and_controls_braked"]=stopped
	if not safe_close:
		_waiting_close=false
		_finish(false,"actual_close_handler_not_held")
		return
	# Do not fake completion or call our own successful quit: the same owner
	# must visibly close and the real engine must then reach _finalize.
	var close_start: int = Time.get_ticks_msec()
	while Time.get_ticks_msec()-close_start<6000:
		await process_frame
	_waiting_close=false
	_finish(false,"actual_owned_close_timed_out")

func _finalize() -> void:
	if _finished:
		return
	# Godot frees SceneTree's root before MainLoop dispatches _finalize.
	# Finalize is process-only; it must never inspect a dead/successor scene.
	if _waiting_close and _started and _owned_close_latched and not _audit.is_empty() and _profile_snapshot()==_audit:
		_details["owned_close_reached_engine_finalize"]=true
		_emit(true,"new_read_only_close_observation")
	else:
		_emit(false,"no_complete_exact_graphical_new_observation")

func _finish(ok: bool, reason: String) -> void:
	if ok and (_audit.is_empty() or _profile_snapshot()!=_audit):
		ok=false
		reason="sampled_fixture_save_namespace_changed"
	_emit(ok,reason)
	quit(0 if ok else 2)

func _emit(ok: bool, reason: String) -> void:
	if _finished:
		return
	_finished=true
	_details["reason"]=reason
	_details["sampled_zero_save_files"]=ok and _started
	_details["true_no_mutation_verdict"]=false
	var report := {"schema":SCHEMA,"case":CASE,"scope":"isolated_desktop_new_only","status":"observed" if ok else "refused",
		"stage_tree":TREE,"source_manifest_sha256":MANIFEST,"details":_details}
	print(PREFIX+JSON.stringify(report,"",true,true))

