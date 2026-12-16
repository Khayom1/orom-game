extends SceneTree
## Run only after J1 confirms the exclusive Godot verification lease.
## This fixture is loopback-only; no native Android, real Wi-Fi, or existing world.
const Group = preload("res://game/lr099/lan_group_session.gd")
var _nodes: Array = []
var _failures: Array[String] = []
var _cases: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _ok(condition: bool, check: String) -> void:
	if not condition:
		_failures.append(check)
		push_error(check)

func _peer(label: String):
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, branch.get_path())
	var lan = Group.new()
	lan.name = "LAN"
	lan.storage_path = "user://leased-lobby-" + label + ".json"
	branch.add_child(lan)
	_nodes.append(branch)
	return lan

func _wait(check: Callable, duration_ms: int = 5000) -> bool:
	var end := Time.get_ticks_msec() + duration_ms
	while not bool(check.call()) and Time.get_ticks_msec() < end:
		await process_frame
	return bool(check.call())

func _has_phase(lan: Variant, wanted: String) -> bool:
	return str(lan.lobby_view()["phase"]) == wanted

func _registered(lan: Variant, count: int) -> bool:
	return _has_phase(lan, "lobby") and int(lan.lobby_view()["peers"].size()) == count

func _clear_fixture() -> void:
	for b in _nodes.duplicate():
		var lan = b.get_node_or_null("LAN")
		if lan != null:
			lan.leave()
		set_multiplayer(null, b.get_path())
		b.queue_free()
	_nodes.clear()
	await process_frame
	await process_frame

func _test_count(n: int, port: int) -> void:
	var prefix := "R%d_" % n
	var host := _peer(prefix + "host")
	host.set_lobby_route_token(701)
	if n == 2:
		_ok(host.group_start() != OK, "start without a room")
	var guests: Array = []
	for i in range(n - 1):
		guests.append(_peer(prefix + "guest%d" % i))
	var scanning := false
	if n == 2:
		scanning = guests[0].group_discover("127.0.0.1") == OK
		_ok(scanning, "loopback passive listing open")
	var active := host.group_host("Мизбон", "127.0.0.1", port, n == 2) == OK
	_ok(active, "host bind on assigned loopback port %d" % port)
	if not active:
		await _clear_fixture()
		return
	var discovered := false
	if scanning:
		discovered = await _wait(func() -> bool: return not guests[0]._discovery.listing().is_empty(), 3500)
		_ok(discovered, "passive localhost room announcement")
	for i in range(n - 1):
		var error: Error = ERR_CANT_CONNECT
		if i == 0 and discovered:
			var row: Dictionary = guests[i]._discovery.listing()[0]
			_ok(row["address"] == "127.0.0.1" and row["port"] == port, "exact discovered endpoint")
			error = guests[i].group_join_discovered(str(row["key"]), "Бозигар %d" % (i + 1))
		else:
			error = guests[i].group_join_manual("127.0.0.1", port, "Бозигар %d" % (i + 1))
		_ok(error == OK, "explicit join allowed at requested count %d" % n)
		_ok(await _wait(_registered.bind(host, i + 2)), "host registry count %d" % (i + 2))
		_ok(await _wait(_registered.bind(guests[i], i + 2)), "client authenticated room snapshot")
	_ok(not host.is_host() and not host.is_connected_session(), "no legacy world authority before start")
	host.publish_world_state({"clock": 1})
	_ok(host.world_state.is_empty(), "host world stays unpublished before consent")
	_ok(host.group_start() != OK and guests[0].group_start() != OK, "unready/guest start refused")
	if n == 3:
		var save_profile: String = guests[0].profile_id
		var original_room: String = host.lobby_view()["room_id"]
		guests[0].group_leave()
		_ok(await _wait(_registered.bind(host, 2), 5000), "leave removes only disconnected guest")
		_ok(guests[0].group_reconnect() == OK, "explicit pre-start reconnect")
		_ok(await _wait(_registered.bind(host, 3)), "pre-start reconnect restores participant")
		_ok(await _wait(_registered.bind(guests[0], 3)), "rejoined exact room state")
		_ok(guests[0].profile_id == save_profile and guests[0].lobby_view()["room_id"] == original_room,
			"pre-start reconnect preserves stock profile and room equality")
	if n == 4:
		var fifth := _peer(prefix + "fifth")
		# ENet reports capacity loss asynchronously; the count must never become five.
		fifth.group_join_manual("127.0.0.1", port, "Панҷум")
		_ok(await _wait(_has_phase.bind(fifth, "error"), 14000), "fifth connection is refused")
		_ok(host.lobby_view()["peers"].size() == 4, "four-participant bound")
	var guest_generation: int = guests[0].lobby_view()["generation"]
	var host_generation: int = host.lobby_view()["generation"]
	_ok(host.group_set_ready(true) == OK, "host ready intent")
	for g in guests:
		_ok(g.group_set_ready(true) == OK, "guest ready intent")
	_ok(await _wait(func() -> bool: return host._lobby.ready_to_start()), "authenticated all-ready roster")
	_ok(host.group_start() == ERR_UNCONFIGURED, "unset source precheck refuses consent request")
	host.before_lobby_play = func(_snap: Dictionary) -> String: return "hold"
	_ok(host.group_start() == ERR_BUSY, "fixture readiness veto preserved")
	host.before_lobby_play = func(snap: Dictionary) -> String:
		return "" if snap["peers"].size() == n else "aged roster"
	_ok(host.group_start() == OK, "host requests source consent with exact ready roster")
	_ok(await _wait(_has_phase.bind(guests[0], "start_held")), "real client observes committed source-only consent")
	for g in guests:
		_ok(await _wait(_has_phase.bind(g, "start_held")), "every joined peer sees the same held source receipt")
	_ok(host.lobby_view()["route_token"] == 701 and host.lobby_view()["generation"] == host_generation
			and guests[0].lobby_view()["generation"] == guest_generation, "room UI generation stable")
	_ok(not host.is_host() and not host.is_connected_session() and not guests[0].is_connected_session(),
		"stock gameplay never enabled, even after unanimous acknowledgement")
	_ok(host.lobby_view()["local_peer_id"] == 1 and guests[0].lobby_view()["local_peer_id"] > 1,
		"unchanged transport player IDs")
	_ok(not host.lobby_view()["gameplay_permitted"] and not guests[0].lobby_view()["gameplay_permitted"],
		"source receipt never claims gameplay")
	host.publish_world_state({"clock": 42.0})
	guests[0].publish_player_state({"position": Vector3(0, 1, 80), "pose": "idle"})
	await process_frame
	_ok(host.world_state.is_empty() and guests[0].world_state.is_empty() and host.player_states.is_empty(),
		"stock world and pose APIs cannot leak into the held lobby")
	_cases.append({"participants": n, "host_peer_id": 1, "lobby_open": true, "source_start_held": true, "gameplay_permitted": false})
	host.group_leave()
	for g in guests:
		_ok(await _wait(_has_phase.bind(g, "error"), 9000), "host departure reaches explicit safe client error")
		_ok(g.player_states.is_empty() and g.world_state.is_empty() and g.peers.is_empty(),
			"client departure clears replica, roster and prior gameplay state")
	await _clear_fixture()

