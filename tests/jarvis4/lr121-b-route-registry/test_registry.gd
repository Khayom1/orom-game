extends SceneTree

const Registry = preload("res://route_registry.gd")
const Probe = preload("res://mount_probe.tscn")

class ReadyProbe extends VBoxContainer:
	var on_enter: Callable

	func _ready() -> void:
		on_enter.call(self)


var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, name: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(name)


func _run() -> void:
	await _structural_cases()
	await _lifecycle_cases()
	await _active_root_cases()
	await _provisional_focus_cases()
	await _active_earlier_listener_cases()
	if _failures:
		print("LR121_BR_FAIL checks=%d failures=%d" % [_checks, _failures])
	else:
		print("LR121_BR_PASS checks=%d engine=%s" % [_checks, Engine.get_version_info().string])
	quit(1 if _failures else 0)


func _mock(display: String) -> Registry.MockScreen:
	var frame := VBoxContainer.new()
	var title := Label.new()
	title.text = display
	frame.add_child(title)
	var action := Button.new()
	action.text = "Амали намунавӣ"
	action.accessibility_name = action.text
	frame.add_child(action)
	return Registry.MockScreen.new(frame, action)


func _launcher(parent: Node) -> Button:
	var button := Button.new()
	button.text = "Кушодани намуна"
	parent.add_child(button)
	return button


func _structural_cases() -> void:
	var host := Control.new()
	root.add_child(host)
	var launcher := _launcher(host)
	var registry := Probe.instantiate() as Registry
	host.add_child(registry)
	await process_frame
	var saved: Dictionary[StringName, Registry.MockScreen] = {}
	var handled := {"count": 0}
	var reentry := {"blocked_open": false, "blocked_close": false, "blocked_focus": false, "blocked_restore": false, "old": null}
	_check(not registry.register_mock(&"stock", _mock.bind("Берун")), "unknown route key rejected")
	_check(not registry.register_mock(&"gallery", Callable()), "invalid factory rejected")
	_check(not registry.register_mock(&"gallery", _mock), "unbound required argument rejected")
	_check(registry.current_lease() == null and registry.mount_mock(&"gallery") == null, "empty registry")
	_check(registry.register_mock(&"camera", func():
		var spec := _mock("Камераи намунавӣ")
		saved[&"camera"] = spec
		return spec
	), "trusted camera factory")
	_check(not registry.register_mock(&"camera", _mock.bind("duplicate")), "duplicate factory rejected")
	_check(registry.register_mock(&"gallery", func():
		reentry.blocked_open = registry.mount_mock(&"camera") == null
		reentry.blocked_close = not registry.close_mock(reentry.old)
		var spec := _mock("Галереяи намунавӣ")
		saved[&"gallery"] = spec
		spec.focus.focus_entered.connect(func() -> void:
			reentry.blocked_focus = registry.mount_mock(&"camera") == null
		)
		return spec
	), "gallery factory")
	registry.register_mock(&"messages", func(): return "not a typed screen")
	registry.register_mock(&"map", func():
		var spec := _mock("Харитаи намунавӣ")
		spec.focus = launcher
		return spec
	)
	registry.register_mock(&"clock", func(): return Registry.MockScreen.new(launcher))
	var ready_result := {"reentrant": false, "stole_focus": false}
	registry.register_mock(&"calls", func():
		var bad := ReadyProbe.new()
		var bad_target := _launcher(bad)
		bad.on_enter = func(view: Control) -> void:
			ready_result.reentrant = registry.mount_mock(&"camera") == null
			bad_target.grab_focus()
			ready_result.stole_focus = root.gui_get_focus_owner() == bad_target
			view.hide()
		return Registry.MockScreen.new(bad)
	)

	launcher.grab_focus()
	var camera := registry.mount_mock(&"camera", launcher)
	_check(camera != null and camera.generation() == 1 and camera.route() == &"camera", "first mounted lease")
	reentry.old = camera
	var camera_view := saved[&"camera"].view
	var camera_button := saved[&"camera"].focus as Button
	_check(root.gui_get_focus_owner() == camera_button, "first route moved native focus")
	var outsider := Registry.Lease.new(&"camera", camera.generation())
	_check(registry.owns_callback(camera, camera_view) and registry.owns_callback(camera, camera_button),
		"active lease owns root and child")
	_check(not registry.owns_callback(outsider, camera_view) and not registry.owns_callback(camera, launcher),
		"cloned lease and outside sender rejected")
	camera_button.pressed.connect(func() -> void:
		if registry.owns_callback(camera, camera_button):
			handled.count += 1
	)
	camera_button.pressed.emit()
	_check(handled.count == 1, "native callback under current lease")
	for route in [&"messages", &"map", &"clock", &"calls"]:
		_check(registry.mount_mock(route) == null and registry.current_lease() == camera,
			"bad replacement left working route: " + String(route))
	_check(launcher.get_parent() == host and not launcher.is_queued_for_deletion(), "foreign root untouched")
	_check(ready_result.reentrant and ready_result.stole_focus and root.gui_get_focus_owner() == camera_button,
		"failed on-ready mount and reentrant calls preserve focus")
	var gallery := registry.mount_mock(&"gallery")
	_check(gallery != null and gallery.generation() == 2 and gallery.route() == &"gallery",
		"replacement gets exactly one generation")
	_check(reentry.blocked_open and reentry.blocked_close and reentry.blocked_focus,
		"factory and focus signals cannot reenter an active transition")
	_check(camera_view.is_queued_for_deletion() and not camera_view.visible, "old view retired")
	camera_button.pressed.emit()
	_check(handled.count == 1 and not registry.close_mock(camera), "stale signal and close rejected")
	var gallery_button := saved[&"gallery"].focus
	_check(root.gui_get_focus_owner() == gallery_button, "replacement moves focus")
	var same := registry.mount_mock(&"gallery")
	_check(same.generation() == 3 and same != gallery and not registry.owns_callback(gallery, gallery_button),
		"same-key replacement needs new exact lease")
	launcher.focus_entered.connect(func() -> void:
		reentry.blocked_restore = registry.mount_mock(&"camera") == null
	)
	_check(registry.close_mock(same) and root.gui_get_focus_owner() == launcher and reentry.blocked_restore,
		"explicit close restores weak launcher across replacements")
	_check(registry.current_lease() == null and not registry.close_mock(same), "close consumes lease")
	host.queue_free()
	await process_frame


