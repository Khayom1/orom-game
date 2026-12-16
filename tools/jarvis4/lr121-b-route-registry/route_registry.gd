extends Control
## Detached mount registry for trusted mock factories; it has no routes or providers by default.

class MockScreen extends RefCounted:
	var view: Control
	var focus: Control

	func _init(view_root: Control, initial_focus: Control = null) -> void:
		view = view_root
		focus = initial_focus


class Lease extends RefCounted:
	var _route: StringName
	var _generation: int

	func _init(route_key: StringName, generation: int) -> void:
		_route = route_key
		_generation = generation

	func route() -> StringName:
		return _route

	func generation() -> int:
		return _generation


# Existing standalone B shell's app keys; navigation/folders remain its own concern.
const ROUTES := [&"map", &"messages", &"camera", &"settings", &"gallery",
	&"music", &"contacts", &"calls", &"weather", &"clock"]
const MAX_GENERATION := 2147483647

var _factories: Dictionary[StringName, Callable] = {}
var _generation := 0
var _active_route: StringName = &""
var _active_lease: Lease
var _active_view: Control
var _active_visibility: Callable
var _active_exiting: Callable
var _return_focus: WeakRef
var _transitioning := false
var _initialized := false


func _ready() -> void:
	_initialized = true
	visibility_changed.connect(_visibility_changed)


func _exit_tree() -> void:
	_revoke()


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		_revoke()


func _live() -> bool:
	return (_initialized and not is_queued_for_deletion() and is_inside_tree() and is_visible_in_tree())


func register_mock(route_key: StringName, factory: Callable) -> bool:
	# Injection is local/trusted only. This does not sandbox arbitrary Callables.
	if (_transitioning or route_key not in ROUTES or not factory.is_valid()
			or factory.get_argument_count() != 0 or _factories.has(route_key)):
		return false
	_factories[route_key] = factory
	return true


func _matches(lease: Lease) -> bool:
	return (lease != null and lease == _active_lease and lease.route() == _active_route
		and lease.generation() == _generation)


func _view_live(view: Control) -> bool:
	return (is_instance_valid(view) and view.get_parent() == self and view.is_inside_tree()
		and view.is_visible_in_tree() and not view.is_queued_for_deletion())


func current_lease() -> Lease:
	if not _transitioning and _live() and _view_live(_active_view) and _matches(_active_lease):
		return _active_lease
	return null


func owns_callback(lease: Lease, sender: Control) -> bool:
	if current_lease() == null or not _matches(lease) or not is_instance_valid(sender):
		return false
	return (sender.is_inside_tree() and sender.is_visible_in_tree() and not sender.is_queued_for_deletion()
		and sender.get_viewport() == get_viewport()
		and (sender == _active_view or _active_view.is_ancestor_of(sender)))


func _focusable(control: Control) -> bool:
	return (is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree()
		and not control.is_queued_for_deletion() and control.get_viewport() == get_viewport()
		and control.focus_mode == Control.FOCUS_ALL and (not control is BaseButton or not control.disabled))


func _outside_mount(control: Control) -> bool:
	return _focusable(control) and control != self and not is_ancestor_of(control)


func _retire(view: Control) -> void:
	# Only retire a view we still own. No structural removal from an exit/ready hook.
	if is_instance_valid(view) and view.get_parent() == self and not view.is_queued_for_deletion():
		view.queue_free()
		view.hide()


func _observe_active(view: Control, lease: Lease) -> void:
	_active_visibility = _active_visibility_changed.bind(view, lease)
	_active_exiting = _active_left_tree.bind(view, lease)
	view.visibility_changed.connect(_active_visibility)
	view.tree_exiting.connect(_active_exiting)


func _remove_active_observers(view: Control) -> void:
	if is_instance_valid(view):
		if view.visibility_changed.is_connected(_active_visibility):
			view.visibility_changed.disconnect(_active_visibility)
		if view.tree_exiting.is_connected(_active_exiting):
			view.tree_exiting.disconnect(_active_exiting)
	_active_visibility = Callable()
	_active_exiting = Callable()


func _active_visibility_changed(view: Control, lease: Lease) -> void:
	# This observer was bound only after a visible mount settled. The event
	# revokes that exact lifetime even if an earlier listener re-showed it.
	if view == _active_view and lease == _active_lease:
		_revoke()