func _test_reentrant(port: int) -> void:
	var owner := _peer("leave_from_status_owner")
	var on_open := func(state_: String, _message: String) -> void:
		if state_ == "lobby_host":
			owner.group_leave()
	owner.status_changed.connect(on_open)
	_ok(owner.group_host("Мизбон", "127.0.0.1", port, false) != OK, "synchronous Leave vetoes start/advertise")
	_ok(owner.lobby_view()["phase"] == "offline", "no cancelled host success")
	owner.status_changed.disconnect(on_open)
	_ok(owner.group_host("Мизбон", "127.0.0.1", port, false) == OK, "new room remains possible after veto")
	var guest := _peer("leave_from_pending_guest")
	guest.lobby_changed.connect(func(view: Dictionary) -> void:
		if view["phase"] == "start_pending":
			guest.group_leave()
	)
	var held := [false]
	owner.lobby_start_held.connect(func(_view: Dictionary) -> void: held[0] = true)
	_ok(guest.group_join_manual("127.0.0.1", port, "Меҳмон") == OK, "connect cancellation fixture")
	_ok(await _wait(_registered.bind(guest, 2)), "cancel fixture guest registered")
	owner.before_lobby_play = func(_snapshot: Dictionary) -> String: return ""
	owner.group_set_ready(true)
	guest.group_set_ready(true)
	_ok(await _wait(func() -> bool: return owner._lobby.ready_to_start()), "cancel fixture ready")
	_ok(owner.group_start() == OK, "cancel fixture begins vote")
	_ok(await _wait(_has_phase.bind(owner, "error"), 10000), "lost exact voter closes old source request")
	_ok(not held[0] and guest.lobby_view()["phase"] == "offline", "no stale ACK/receipt after synchronous leave")
	await _clear_fixture()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_int():
		push_error("Supply one private loopback test base port, e.g. -- 28581")
		quit(2)
		return
	var first := int(args[0])
	if first < 28000 or first > 64500:
		push_error("Fixture base port outside approved local range")
		quit(2)
		return
	for n in [2, 3, 4]:
		await _test_count(n, first+n)
	await _test_reentrant(first+5)
	print(JSON.stringify({"scope": "Godot desktop loopback fixture only, no physical device/native game",
		"cases": _cases, "failures": _failures}, "  ", true))
	quit(0 if _failures.is_empty() else 1)
