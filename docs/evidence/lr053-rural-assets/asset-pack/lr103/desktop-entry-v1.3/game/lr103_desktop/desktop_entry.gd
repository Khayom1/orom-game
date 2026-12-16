extends Control
## Optional LR-103 Linux desktop fixture entry. Never the stock project main scene.
## A SubViewport without SubViewportContainer has no automatic event forwarding.
const Lease = preload("res://game/lr103_desktop/desktop_lease.gd")
const Broker = preload("res://game/lr103_desktop/desktop_solo_broker.gd")
const Receiver = preload("res://game/lr103_solo/solo_receiver.gd")
const MenuScene = preload("res://game/lr099_startup/startup_menu.tscn")
const MainScene = preload("res://game/main.tscn")
const MainScript = preload("res://game/main.gd")
const WorldSave = preload("res://game/world_save.gd")
const MENU_SCRIPT := "res://game/lr099_startup/startup_menu.gd"
const MAX_MOUNT_MS := 35800

var _lease = Lease.new()
var _broker = Broker.new()
var _receiver
var _menu: Control
var _world: Node3D
var _checkpoint: Node
var _underlying: SubViewport
var _screen: TextureRect
var _notice: Label
var _phase: String = "closed"
var _view_generation: int = 0
var _boot_generation: int = 0
var _active_ticket: int = 0
var _started_ms: int = 0
var _forward: bool = false
var _after_commit_frame: int = -1
var _inside_forward: bool = false
var _closing: bool = false
var _matching_menu_events: int = 0
var _menu_window: Dictionary = {}
var _selected_profile: Dictionary = {}
var _window_focused: bool = false
var _application_focused: bool = false
var _application_focus_seen: bool = false
var _application_paused: bool = false
var _watch_installed: bool = false
var _quit_policy_tree: WeakRef
var _prior_auto_quit: bool = true
var _prior_go_back: bool = true
var _quit_requested: bool = false

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	process_physics_priority=-100
	_notice=Label.new()
	_notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_notice.add_theme_color_override("font_color",Color("#ffdb94"))
	_notice.add_theme_font_size_override("font_size",18)
	_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_notice.offset_top=-83
	_notice.offset_bottom=-12
	_notice.offset_left=20
	_notice.offset_right=-20
	_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_notice.z_index=20
	add_child(_notice)
	if not _owns_entire_root() or not _lease.open_from_desktop():
		_show("Оғози ҷудогона иҷозат надорад. Муҳити санҷишии маҳаллӣ тасдиқ нашуд.")
		return
	if not _broker.bind(_lease,_sink_is_held,_sync_menu_receipt,_owns_checkpoint):
		_show("Муҳофизати оғози бозӣ дастрас нест.")
		return
	if not _capture_quit_policy():
		_show("Ихтиёри саҳна барои оғоз тасдиқ нашуд.")
		return
	var root_window: Window = get_tree().root
	_window_focused=root_window.has_focus()
	if not _application_focus_seen:
		_application_focused=_window_focused
	root_window.focus_entered.connect(_on_window_focus.bind(true))
	root_window.focus_exited.connect(_on_window_focus.bind(false))
	get_tree().process_frame.connect(_guard_before_tree_frame)
	get_tree().physics_frame.connect(_guard_before_tree_frame)
	get_tree().tree_changed.connect(_on_root_topology_changed)
	resized.connect(_fit_viewport)
	_watch_installed=true
	_phase="awaiting_initial_foreground"
	_guard_before_tree_frame()

func _owns_entire_root() -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree==null or tree.current_scene!=self or get_parent()!=tree.root:
		return false
	var siblings: Array[Node] = tree.root.get_children(true)
	return siblings.size()==1 and siblings[0]==self

func _current_policy_tree() -> SceneTree:
	if _quit_policy_tree==null or not _owns_entire_root():
		return null
	var saved: Variant = _quit_policy_tree.get_ref()
	if not is_instance_valid(saved) or not saved is SceneTree or saved!=get_tree():
		return null
	return saved