func _active_left_tree(view: Control, lease: Lease) -> void:
	if view == _active_view and lease == _active_lease:
		_revoke()


func _revoke() -> WeakRef:
	var destination := _return_focus
	var old := _active_view
	_active_lease = null
	_active_view = null
	_active_route = &""
	_return_focus = null
	_remove_active_observers(old)
	_retire(old)
	return destination


func _failed_candidate(view: Control) -> void:
	if not is_instance_valid(view) or view.is_queued_for_deletion():
		return
	if view.get_parent() == self:
		_retire(view)
	elif view.get_parent() == null and not view.is_inside_tree() and view != self:
		# Only a typed unparented spec transfers such a view to this registry.
		view.queue_free()


func _abort_mount(prior: WeakRef) -> Lease:
	if _live() and prior != null:
		var target := prior.get_ref() as Control
		if _focusable(target) and get_viewport().gui_get_focus_owner() != target:
			target.grab_focus()
	_transitioning = false
	return null


func mount_mock(route_key: StringName, launcher: Control = null) -> Lease:
	if (_transitioning or not _live() or not _factories.has(route_key)
			or _generation >= MAX_GENERATION):
		return null
	var factory: Callable = _factories[route_key]
	if not factory.is_valid():
		return null
	var focused := get_viewport().gui_get_focus_owner()
	var prior: WeakRef = weakref(focused) if focused != null else null
	_transitioning = true
	var candidate: Variant = factory.call()
	if not candidate is MockScreen:
		return _abort_mount(prior)
	var view: Control = candidate.view
	var focus: Control = candidate.focus
	# Do not claim, cross-mount, or free another tree's already owned root.
	if (not is_instance_valid(view) or view == self or view.is_ancestor_of(self)
			or view.get_parent() != null or view.is_inside_tree() or view.is_queued_for_deletion()):
		return _abort_mount(prior)
	if not _live() or (is_instance_valid(focus) and focus != view and not view.is_ancestor_of(focus)):
		_failed_candidate(view)
		return _abort_mount(prior)
	# Keep the prior route installed while add/ready/focus signals settle. A
	# temporary hide followed by show is still a failed provisional lifetime.
	var lifecycle := {"dropped": false, "confirmed_visible": false}
	var pending_visibility := func() -> void:
		# Once visibly attached, a signal records a transition even if an
		# earlier listener already re-showed the candidate before this call.
		if lifecycle.confirmed_visible or not view.is_visible_in_tree():
			lifecycle.dropped = true
	var pending_exiting := func() -> void:
		lifecycle.dropped = true
	view.visibility_changed.connect(pending_visibility)
	view.tree_exiting.connect(pending_exiting)
	add_child(view)
	if not lifecycle.dropped and _live() and _view_live(view):
		lifecycle.confirmed_visible = true
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if _focusable(focus) and (focus == view or view.is_ancestor_of(focus)):
			focus.grab_focus()
	var settled: bool = not lifecycle.dropped and _live() and _view_live(view)
	if is_instance_valid(view):
		if view.visibility_changed.is_connected(pending_visibility):
			view.visibility_changed.disconnect(pending_visibility)
		if view.tree_exiting.is_connected(pending_exiting):
			view.tree_exiting.disconnect(pending_exiting)
	if not settled:
		_failed_candidate(view)
		return _abort_mount(prior)

	# No external callback holds this lease before the candidate settles.
	var previous := _active_view
	if _outside_mount(launcher):
		_return_focus = weakref(launcher)
	_remove_active_observers(previous)
	_generation += 1
	_active_route = route_key
	var mounted := Lease.new(route_key, _generation)
	_active_lease = mounted
	_active_view = view
	_observe_active(view, mounted)
	_retire(previous)
	_transitioning = false
	return mounted if current_lease() == mounted else null


func close_mock(lease: Lease) -> bool:
	if current_lease() == null or not _matches(lease):
		return false
	_transitioning = true
	var destination := _revoke()
	if _live() and destination != null:
		var launcher := destination.get_ref() as Control
		if _outside_mount(launcher):
			launcher.grab_focus()
	_transitioning = false
	return true
