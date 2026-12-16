extends SceneTree

const Model = preload("res://capture_model.gd")
const Demo = preload("res://capture_demo.tscn")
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
	_contract_cases()
	_gallery_cases()
	_walk()
	await _scene_cases()
	await _lifecycle_cases()
	if _failures:
		print("LR121_BZ_FAIL checks=%d failures=%d" % [_checks, _failures])
	else:
		print("LR121_BZ_PASS checks=%d engine=%s" % [_checks, Engine.get_version_info().string])
	quit(1 if _failures else 0)


func _contract_cases() -> void:
	for invalid in ["", "/", "А", "x".repeat(49), null, 0]:
		_check(Model.initial(invalid).is_empty(), "invalid session tag")
	var idle := Model.initial("session-a")
	var requested := Model.transition(idle, "request", "ridge")
	var pending: Dictionary = requested.state
	var token: Dictionary = pending.pending
	_check(requested.code == "request_issued" and requested.changed and Model.valid_state(pending),
		"valid first request")
	_check(idle.pending.is_empty() and idle.next_generation == 1 and token.generation == 1,
		"request is immutable and begins at generation one")
	_check(Model.transition(pending, "request", "river").code == "capture_pending", "one in flight")
	_check(Model.transition(idle, "request", "camera").code == "unknown_fixture", "unlisted fixture rejected")
	_check(Model.transition([], "request", "ridge").code == "invalid_state", "untyped state rejected")
	_check(Model.transition(idle, "unknown").code == "invalid_action", "unlisted action rejected")
	var callback := Model.demo_callback(token)
	_check(callback.detail == {"kind": "mock_screenshot", "width": 320, "height": 180,
		"caption": "Теппаи намунавӣ"}, "nominal descriptor contains no image or path")
	var other: Dictionary = Model.transition(Model.initial("session-b"), "request", "ridge").state
	_check(Model.transition(other, "complete", callback).code == "stale_callback",
		"identical generation in another session cannot be applied")
	_check(Model.transition(other, "cancel", token).code == "stale_cancel",
		"cancel from another session cannot be applied")
	var wrong_fixture := callback.duplicate(true)
	wrong_fixture.token.fixture = "river"
	_check(Model.transition(pending, "complete", wrong_fixture).code == "stale_callback",
		"same request ID but wrong fixture rejected")
	var wrong_id := callback.duplicate(true)
	wrong_id.token.request_id = "other"
	_check(Model.transition(pending, "complete", wrong_id).code == "invalid_callback", "noncanonical ID rejected")
	for key_value in [["width", 319], ["width", 320.0], ["height", 180.0], ["kind", "photo"],
			["caption", "unknown"], ["path", "mock-not-a-file"]]:
		var bad := callback.duplicate(true)
		bad.detail[key_value[0]] = key_value[1]
		var rejected := Model.transition(pending, "complete", bad)
		_check(rejected.code == "wrong_descriptor" and not rejected.changed and rejected.state == pending,
			"wrong mock descriptor leaves pending intact " + str(key_value))
	for invalid in [null, {"token": token}, {"token": token, "outcome": "error", "detail": "unapproved"},
			{"token": token, "outcome": false, "detail": callback.detail}]:
		_check(Model.transition(pending, "complete", invalid).code == "invalid_callback",
			"malformed or unrecognised result")
	var canceled := Model.transition(pending, "cancel", token)
	_check(canceled.code == "capture_canceled" and canceled.state.pending.is_empty(), "cancel targeted request")
	_check(Model.transition(canceled.state, "complete", callback).code == "stale_callback",
		"cancelled success rejected")
	var newer: Dictionary = Model.transition(canceled.state, "request", "ridge").state
	_check(newer.pending.generation > token.generation, "generation increases after cancellation")
	_check(Model.transition(newer, "cancel", token).code == "stale_cancel", "old cancel cannot cancel new request")
	_check(Model.transition(newer, "complete", callback).state == newer, "stale success leaves newer pending")
	var failure := Model.demo_callback(newer.pending, "render_declined")
	var failed := Model.transition(newer, "complete", failure)
	_check(failed.code == "failure_recorded" and failed.state.pending.is_empty() and failed.state.gallery.is_empty(),
		"matching known failure settles without adding a shot")
	var next: Dictionary = Model.transition(failed.state, "request", "ridge").state
	_check(Model.transition(next, "complete", failure).code == "stale_callback", "old error cannot settle retry")
	var winner := Model.demo_callback(next.pending)
	var done := Model.transition(next, "complete", winner)
	_check(done.code == "capture_added" and done.state.gallery.size() == 1 and done.state.pending.is_empty(),
		"success inserted exactly once")
	winner.detail.width = 1
	_check(done.state.gallery[0].descriptor.width == 320, "stored descriptor canonical, not aliased to callback")
	_check(Model.transition(done.state, "complete", Model.demo_callback(next.pending)).code == "stale_callback",
		"duplicate successful callback ignored")
	var impossible: Dictionary = done.state.duplicate(true)
	impossible.gallery.push_back(impossible.gallery[0].duplicate(true))
	_check(not Model.valid_state(impossible), "duplicate/nonmonotonic gallery shape rejected")
	var exhaustion := Model.initial("limit")
	exhaustion.next_generation = Model.MAX_GENERATION
	var last: Dictionary = Model.transition(exhaustion, "request", "river").state
	var final: Dictionary = Model.transition(last, "cancel", last.pending).state
	_check(Model.valid_state(final) and Model.transition(final, "request", "river").code == "generation_exhausted",
		"generation never wraps or reuses a token")