func _lifecycle_cases() -> void:
	var host := Control.new()
	root.add_child(host)
	var integration := Control.new()
	host.add_child(integration)
	var launcher := _launcher(host)
	var a := Probe.instantiate() as Registry
	var b := Probe.instantiate() as Registry
	integration.add_child(a)
	host.add_child(b)
	await process_frame
	var roots := {"a": null, "b": null}
	a.register_mock(&"music", func():
		var spec := _mock("Мусиқии якум")
		roots.a = spec.view
		return spec
	)
	b.register_mock(&"music", func():
		var spec := _mock("Мусиқии дуюм")
		roots.b = spec.view
		return spec
	)
	var lease_a := a.mount_mock(&"music", launcher)
	var lease_b := b.mount_mock(&"music")
	_check(lease_a.generation() == lease_b.generation() and lease_a.route() == lease_b.route(),
		"distinct hosts deliberately have colliding route/generation")
	_check(not a.owns_callback(lease_b, roots.a) and not b.owns_callback(lease_a, roots.b),
		"exact host-specific identity prevents coincident leases")
	var old_a: Control = roots.a
	integration.hide()
	_check(a.current_lease() == null and not a.owns_callback(lease_a, old_a)
		and a.mount_mock(&"music") == null and old_a.is_queued_for_deletion(),
		"ancestor hide revokes ownership and blocks mount")
	_check(b.owns_callback(lease_b, roots.b), "other host unaffected by hide")
	integration.show()
	var after_hide := a.mount_mock(&"music", launcher)
	_check(after_hide.generation() == 2 and not a.owns_callback(lease_a, roots.a),
		"reshow does not revive old ownership")
	var before_detach: Control = roots.a
	integration.remove_child(a)
	_check(is_instance_valid(a) and a.current_lease() == null and not a.owns_callback(after_hide, before_detach)
		and a.mount_mock(&"music") == null and not a.close_mock(after_hide),
		"detached registry refuses callbacks, mount and close")
	_check(not before_detach.visible and before_detach.is_queued_for_deletion(),
		"detached former root cannot flash on reattach")
	integration.add_child(a)
	var reattached := a.mount_mock(&"music", launcher)
	_check(reattached.generation() == 3 and a.owns_callback(reattached, roots.a),
		"reattach mints new native lease")
	launcher.hide()
	_check(a.close_mock(reattached) and root.gui_get_focus_owner() != launcher,
		"hidden launcher cannot receive focus")
	launcher.show()
	var with_launcher := a.mount_mock(&"music", launcher)
	launcher.queue_free()
	await process_frame
	_check(a.close_mock(with_launcher), "freed weak launcher safely skipped")
	_check(b.close_mock(lease_b), "other host can close its own lease")
	host.queue_free()
	await process_frame