func _capture_quit_policy() -> bool:
	if _quit_policy_tree!=null or not _owns_entire_root():
		return false
	var tree: SceneTree = get_tree()
	_quit_policy_tree=weakref(tree)
	_prior_auto_quit=tree.auto_accept_quit
	_prior_go_back=tree.quit_on_go_back
	tree.auto_accept_quit=false
	tree.quit_on_go_back=false
	return true

func _foreground_ready() -> bool:
	if not _owns_entire_root() or not _window_focused or not _application_focused or _application_paused:
		return false
	var tree: SceneTree = get_tree()
	return not tree.paused and tree.root.has_focus()

func _admitted_scope_live() -> bool:
	return _owns_entire_root() and _foreground_ready() and _lease.alive()

func _same_pending(boot: int, generation: int, ticket: int, phase: String) -> bool:
	return not _closing and _phase==phase and boot==_boot_generation and generation==_view_generation \
		and ticket>0 and ticket==_active_ticket and _admitted_scope_live()

func _on_root_topology_changed() -> void:
	if _watch_installed and not _closing and _phase!="closed" and not _owns_entire_root():
		_stop_now("Саҳнаи ҷудогона дигар ягона нест.",false)

func _on_window_focus(focused: bool) -> void:
	_window_focused=focused
	if not _application_focus_seen:
		_application_focused=focused
	if not focused:
		_revoke_on_foreground_loss()

func _revoke_on_foreground_loss() -> void:
	if _watch_installed and not _closing and _phase in ["menu","requested","mounting","held","pairing","admitted"]:
		_stop_now("Санҷиш бо қатъи равзана боздошта шуд.",false)

func _show(message: String) -> void:
	if is_instance_valid(_notice):
		_notice.text=message
		_notice.visible=not message.is_empty()

func _show_menu() -> void:
	if _closing or _phase!="menu":
		return # A stale menu construction callback must not replace a newer phase.
	if not _admitted_scope_live():
		_stop_now("Иҷозати менюи ҷудогона қатъ шуд.",false)
		return
	_view_generation+=1
	var local_generation: int = _view_generation
	var view: Node = MenuScene.instantiate()
	if not is_instance_valid(view) or not view is Control or view.get_script()==null or view.get_script().resource_path!=MENU_SCRIPT:
		if is_instance_valid(view) and view.get_parent()==null and not view.is_inside_tree():
			view.free()
		_stop_now("Менюи дурусти бозӣ дастрас нест.",false)
		return
	var menu_store: Variant = view.get("store")
	var namespace: String = str(_lease.record["profile_scope"]).left(16)
	if not menu_store is RefCounted or not menu_store.has_method("set_fixture_namespace") \
			or menu_store.call("set_fixture_namespace",namespace)!=true:
		if is_instance_valid(view) and view.get_parent()==null and not view.is_inside_tree():
			view.free()
		_stop_now("Танзимоти ҷудогона кушода нашуд.",false)
		return
	_menu=view
	_menu.connect("intent_requested",_on_menu_intent.bind(local_generation))
	_menu.connect("world_entry_approved",_on_menu_approved.bind(local_generation))
	_menu.connect("exit_requested",_on_exit_requested.bind(local_generation))
	add_child(_menu)
	# The pinned Menu normally restores global quit policy on _exit_tree.
	# Here its instance is embedded; the shell alone owns that lifecycle.
	# Stock Menu source and default scene remain unchanged.
	if not is_instance_valid(_menu) or _menu.get("_startup_ready")!=true:
		_stop_now("Назорати меню тасдиқ нашуд.",false)
		return
	_menu.set("_startup_ready",false)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.call("set_lan_available",false)
	_menu.call("set_solo_available",true)