func _gallery_cases() -> void:
	var state := Model.initial("gallery")
	var callbacks: Array = []
	for fixture in ["ridge", "river", "courtyard", "ridge"]:
		state = Model.transition(state, "request", fixture).state
		var callback := Model.demo_callback(state.pending)
		callbacks.append(callback)
		state = Model.transition(state, "complete", callback).state
	_check(state.gallery.map(func(item): return item.token.generation) == [4, 3, 2, 1],
		"newest generations first")
	var full := Model.transition(state, "request", "river")
	_check(full.code == "gallery_full" and full.state == state, "capacity is lossless and explicit")
	var removed_id: String = state.gallery[1].entry_id
	state = Model.transition(state, "remove", removed_id).state
	_check(state.gallery.map(func(item): return item.token.generation) == [4, 2, 1],
		"remove an exact arbitrary entry without reordering")
	_check(Model.transition(state, "remove", removed_id).code == "missing_entry", "duplicate removal no-op")
	_check(Model.transition(state, "complete", callbacks[2]).code == "stale_callback",
		"removed capture cannot be reinserted by old callback")
	state = Model.transition(state, "request", "river").state
	var during: Dictionary = Model.transition(state, "remove", state.gallery[0].entry_id).state
	_check(during.pending == state.pending, "remove while waiting does not replace or cancel the request")
	state = Model.transition(during, "complete", Model.demo_callback(during.pending)).state
	_check(state.gallery.map(func(item): return item.token.generation) == [5, 2, 1],
		"new capture receives higher generation despite removed history")


func _walk() -> void:
	var state := Model.initial("adversarial")
	var rng := RandomNumberGenerator.new()
	rng.seed = 121022
	var issued := 0
	var completed := 0
	var callbacks: Array = []
	for index in range(480):
		var fixture: String = Model.FIXTURE_IDS[rng.randi_range(0, Model.FIXTURE_IDS.size() - 1)]
		var next: Dictionary
		match rng.randi_range(0, 5):
			0:
				next = Model.transition(state, "request", fixture)
				if next.code == "request_issued":
					issued += 1
					callbacks.append(Model.demo_callback(next.state.pending))
			1:
				next = Model.transition(state, "cancel", state.pending)
			2:
				next = Model.transition(state, "complete", Model.demo_callback(state.pending))
				if next.code == "capture_added":
					completed += 1
			3:
				next = Model.transition(state, "complete", Model.demo_callback(state.pending, "capture_unavailable"))
			4:
				var item_id: String = state.gallery[0].entry_id if not state.gallery.is_empty() else "missing"
				next = Model.transition(state, "remove", item_id)
			5:
				var payload: Dictionary = callbacks[0] if not callbacks.is_empty() else {}
				next = Model.transition(state, "complete", payload)
		var previous := state.duplicate(true)
		state = next.state
		var previous_generation := 2147483648
		var descending := true
		for item in state.gallery:
			var generation: int = item.token.generation
			descending = descending and generation < previous_generation and generation <= issued
			previous_generation = generation
		_check(state.next_generation == issued + 1 and descending and state.gallery.size() <= Model.CAPACITY,
			"independent bounds/order witness %d" % index)
		if not next.changed:
			_check(state == previous, "rejected event preserves prior state %d" % index)
	_check(issued > 30 and completed > 10, "traversal exercised successful request/completion repeatedly")


func _node(scene: Node, node_name: String) -> Node:
	return scene.find_child(node_name, true, false)


func _press(scene: Node, node_name: String) -> void:
	var button := _node(scene, node_name) as Button
	_check(not button.disabled and button.custom_minimum_size.y >= 48, "native button available " + node_name)
	button.pressed.emit()