func _active_root_cases() -> void:
	var holder := Control.new()
	root.add_child(holder)
	var registry := Probe.instantiate() as Registry
	holder.add_child(registry)
	await process_frame
	var latest := {"view": null}
	registry.register_mock(&"camera", func():
		var spec := _mock("Камераи намунавӣ")
		latest.view = spec.view
		return spec
	)
	var first := registry.mount_mock(&"camera")
	var formerly_hidden: Control = latest.view
	formerly_hidden.hide()
	_check(registry.current_lease() == null and not registry.owns_callback(first, formerly_hidden),
		"direct active root hide revokes synchronously")
	formerly_hidden.show()
	_check(registry.current_lease() == null and not registry.owns_callback(first, formerly_hidden),
		"active root show cannot revive a revoked lease")
	var second := registry.mount_mock(&"camera")
	var formerly_detached: Control = latest.view
	registry.remove_child(formerly_detached)
	_check(registry.current_lease() == null and not registry.owns_callback(second, formerly_detached),
		"direct removal of active view revokes synchronously")
	registry.add_child(formerly_detached)
	formerly_detached.show()
	_check(registry.current_lease() == null and not registry.owns_callback(second, formerly_detached),
		"direct readd of active view cannot revive lease")
	var fresh := registry.mount_mock(&"camera")
	_check(fresh.generation() == 3 and registry.owns_callback(fresh, latest.view),
		"fresh route after both losses has a new lease")
	formerly_hidden.hide()
	_check(registry.owns_callback(fresh, latest.view), "retired root signals are identity scoped")
	holder.queue_free()
	await process_frame