func _on_menu_intent(kind: StringName, ticket: int, payload: Dictionary, generation: int) -> void:
	if _closing or not is_instance_valid(_menu) or generation!=_view_generation:
		return
	if not _admitted_scope_live():
		_stop_now("Иҷозати муҳити ҷудогона қатъ шуд.",false)
		return
	if kind==&"abort_launch":
		if ticket==_active_ticket and _phase in ["requested","mounting","held","pairing"]:
			_stop_now("Амали оғози бозӣ бекор шуд.",true)
		return
	if _phase!="menu":
		return
	if kind==&"probe_solo":
		var probe: Dictionary = _broker.probe()
		_menu.call("present_solo_status",ticket,str(probe["status"]),bool(probe["new"]))
		return
	if kind==&"continue_game":
		_menu.call("present_launch_result",ticket,"refused")
		_show("Идомаи сабт то санҷиши ҷудогонаи маҳаллӣ баста аст.")
		return
	if kind!=&"new_game":
		return # No LAN, external forwarding, shutdown or save action lives here.
	var request: Dictionary = _broker.formulate_request(kind,ticket,payload)
	if request.is_empty():
		_menu.call("present_launch_result",ticket,"refused")
		_show("Ҷойи дақиқи сабт ҳоло тасдиқ нашуд.")
		return
	var profile: Variant = _menu.call("starting_legacy_settings")
	if not profile is Dictionary or profile.size()!=14:
		_stop_now("Танзимоти бозӣ санҷида нашуд.",true)
		return
	_selected_profile=profile.duplicate(true)
	_active_ticket=ticket
	_boot_generation+=1
	_phase="requested"
	_mount_hidden.call_deferred(request,_boot_generation,generation)

func _mount_hidden(request: Dictionary, boot: int, menu_generation: int) -> void:
	var ticket: int = int(request["ui_ticket"])
	if _closing or _phase!="requested" or boot!=_boot_generation or menu_generation!=_view_generation or ticket!=_active_ticket:
		return
	if not _same_pending(boot,menu_generation,ticket,"requested") or not _lease.critical_sources_current():
		_stop_now("Муҳити ҷудогона дигар тасдиқ нашудааст.",false)
		return
	_phase="mounting"
	_started_ms=Time.get_ticks_msec()
	_receiver=Receiver.new()
	if _receiver.reserve_ticket(request,_broker)!="reserved_held":
		_boot_failed("Ҷойи сабт тасдиқ нашуд.")
		return
	_checkpoint=WorldSave.new()
	if _receiver.arm_checkpoint_before_attach(_checkpoint)!="checkpoint_detached_held":
		_boot_failed("Муҳофизати сабт омода нашуд.")
		return
	var scene: Node = MainScene.instantiate()
	if not is_instance_valid(scene) or not scene is Node3D or scene.get_script()!=MainScript or scene.is_inside_tree() or scene.get_parent()!=null:
		if is_instance_valid(scene):
			scene.free()
		_boot_failed("Саҳнаи бехатар сохта нашуд.")
		return
	_world=scene
	_world.set("settings",_selected_profile.duplicate(true))
	if _receiver.arm_detached_main_before_mount(_world)!="main_read_only_armed":
		_boot_failed("Муҳофизати оғози саҳна омода нашуд.")
		return
	_underlying=SubViewport.new()
	_underlying.own_world_3d=true
	_underlying.handle_input_locally=true
	_underlying.gui_disable_input=true
	_underlying.physics_object_picking=false
	_underlying.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	_screen=TextureRect.new()
	_screen.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode=TextureRect.STRETCH_SCALE
	_screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_screen.visible=false
	add_child(_underlying)
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fit_viewport()
	_screen.texture=_underlying.get_texture()
	if not _same_pending(boot,menu_generation,ticket,"mounting") or not _sink_is_held() or not _lease.critical_sources_current():
		_boot_failed("Роҳи бехатари идоракунӣ тасдиқ нашуд.")
		return
	_underlying.add_child(_world) # Main _ready now arms both exact detached residents with receiver callback.
	if not _same_pending(boot,menu_generation,ticket,"mounting") or not _sink_is_held() or _receiver.bind_held_scene(_world)!="scene_held":
		_boot_failed("Саҳна бо муҳофизати лозима пайваст нашуд.")
		return
	if not _same_pending(boot,menu_generation,ticket,"mounting"):
		_boot_failed("Иҷозати саҳна ҳангоми пайвастшавӣ қатъ шуд.")
		return
	_phase="held"
	_show("Оғози бозӣ санҷида мешавад…")