func _scene_cases() -> void:
	var scene := Demo.instantiate()
	root.add_child(scene)
	await process_frame
	var gallery := _node(scene, "GalleryRows") as VBoxContainer
	var title := _node(scene, "GalleryHeading") as Label
	var status := _node(scene, "Status") as Label
	_check(_node(scene, "EmptyGallery") != null and "0 аз 4" in title.text, "native empty gallery")
	_check(_node(scene, "CaptureFixture").item_count == 3 and _node(scene, "CompleteButton").disabled,
		"native allowlisted fixture picker and idle completion gate")
	_press(scene, "RequestButton")
	var old_callback := Model.demo_callback(scene.get_preview_snapshot().pending)
	_check(_node(scene, "RequestButton").disabled and root.gui_get_focus_owner() == _node(scene, "CompleteButton"),
		"waiting gate and native focus")
	_press(scene, "CancelButton")
	scene.receive_demo_callback(old_callback)
	_check("кӯҳна" in status.text and _node(scene, "EmptyGallery") != null,
		"old native callback does not add an entry")
	(_node(scene, "CaptureFixture") as OptionButton).select(2)
	_press(scene, "RequestButton")
	_press(scene, "FailButton")
	_check("муваффақ нашуд" in status.text and _node(scene, "EmptyGallery") != null, "provider error UI")
	for _step in range(4):
		_press(scene, "RequestButton")
		_press(scene, "CompleteButton")
	_check("4 аз 4" in title.text and gallery.get_child_count() == 4 and _node(scene, "RequestButton").disabled,
		"native gallery full state")
	var second := gallery.get_child(1)
	_check("160 × 90" in (second.get_node("Descriptor") as Label).text, "native nominal descriptor displayed")
	(second.get_node("Remove") as Button).pressed.emit()
	_check(gallery.get_child_count() == 3 and _node(scene, String(second.name)) == null,
		"native removal targets the selected gallery row")
	_check(root.gui_get_focus_owner() == title and not _node(scene, "RequestButton").disabled,
		"remove restores focus and frees capacity")
	var another := Demo.instantiate()
	root.add_child(another)
	await process_frame
	_check(another.get_preview_snapshot().session != scene.get_preview_snapshot().session
		and another.get_preview_snapshot().gallery.is_empty(), "second native demo is fresh and distinct")
	another.queue_free()
	scene.queue_free()
	await process_frame


func _lifecycle_cases() -> void:
	var host := Control.new()
	root.add_child(host)
	var scene := Demo.instantiate()
	host.add_child(scene)
	await process_frame
	var status := _node(scene, "Status") as Label
	_press(scene, "RequestButton")
	var hidden_callback := Model.demo_callback(scene.get_preview_snapshot().pending)
	var prior_status := status.text
	scene.hide()
	_check(scene.get_preview_snapshot().pending.is_empty(), "direct hide synchronously cancels pending capture")
	scene.receive_demo_callback(hidden_callback)
	_check(scene.get_preview_snapshot().gallery.is_empty() and status.text == prior_status,
		"direct hide rejects completion without UI update")
	scene.show()
	await process_frame
	_check(not _node(scene, "RequestButton").disabled and "бекор шуд" in status.text,
		"reshow exposes cancellation and permits a fresh request")
	_press(scene, "RequestButton")
	var ancestor_callback := Model.demo_callback(scene.get_preview_snapshot().pending)
	host.hide()
	_check(scene.get_preview_snapshot().pending.is_empty(), "ancestor hide also cancels pending")
	scene.receive_demo_callback(ancestor_callback)
	_check(scene.get_preview_snapshot().gallery.is_empty(), "ancestor-hidden completion ignored")
	host.show()
	await process_frame
	_press(scene, "RequestButton")
	var detached_callback := Model.demo_callback(scene.get_preview_snapshot().pending)
	prior_status = status.text
	host.remove_child(scene)
	_check(is_instance_valid(scene) and not scene.is_inside_tree(), "fixture is detached but not freed")
	_check(scene.get_preview_snapshot().pending.is_empty(), "tree exit synchronously cancels pending")
	scene.receive_demo_callback(detached_callback)
	(_node(scene, "RequestButton") as Button).pressed.emit()
	_check(scene.get_preview_snapshot().pending.is_empty() and scene.get_preview_snapshot().gallery.is_empty()
		and status.text == prior_status, "detached callback and queued button do not mutate scene or focus")
	host.add_child(scene)
	await process_frame
	_check(not _node(scene, "RequestButton").disabled and "бекор шуд" in status.text,
		"reattach shows cancellation without rebuilding the standalone session")
	_press(scene, "RequestButton")
	var current: Dictionary = scene.get_preview_snapshot().pending
	_check(current.generation > detached_callback.token.generation, "reattach does not reuse canceled generation")
	scene.receive_demo_callback(detached_callback)
	_check(scene.get_preview_snapshot().pending == current and scene.get_preview_snapshot().gallery.is_empty(),
		"late result after reattach cannot settle the fresh request")
	scene.receive_demo_callback(Model.demo_callback(current))
	_check(scene.get_preview_snapshot().gallery.size() == 1, "new attached matching request succeeds")
	_check(root.gui_get_focus_owner() == _node(scene, "RequestButton"), "accepted attached callback restores live focus")
	host.queue_free()
	await process_frame