func _provisional_focus_cases() -> void:
	var holder := Control.new()
	root.add_child(holder)
	var launcher := _launcher(holder)
	var registry := Probe.instantiate() as Registry
	holder.add_child(registry)
	await process_frame
	var baseline := {"spec": null}
	var candidate := {"spec": null, "reentered": false, "saw_provisional_lease": false}
	registry.register_mock(&"camera", func():
		var spec := _mock("Камераи намунавӣ")
		baseline.spec = spec
		return spec
	)
	registry.register_mock(&"gallery", func():
		var spec := _mock("Галереяи намунавӣ")
		candidate.spec = spec
		spec.focus.focus_entered.connect(func() -> void:
			candidate.saw_provisional_lease = registry.current_lease() != null
			candidate.reentered = registry.mount_mock(&"camera") != null
			spec.view.hide()
		)
		return spec
	)
	registry.register_mock(&"music", func():
		var spec := _mock("Мусиқии намунавӣ")
		spec.focus.focus_entered.connect(func() -> void:
			spec.view.hide()
			spec.view.show()
		)
		return spec
	)
	var prior := registry.mount_mock(&"camera", launcher)
	var prior_view: Control = baseline.spec.view
	var prior_focus: Control = baseline.spec.focus
	var rejected := registry.mount_mock(&"gallery")
	_check(rejected == null and not candidate.saw_provisional_lease and not candidate.reentered,
		"focus-time self-hide rejects without handing out a provisional lease or permitting reentry")
	_check(registry.current_lease() == prior and registry.owns_callback(prior, prior_view)
		and not prior_view.is_queued_for_deletion(), "focus-time failure preserves prior route")
	_check(root.gui_get_focus_owner() == prior_focus, "focus-time failure restores prior native focus")
	_check(candidate.spec.view.is_queued_for_deletion(), "failed provisional view reclaimed")
	candidate.spec.view.show()
	_check(registry.current_lease() == prior, "showing rejected provisional view grants no authority")
	_check(registry.mount_mock(&"music") == null and registry.current_lease() == prior,
		"hide-then-show during a single focus callback is still rejected")
	_check(root.gui_get_focus_owner() == prior_focus and not prior_view.is_queued_for_deletion(),
		"transient hide rollback preserves old focus and installed route")
	var masked := {"spec": null, "hidden": 0, "reshown": false}
	registry.register_mock(&"weather", func():
		var spec := _mock("Обу ҳавои намунавӣ")
		masked.spec = spec
		# This earlier listener runs before the provisional registry listener.
		spec.view.visibility_changed.connect(func() -> void:
			if spec.view.is_inside_tree() and not spec.view.is_visible_in_tree():
				masked.hidden += 1
				spec.view.show()
				masked.reshown = spec.view.is_visible_in_tree()
		)
		spec.focus.focus_entered.connect(func() -> void:
			spec.view.hide()
		)
		return spec
	)
	var masked_result := registry.mount_mock(&"weather")
	_check(masked.hidden > 0 and masked.reshown, "earlier listener observed native hide and synchronously re-showed candidate")
	_check(masked_result == null and registry.current_lease() == prior and not prior_view.is_queued_for_deletion(),
		"earlier re-show cannot conceal provisional visibility loss from route settlement")
	_check(masked.spec.view.is_queued_for_deletion() and root.gui_get_focus_owner() == prior_focus,
		"masked provisional failure reclaims candidate and restores prior focus")
	var next := registry.mount_mock(&"camera")
	_check(next.generation() == 2, "failed candidates consumed no generation")
	holder.queue_free()
	await process_frame


func _active_earlier_listener_cases() -> void:
	var holder := Control.new()
	root.add_child(holder)
	var registry := Probe.instantiate() as Registry
	holder.add_child(registry)
	await process_frame
	var masked := {"view": null, "armed": false, "reshown": false}
	registry.register_mock(&"weather", func():
		var spec := _mock("Обу ҳавои фаъол")
		masked.view = spec.view
		spec.view.visibility_changed.connect(func() -> void:
			if masked.armed and not spec.view.is_visible_in_tree():
				spec.view.show()
				masked.reshown = spec.view.is_visible_in_tree()
		)
		return spec
	)
	registry.register_mock(&"map", func():
		var spec := _mock("Харитаи солим")
		masked.view = spec.view
		return spec
	)
	var original := registry.mount_mock(&"weather")
	var original_view: Control = masked.view
	masked.armed = true
	original_view.show()
	_check(registry.current_lease() == original and not masked.reshown,
		"ordinary no-op show does not retire a healthy committed route")
	original_view.hide()
	masked.armed = false
	_check(masked.reshown, "earlier native listener re-showed the committed root")
	_check(registry.current_lease() == null and not registry.owns_callback(original, original_view)
		and original_view.is_queued_for_deletion(), "committed root re-show cannot preserve exact old lease")
	var healthy := registry.mount_mock(&"map")
	var healthy_root: Control = masked.view
	var successor := registry.mount_mock(&"map")
	_check(healthy.generation() == 2 and successor.generation() == 3
		and registry.current_lease() == successor and registry.owns_callback(successor, masked.view),
		"healthy replacement does not falsely revoke the newly committed route")
	_check(not registry.owns_callback(healthy, healthy_root) and not registry.close_mock(original),
		"old lifecycle and stale close cannot revoke a successor")
	holder.queue_free()
	await process_frame