func _fit_viewport() -> void:
	if is_instance_valid(_underlying):
		var viewport_size: Vector2 = get_viewport().get_visible_rect().size
		_underlying.size=Vector2i(maxi(1,int(viewport_size.x)),maxi(1,int(viewport_size.y)))

func _owns_checkpoint(node: Node) -> bool:
	return is_instance_valid(node) and node==_checkpoint and is_instance_valid(_world) and node.get_parent()==_world \
		and node.is_inside_tree() and _world.get("world_save")==node

func _sink_is_held() -> bool:
	return _admitted_scope_live() and not _closing and not _forward and not _inside_forward and _phase in ["mounting","held","pairing"] \
		and is_instance_valid(_underlying) and _underlying.get_parent()==self and _underlying.gui_disable_input \
		and not (_underlying.get_parent() is SubViewportContainer) and is_instance_valid(_screen) and not _screen.visible

func _physics_process(_delta: float) -> void:
	if _closing or _phase!="held" or _receiver==null:
		return
	if Time.get_ticks_msec()-_started_ms>MAX_MOUNT_MS or not _admitted_scope_live() or not _sink_is_held():
		_boot_failed("Оғоз тасдиқ нашуд. Ба меню баргардед.")
		return
	var step: String = _receiver.step_held_solo_boot()
	if step in ["held_wait","held_restore_pending"]:
		return
	if step!="ready_input_still_held":
		_boot_failed("Бозӣ бо ин сабт оғоз нашуд.")
		return
	_phase="pairing"
	var grant: Dictionary = _broker.held_grant()
	if grant.is_empty():
		_boot_failed("Иҷозати оғози бозӣ тасдиқ нашуд.")
		return
	var boot: int = _boot_generation
	var generation: int = _view_generation
	var outcome: Variant = _receiver.commit_held_solo_pair(grant)
	if boot!=_boot_generation or generation!=_view_generation or not _accepted_outcome(outcome,grant) \
			or not _sink_is_held() or not _receiver.guard_live_read_only_entry():
		_boot_failed("Тасдиқи оғози бозӣ пурра нашуд.")
		return
	_phase="admitted"
	_menu.hide()
	_after_commit_frame=Engine.get_process_frames()+1
	# Keep viewport input disabled while the old menu input batch drains.
	# A distinct process frame and hot receiver check precede first forwarding.
	if not _runtime_binding_valid() or not _receiver.guard_live_read_only_entry():
		_boot_failed("Пайвасти бозӣ пеш аз идоракунӣ қатъ шуд.")
		return
	_show("Идоракунии бозӣ омода мешавад…")

func _accepted_outcome(outcome: Variant, grant: Dictionary) -> bool:
	if not outcome is Dictionary or outcome.get("status")!="accepted" or not outcome.get("binding") is Dictionary:
		return false
	if not outcome.get("release_movement") is bool or not outcome["release_movement"] \
			or not outcome.get("writer_eligible") is bool or outcome["writer_eligible"] \
			or not outcome.get("lift_external_entry_sink") is bool or not outcome["lift_external_entry_sink"]:
		return false
	var expected_pin: Dictionary = grant.duplicate(true)
	for key: String in ["release_id","witness","held_input_only"]:
		expected_pin.erase(key)
	return outcome["binding"]==expected_pin and outcome.get("release_id")==grant.get("release_id") and outcome.get("witness")==grant.get("witness")

