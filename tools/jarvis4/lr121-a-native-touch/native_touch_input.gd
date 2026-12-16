extends Control
## Main-window adapter. The game must explicitly arbitrate overlays/context before enabling it.

const Router := preload("res://touch_router.gd")
const CONTACT_CAP := 65536
var router = Router.new()
var _input_allowed := true
# A returning window, returning app focus, and an app resume are separate events.
var _app_paused := false
var _app_unfocused := false
var _window_unfocused := false


## Emulated and native device streams can use the same OS touch index.
static func contact_key(device: int, index: int) -> int:
	if index < 0 or index >= CONTACT_CAP:
		return -1
	if device == InputEvent.DEVICE_ID_EMULATION:
		return CONTACT_CAP * CONTACT_CAP + index
	if device < 0 or device >= CONTACT_CAP:
		return -1
	return device * CONTACT_CAP + index


func _ready() -> void:
	get_viewport().size_changed.connect(refresh_geometry)
	visibility_changed.connect(_visibility_changed)
	refresh_geometry()


func _exit_tree() -> void:
	router.cancel_all()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_app_unfocused = true
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_window_unfocused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_app_unfocused = false
		NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_window_unfocused = false
		_:
			return
	if _lifecycle_blocked():
		# Terminal OS events may be missing after suspension or focus loss.
		router.cancel_all()
		queue_redraw()
	elif is_node_ready():
		refresh_geometry()


func _lifecycle_blocked() -> bool:
	return _app_paused or _app_unfocused or _window_unfocused


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		router.cancel_all(true)
	else:
		refresh_geometry()


func set_fixture_input_allowed(allowed: bool) -> void:
	_input_allowed = allowed
	if not allowed:
		router.cancel_all(true)
	queue_redraw()


func refresh_geometry() -> void:
	var view_rect := get_viewport().get_visible_rect()
	var safe := view_rect
	if OS.get_name() in ["Android", "iOS"]:
		var window_rect := Rect2(Vector2(DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))
		var native_safe := Rect2(DisplayServer.get_display_safe_area())
		safe = Router.map_safe_rect(view_rect, window_rect, native_safe)
	router.configure(view_rect, safe)
	queue_redraw()


func _input(event: InputEvent) -> void:
	var available := _input_allowed and is_visible_in_tree() and not _lifecycle_blocked()
	var handled := false
	if event is InputEventScreenTouch:
		var key := contact_key(event.device, event.index)
		if event.pressed and not event.canceled:
			if available:
				refresh_geometry()
				handled = router.press(key, event.position)
			# A repeated down must not start another role or propagate to another listener.
			handled = handled or router.knows_contact(key)
		else:
			# Cleanup is allowed while gated; a terminal cannot produce a positive tap then.
			handled = router.finish(key, event.position, event.canceled or not available)
	elif event is InputEventScreenDrag:
		var key := contact_key(event.device, event.index)
		handled = available and router.drag(key, event.position, event.screen_relative)
		handled = handled or router.knows_contact(key)
	if handled:
		get_viewport().set_input_as_handled()
		queue_redraw()