func _sync_menu_receipt(pin: Dictionary, release_id: String) -> bool:
	if _closing or _phase!="pairing" or not _sink_is_held() or _active_ticket!=pin.get("ui_ticket") \
			or not Lease.hex_value(release_id,32,64) or not is_instance_valid(_menu) or not _menu_window.is_empty():
		return false
	var captured_menu: Control = _menu
	var generation: int = _view_generation
	var profile: Variant = captured_menu.call("starting_profile")
	if not profile is Dictionary or captured_menu.call("starting_legacy_settings")!=_selected_profile:
		return false
	_menu_window={"ticket":_active_ticket,"kind":&"new_game" if pin.get("intent")=="new" else &"continue_game",
		"generation":generation,"profile":profile.duplicate(true)}
	_matching_menu_events=0
	captured_menu.call("present_launch_result",_active_ticket,"accepted")
	var ok: bool = _matching_menu_events==1 and is_instance_valid(captured_menu) and captured_menu==_menu \
		and generation==_view_generation and _admitted_scope_live() and _sink_is_held()
	_menu_window={}
	return ok

func _on_menu_approved(kind: StringName, ticket: int, profile: Dictionary, generation: int) -> void:
	if _phase!="pairing" or _menu_window.is_empty() or not _sink_is_held():
		return
	# Exact synchronous one-shot signal only. A mismatch is not corrected by a later repeat.
	if ticket!=_menu_window["ticket"] or kind!=_menu_window["kind"] or generation!=_menu_window["generation"] \
			or generation!=_view_generation or profile!=_menu_window["profile"]:
		_matching_menu_events=-1024
		return
	_matching_menu_events+=1

func _runtime_binding_valid() -> bool:
	return _phase=="admitted" and not _closing and is_instance_valid(_world) and is_instance_valid(_underlying) \
		and _underlying.get_parent()==self and _world.get_parent()==_underlying and _owns_checkpoint(_checkpoint) \
		and _admitted_scope_live()

func _guard_before_tree_frame() -> void:
	if _closing or _phase=="closed":
		return
	if _phase=="awaiting_initial_foreground":
		if not _owns_entire_root() or not _lease.alive():
			_stop_now("Иҷозати муҳити ҷудогона қатъ шуд.",false)
		elif _foreground_ready():
			_phase="menu" # Initial cold shell only, with no previously issued ticket.
			_show_menu()
		return
	if not _admitted_scope_live():
		_stop_now("Иҷозати санҷиш ё ҳолати равзана қатъ шуд.",false)
		return
	if _phase=="admitted":
		if not _runtime_binding_valid() or _receiver==null or not _receiver.guard_live_read_only_entry():
			_stop_now("Пайвасти санҷишии бозӣ қатъ шуд.",false)
		elif not _forward and _after_commit_frame>=0 and Engine.get_process_frames()>_after_commit_frame:
			_screen.show()
			_underlying.gui_disable_input=false
			_underlying.notify_mouse_entered()
			if not _runtime_binding_valid() or not _receiver.guard_live_read_only_entry():
				_stop_now("Пайвасти санҷишии бозӣ қатъ шуд.",false)
				return
			_forward=true
			_show("Ҳолати санҷишӣ: сабти бозӣ баста аст. Esc: бозгашт.")

func _input(event: InputEvent) -> void:
	if _closing or _phase in ["closing","pairing"]:
		get_viewport().set_input_as_handled()
		return
	if _phase!="admitted" or _inside_forward:
		return
	if not _forward:
		get_viewport().set_input_as_handled()
		return
	if not _runtime_binding_valid() or _receiver==null or not _receiver.guard_live_read_only_entry():
		get_viewport().set_input_as_handled()
		_stop_now("Иҷозати идоракунӣ қатъ шуд.",false)
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.echo:
		return
	if event is InputEventKey and event.keycode==KEY_ESCAPE and event.pressed and not event.echo:
		_stop_now("Ба меню баргаштед. Сабти бозӣ тағйир наёфт.",true)
		return
	_inside_forward=true
	_underlying.push_input(event,true)
	_inside_forward=false

func _boot_failed(message: String) -> void:
	_stop_now(message,_admitted_scope_live())

func _stop_now(message: String, reopen: bool) -> void:
	_forward=false # Close the external path before cancellation or any synchronous callbacks.
	_after_commit_frame=-1
	if _closing:
		return
	_closing=true
	_phase="closing"
	_boot_generation+=1
	_view_generation+=1
	# Godot may synthesize an internal mouse-up while removing GUI focus.
	# Brake the actual world controls and keep the checkpoint disabled before toggling the viewport.
	if is_instance_valid(_world) and is_instance_valid(_broker.capability()) and _broker.ticket()>0:
		_world.call("cancel_startup_input",_broker.capability(),_broker.ticket())
	if _receiver!=null and _receiver.status()!="admitted":
		_receiver.abort_held_solo()
	if is_instance_valid(_world):
		_world.process_mode=Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_checkpoint):
		_checkpoint.set("enabled",false)
	if is_instance_valid(_menu):
		_menu.process_mode=Node.PROCESS_MODE_DISABLED
		_menu.hide()
	if is_instance_valid(_screen):
		_screen.hide()
	if is_instance_valid(_underlying):
		_underlying.gui_disable_input=true
	_broker.retire()
	_dispose.call_deferred(message,reopen)

func _dispose(message: String, reopen: bool) -> void:
	var mounted: bool = is_instance_valid(_world) and is_instance_valid(_underlying) and _world.get_parent()==_underlying
	if is_instance_valid(_checkpoint) and _checkpoint.get_parent()==null and not _checkpoint.is_inside_tree():
		_checkpoint.free()
	if is_instance_valid(_world) and not mounted and _world.get_parent()==null and not _world.is_inside_tree():
		_world.free()
	for node: Node in [_menu,_screen,_underlying]:
		if is_instance_valid(node) and node.get_parent()==self:
			remove_child(node)
			node.queue_free()
	_menu=null
	_screen=null
	_underlying=null
	_world=null
	_checkpoint=null
	_receiver=null
	_active_ticket=0
	_menu_window={}
	_selected_profile={}
	_forward=false
	_closing=false
	_phase="closed"
	var wants_quit: bool = _quit_requested
	_quit_requested=false
	# A retained shell may run this deferred cleanup after its actual SceneTree
	# detachment. Never dereference a dead tree, modify successor policy or quit it.
	var tree: SceneTree = _current_policy_tree()
	if tree==null:
		_quit_policy_tree=null
		return
	if reopen and not wants_quit and _admitted_scope_live():
		_phase="menu"
		_show_menu()
		_show(message)
		return
	tree.auto_accept_quit=_prior_auto_quit
	tree.quit_on_go_back=_prior_go_back
	_quit_policy_tree=null
	_show(message)
	if wants_quit and _owns_entire_root() and get_tree()==tree:
		tree.quit()

func _request_close() -> void:
	_quit_requested=_current_policy_tree()!=null
	_stop_now("",false)

func _on_exit_requested(generation: int) -> void:
	if generation==_view_generation and _phase=="menu":
		_request_close()

func _exit_tree() -> void:
	_forward=false
	_after_commit_frame=-1
	if _watch_installed and _phase!="closed" and not _closing:
		_stop_now("",false)
	# The original policy may be restored synchronously while the engine still
	# identifies this exact sole current scene. No detached or successor writes.
	var tree: SceneTree = _current_policy_tree()
	if tree!=null:
		tree.auto_accept_quit=_prior_auto_quit
		tree.quit_on_go_back=_prior_go_back
	_quit_policy_tree=null
	_quit_requested=false

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_application_paused=true
			_revoke_on_foreground_loss()
		NOTIFICATION_APPLICATION_RESUMED:
			_application_paused=false # Never reissue a previously revoked ticket.
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_application_focus_seen=true
			_application_focused=false
			_revoke_on_foreground_loss()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_application_focus_seen=true
			_application_focused=true
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if _phase=="menu" and _current_policy_tree()!=null and is_instance_valid(_menu):
				_menu.call("_go_back")
			elif _phase in ["requested","mounting","held","pairing","admitted"]:
				_stop_now("Ба меню баргаштед. Сабт баста мемонад.",_admitted_scope_live())
		NOTIFICATION_WM_CLOSE_REQUEST:
			if _phase!="closed":
				_request_close()

