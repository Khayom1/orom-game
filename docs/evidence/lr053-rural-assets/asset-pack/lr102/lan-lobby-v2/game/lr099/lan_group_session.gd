extends "res://game/lan_session.gd"
## LR-099 additive adapter. Do not make this the live LAN node before J1 acceptance.
## The parent still owns ENet IDs, profile IDs, world/seat authority, storage and voice.
signal lobby_changed(view: Dictionary)
signal lobby_start_held(view: Dictionary)
signal discovery_changed(rows: Array, scanning: bool, reason: String)

const POLICY = preload("res://game/lr099/lan_lobby_policy.gd")
const BEACON = preload("res://game/lr099/lan_beacon.gd")
const OWNER_ID := 1
const REGISTER_TIMEOUT_MS := 7000
const START_VOTE_TIMEOUT_MS := 5000

var before_lobby_play := Callable()
var _lobby = POLICY.new()
var _discovery = BEACON.new()
var _group_mode := false
var _lobby_owner := false
var _closing_group := false
var _expected_room := ""
var _start_context: Dictionary = {}
var _start_wait_since := 0
var _start_held := false
var _client_ack_sent := false
var _start_hook_running := false
var _opening_group := false
var _room_port := 0
var _last_manual_host := ""
var _last_manual_port := DEFAULT_PORT
var _last_manual_room := ""
var _group_generation := 0
var _ui_route_token := 0
var _route_revision := 0

func _exit_tree() -> void:
	_closing_group = true
	_discovery.close()
	super._exit_tree()

func lobby_view(reason: String = "") -> Dictionary:
	var snapshot: Dictionary = _lobby.snapshot() if _lobby_owner else _lobby.snapshot_current.duplicate(true)
	if snapshot.is_empty():
		snapshot = {
			"room_id": "", "phase": ("joining" if state == "connecting" else ("error" if state == "error" else "offline")),
			"host_peer_id": OWNER_ID, "max_players": MAX_PLAYERS, "peers": [], "epoch": 0, "revision": 0,
		}
	if snapshot["phase"] == "started":
		snapshot["phase"] = "start_held" if _start_held else "start_pending"
	snapshot["gameplay_permitted"] = false
	snapshot["is_host"] = _lobby_owner
	snapshot["local_peer_id"] = OWNER_ID if _lobby_owner else (multiplayer.get_unique_id() if _group_mode and not _closing_group else 0)
	snapshot["generation"] = _group_generation
	snapshot["route_token"] = _ui_route_token
	snapshot["reason"] = reason
	return snapshot

func set_lobby_route_token(token: int) -> void:
	var next := maxi(0, token)
	if next != _ui_route_token:
		_ui_route_token = next
		_route_revision += 1

func _group_idle() -> bool:
	return not _group_mode and _enet == null and not _closing_group and not _opening_group

func _emit_group(reason: String = "") -> void:
	lobby_changed.emit(lobby_view(reason))

func _group_context() -> Dictionary:
	return {
		"active": _group_mode and not _closing_group and _enet != null and multiplayer.multiplayer_peer == _enet,
		"transport": _enet.get_instance_id() if _enet != null else 0,
		"generation": _group_generation, "route": _ui_route_token, "route_revision": _route_revision,
		"room": _session_id, "owner": _lobby_owner,
	}

func _group_live(mark: Dictionary) -> bool:
	return POLICY.emission_live(mark, _group_context())

func _idle_live(generation: int, route: int) -> bool:
	return _group_idle() and generation == _group_generation and route == _route_revision

func _same_group_transport(mark: Dictionary) -> bool:
	return _group_mode and not _closing_group and _enet != null \
		and mark.get("generation") == _group_generation and mark.get("transport") == _enet.get_instance_id()

func _group_open_allowed(generation: int, route: int) -> bool:
	if not before_session_start.is_valid():
		return _idle_live(generation, route)
	_opening_group = true
	var reply: Variant = before_session_start.call()
	_opening_group = false
	if not _idle_live(generation, route):
		return false
	if reply is String and reply.is_empty():
		return true
	_set_status(state, str(reply) if reply is String else "Аввал амали ҷориро анҷом диҳед.")
	return false

func is_connected_session() -> bool:
	return not _group_mode and not _closing_group and super.is_connected_session()

func is_host() -> bool:
	return not _group_mode and not _closing_group and super.is_host()

func _group_close_as_error(message: String, reason: String) -> void:
	var generation := _group_generation
	var route := _route_revision
	leave()
	if not _idle_live(generation, route):
		return
	_set_status("error", message)
	if _idle_live(generation, route):
		_emit_group(reason)


func _safe_lobby_name(raw: String) -> String:
	var label := _clean_name(raw)
	return label if POLICY.text_valid(label) else "Меҳмон"

func host(display_name: String = "Меҳмон", port: int = DEFAULT_PORT) -> Error:
	# Legacy phone actions cannot silently tear down or replace a staged group lobby.
	return ERR_BUSY if _group_mode or _closing_group or _opening_group else super.host(display_name, port)

func join(address: String, display_name: String = "Меҳмон", port: int = DEFAULT_PORT) -> Error:
	return ERR_BUSY if _group_mode or _closing_group or _opening_group else super.join(address, display_name, port)

func group_host(display_name: String, interface_ip: String, port: int = DEFAULT_PORT, announce: bool = true) -> Error:
	if not _group_idle():
		return ERR_BUSY
	interface_ip = interface_ip.strip_edges()
	if not BEACON.owned_address(interface_ip) or not BEACON.port_valid(port):
		return ERR_INVALID_PARAMETER
	var generation := _group_generation
	var route := _route_revision
	if not _group_open_allowed(generation, route):
		return ERR_BUSY
	_discovery.cancel()
	var session := ENetMultiplayerPeer.new()
	session.set_bind_ip(interface_ip)
	var error := session.create_server(port, MAX_PLAYERS - 1, TRANSPORT_CHANNELS)
	if error != OK:
		_set_status("error", "Порт дастрас нест. Порти дигарро интихоб кунед.")
		if _idle_live(generation, route):
			_emit_group("host_failed")
		return error
	# Keep the stock transport identity and connection capacity.
	local_name = _safe_lobby_name(display_name)
	_session_id = Crypto.new().generate_random_bytes(8).hex_encode()
	_lobby.clear()
	if not _lobby.begin(_session_id, local_name):
		session.close()
		_session_id = ""
		_set_status("error", "Ҳуҷраи маҳаллӣ сохта нашуд.")
		if _idle_live(generation, route):
			_emit_group("host_failed")
		return ERR_CANT_CREATE
	_lobby_owner = true
	_group_mode = true
	_group_generation += 1
	_room_port = port
	_last_port = port
	peers[OWNER_ID] = {"name": local_name, "profile": profile_id, "sharing_location": false}
	_enet = session
	multiplayer.multiplayer_peer = _enet
	# A transport lobby is intentionally neither stock hosting nor connected gameplay.
	var mark := _group_context()
	_set_status("lobby_host", "Ҳуҷраи маҳаллӣ · %d" % port)
	if not _group_live(mark):
		return ERR_BUSY
	peers_changed.emit()
	if not _group_live(mark):
		return ERR_BUSY
	var reason := "room_open"
	if announce and _discovery.start_advertising(interface_ip) != OK:
		reason = "discovery_unavailable_manual_ip"
	_emit_group(reason)
	return OK if _group_live(mark) else ERR_BUSY

func group_join_manual(address: String, port: int, display_name: String) -> Error:
	return _group_join(address, port, display_name, "")

func group_join_discovered(key: String, display_name: String) -> Error:
	var row: Dictionary = _discovery.select(key, Time.get_ticks_msec())
	if row.is_empty():
		return ERR_DOES_NOT_EXIST
	return _group_join(str(row["address"]), int(row["port"]), display_name, str(row["room_id"]))

func group_reconnect() -> Error:
	# Explicit reconnect only. Ongoing matches reject all late admission.
	if _last_manual_host.is_empty():
		return ERR_UNCONFIGURED
	return _group_join(_last_manual_host, _last_manual_port, local_name, _last_manual_room)

func _group_join(address: String, port: int, display_name: String, expected_room: String) -> Error:
	if not _group_idle():
		return ERR_BUSY
	address = address.strip_edges()
	if not BEACON.literal_lan(address) or not is_lan_address(address) or not BEACON.port_valid(port) \
		or (not expected_room.is_empty() and not POLICY.room_valid(expected_room)):
		return ERR_INVALID_PARAMETER
	var generation := _group_generation
	var route := _route_revision
	if not _group_open_allowed(generation, route):
		return ERR_BUSY
	_discovery.cancel()
	var session := ENetMultiplayerPeer.new()
	var error := session.create_client(address, port, TRANSPORT_CHANNELS)
	if error != OK:
		_set_status("error", "Пайвастшавии маҳаллӣ оғоз нашуд.")
		if _idle_live(generation, route):
			_emit_group("join_failed")
		return error
	_group_mode = true
	_group_generation += 1
	_lobby_owner = false
	_lobby.clear()
	_expected_room = expected_room
	_last_manual_host = address
	_last_manual_port = port
	_last_manual_room = expected_room
	local_name = _safe_lobby_name(display_name)
	_enet = session
	multiplayer.multiplayer_peer = _enet
	_connecting_since = Time.get_ticks_msec()
	var mark := _group_context()
	_set_status("connecting", "Пайвастшавӣ ба ҳуҷраи маҳаллӣ…")
	if not _group_live(mark):
		return ERR_BUSY
	_emit_group("joining")
	return OK if _group_live(mark) else ERR_BUSY

func group_discover(interface_ip: String) -> Error:
	if not _group_idle():
		return ERR_BUSY
	var error: Error = _discovery.start_scan(interface_ip.strip_edges(), Time.get_ticks_msec())
	discovery_changed.emit([], error == OK, "searching" if error == OK else "discovery_unavailable_manual_ip")
	return error

func group_leave() -> void:
	# UI group navigation cannot close an unrelated legacy phone LAN session.
	if _group_mode:
		leave()
	else:
		_discovery.cancel()
		discovery_changed.emit([], false, "search_closed")

func leave() -> void:
	if _closing_group:
		return
	if not _group_mode:
		super.leave()
		return
	_closing_group = true
	_discovery.close()
	_lobby.clear()
	_start_context.clear()
	_start_wait_since = 0
	_start_held = false
	_client_ack_sent = false
	_start_hook_running = false
	_expected_room = ""
	_room_port = 0
	_session_id = ""
	_lobby_owner = false
	super.leave()
	_group_mode = false
	_closing_group = false
	_emit_group("closed")

func _connection_failed() -> void:
	if _closing_group:
		return
	if _group_mode:
		_group_close_as_error("Мизбони маҳаллӣ ёфт нашуд.", "room_unavailable_recheck_lan_or_version")
	else:
		super._connection_failed()

func _server_disconnected() -> void:
	if _closing_group:
		return
	if _group_mode:
		_group_close_as_error("Пайвастшавӣ ба мизбон қатъ шуд.", "host_disconnected")
	else:
		super._server_disconnected()

func _peer_connected(id: int) -> void:
	if _closing_group:
		return
	if not _group_mode:
		super._peer_connected(id)
		return
	if not _lobby_owner or _enet == null:
		return
	var net_peer := _enet.get_peer(id)
	if net_peer == null:
		return
	var address := net_peer.get_remote_address().trim_prefix("::ffff:")
	if not _lobby.can_admit(id) or not is_lan_address(address) or _pending.has(id) \
		or peers.size() + _pending.size() >= MAX_PLAYERS:
		_enet.disconnect_peer(id)
		return
	net_peer.set_timeout(16, 2000, 8000)
	_pending[id] = Time.get_ticks_msec()

func _connected_to_server() -> void:
	if not _group_mode:
		super._connected_to_server()
		return
	_register.rpc_id(OWNER_ID, local_name, profile_id, POLICY.PROTOCOL)

@rpc("any_peer", "call_remote", "reliable", 0)
func _register(display_name: String, profile: String, protocol: int) -> void:
	if not _group_mode:
		super._register(display_name, profile, protocol)
		return
	if not _lobby_owner or _enet == null or _closing_group:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= OWNER_ID or not _pending.has(sender) or protocol != POLICY.PROTOCOL \
		or not POLICY.profile_valid(profile):
		if sender > OWNER_ID:
			_pending.erase(sender)
			_enet.disconnect_peer(sender)
		return
	for id in peers:
		if str(peers[id].get("profile", "")).nocasecmp_to(profile) == 0:
			_pending.erase(sender)
			_enet.disconnect_peer(sender)
			return
	var label := _safe_lobby_name(display_name)
	if not _lobby.admit(sender, label):
		_pending.erase(sender)
		_enet.disconnect_peer(sender)
		return
	_pending.erase(sender)
	peers[sender] = {"name": label, "profile": profile, "sharing_location": false}
	# Reliable channel 0: roster first, state second for each admitted peer.
	_group_publish("peer_joined")

func _group_publish(reason: String, send_roster: bool = true) -> bool:
	var mark := _group_context()
	if not _lobby_owner or not _group_live(mark):
		return false
	var snap: Dictionary = _lobby.snapshot()
	for id in peers:
		if int(id) == OWNER_ID:
			continue
		if send_roster:
			_receive_roster.rpc_id(int(id), peers)
		_group_snapshot_rpc.rpc_id(int(id), snap)
	if send_roster:
		peers_changed.emit()
		if not _group_live(mark):
			return false
	_emit_group(reason)
	return _group_live(mark)

@rpc("authority", "call_remote", "reliable", 0)
func _receive_roster(roster: Dictionary) -> void:
	if not _group_mode:
		super._receive_roster(roster)
		return
	if _lobby_owner or _closing_group or multiplayer.get_remote_sender_id() != OWNER_ID \
		or roster.size() < 2 or roster.size() > MAX_PLAYERS or not roster.has(OWNER_ID) \
		or not roster.has(multiplayer.get_unique_id()):
		return
	var profiles: Dictionary = {}
	for id in roster:
		var row = roster[id]
		if not id is int or not POLICY.id_valid(id) or not row is Dictionary or row.size() != 3 \
			or not row.get("name") is String or not POLICY.text_valid(row["name"]) \
			or not row.get("profile") is String or not POLICY.profile_valid(row["profile"]) \
			or not row.get("sharing_location") is bool or bool(row["sharing_location"]):
			return
		var profile: String = row["profile"].to_lower()
		if profiles.has(profile):
			return
		profiles[profile] = true
	peers = roster.duplicate(true)

@rpc("authority", "call_remote", "reliable", 0)
func _group_snapshot_rpc(snap: Dictionary) -> void:
	if not _group_mode or _lobby_owner or _closing_group or multiplayer.get_remote_sender_id() != OWNER_ID:
		return
	var local_id := multiplayer.get_unique_id()
	if not POLICY.valid_snapshot(snap, local_id):
		return
	if not _expected_room.is_empty() and snap["room_id"] != _expected_room:
		_group_close_as_error("Ин рӯйхат кӯҳна аст. Аз нав ҷустуҷӯ кунед ё IP нависед.", "stale_discovery_room")
		return
	if peers.size() != snap["peers"].size() or _start_held or not _start_context.is_empty():
		return
	for row in snap["peers"]:
		if not peers.has(row["peer_id"]) or str(peers[row["peer_id"]].get("name", "")) != row["name"]:
			return
	if not _lobby.accept_snapshot(OWNER_ID, snap, local_id, _expected_room):
		return
	_session_id = str(snap["room_id"])
	_last_manual_room = _session_id
	var mark := _group_context()
	if snap["phase"] == "started":
		_start_context = mark
		_start_wait_since = Time.get_ticks_msec()
		_emit_group("waiting_for_source_start_votes")
		if not _group_live(mark) or not POLICY.source_start_matches(_lobby.snapshot_current,
				str(snap["room_id"]), int(snap["epoch"]), int(snap["revision"])):
			return
		_client_ack_sent = _group_start_ack.rpc_id(OWNER_ID, str(snap["room_id"]),
			int(snap["epoch"]), int(snap["revision"])) == OK
		return
	_set_status("lobby_client", "Ҳуҷраи маҳаллӣ · интизори оғоз")
	if not _group_live(mark):
		return
	peers_changed.emit()
	if _group_live(mark):
		_emit_group("lobby_updated")

func group_set_ready(ready: bool) -> Error:
	if not _group_mode or _closing_group:
		return ERR_UNCONFIGURED
	if _lobby_owner:
		if not _lobby.ready(OWNER_ID, ready, _lobby.room_id, _lobby.epoch):
			return ERR_BUSY
		return OK if _group_publish("ready_changed", false) else ERR_BUSY
	var snap: Dictionary = _lobby.snapshot_current
	if snap.is_empty() or snap["phase"] != "lobby":
		return ERR_BUSY
	return _group_ready_rpc.rpc_id(OWNER_ID, ready, str(snap["room_id"]), int(snap["epoch"]))

@rpc("any_peer", "call_remote", "reliable", 0)
func _group_ready_rpc(value: bool, token: String, epoch: int) -> void:
	if not _group_mode or not _lobby_owner or _closing_group or token.length() != 16:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= OWNER_ID or not peers.has(sender) or not _allow(sender, "lobby_ready", 100):
		return
	var prior: int = _lobby.revision
	if _lobby.ready(sender, value, token, epoch) and prior != _lobby.revision:
		_group_publish("ready_changed", false)

func group_start() -> Error:
	if not _group_mode or not _lobby_owner or _closing_group:
		return ERR_UNAUTHORIZED
	if _start_hook_running:
		return ERR_BUSY
	if not _lobby.ready_to_start() or not _pending.is_empty():
		_emit_group("requires_two_to_four_and_all_ready")
		return ERR_BUSY
	if not before_lobby_play.is_valid():
		_emit_group("source_start_precheck_not_wired")
		return ERR_UNCONFIGURED
	var mark := _group_context()
	var snap: Dictionary = _lobby.snapshot()
	_start_hook_running = true
	var reply: Variant = before_lobby_play.call(snap.duplicate(true))
	if _same_group_transport(mark):
		_start_hook_running = false
	if not _group_live(mark):
		return ERR_BUSY
	if not (reply is String and reply.is_empty()):
		_emit_group("source_start_deferred")
		return ERR_BUSY
	if not _pending.is_empty() or not _lobby.start(OWNER_ID, str(snap["room_id"]), int(snap["epoch"]), int(snap["revision"])):
		_emit_group("party_changed_during_start")
		return ERR_BUSY
	# This freezes the consent vote, never starts stock gameplay or transmits world data.
	_start_context = mark
	_start_wait_since = Time.get_ticks_msec()
	_discovery.stop_advertising()
	var prepared: Dictionary = _lobby.snapshot()
	_emit_group("waiting_for_source_start_votes")
	# A synchronous observer may leave before any prepare packet exists.
	if not _group_live(mark) or not POLICY.source_start_matches(_lobby.snapshot(), str(prepared["room_id"]),
			int(prepared["epoch"]), int(prepared["revision"])):
		return ERR_BUSY
	for id in _lobby.members:
		if int(id) != OWNER_ID and _group_snapshot_rpc.rpc_id(int(id), prepared) != OK:
			_group_close_as_error("Дархости тасдиқи ҳуҷра нарасид.", "source_start_prepare_failed")
			return ERR_CANT_CONNECT
	return OK

@rpc("any_peer", "call_remote", "reliable", 0)
func _group_start_ack(token: String, epoch: int, revision: int) -> void:
	if not _lobby_owner or _start_held or not _group_live(_start_context):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peers.has(sender) or not _lobby.ack_start(sender, token, epoch, revision) or not _lobby.all_start_acked():
		return
	var mark := _start_context
	_start_held = true
	_emit_group("source_start_validated_gameplay_held")
	if not _group_live(mark) or not _lobby.all_start_acked() \
		or not POLICY.source_start_matches(_lobby.snapshot(), token, epoch, revision):
		if _same_group_transport(mark):
			_start_held = false
		return
	for id in _lobby.members:
		if int(id) != OWNER_ID and _group_start_commit.rpc_id(int(id), token, epoch, revision) != OK:
			_group_close_as_error("Тасдиқи ҳуҷра қатъ шуд.", "source_start_receipt_failed")
			return
	if _group_live(mark):
		lobby_start_held.emit(lobby_view("source_start_validated_gameplay_held"))

@rpc("authority", "call_remote", "reliable", 0)
func _group_start_commit(token: String, epoch: int, revision: int) -> void:
	if _lobby_owner or not _client_ack_sent or _start_held or not _group_live(_start_context) \
		or multiplayer.get_remote_sender_id() != OWNER_ID \
		or not POLICY.source_start_matches(_lobby.snapshot_current, token, epoch, revision):
		return
	var mark := _start_context
	_start_held = true
	_emit_group("source_start_validated_gameplay_held")
	if _group_live(mark):
		lobby_start_held.emit(lobby_view("source_start_validated_gameplay_held"))
	elif _same_group_transport(mark):
		_start_held = false

func _peer_disconnected(id: int) -> void:
	if _closing_group:
		return
	if not _group_mode:
		super._peer_disconnected(id)
		return
	if not _lobby_owner:
		return
	if _lobby.phase == "started" and _lobby.members.has(id):
		_group_close_as_error("Ҳайати тасдиқшуда дигар шуд. Ҳуҷраро аз нав кушоед.", "source_start_party_lost")
		return
	var old_member: bool = _lobby.remove(id)
	_pending.erase(id)
	peers.erase(id)
	for key in _rate.keys():
		if str(key).begins_with(str(id) + ":"):
			_rate.erase(key)
	if old_member:
		_group_publish("peer_left")

func _process(delta: float) -> void:
	super._process(delta)
	var now := Time.get_ticks_msec()
	if _group_mode and not _start_context.is_empty() and not _start_held and now - _start_wait_since > START_VOTE_TIMEOUT_MS:
		_group_close_as_error("Тасдиқи ҳамаи бозигарон нарасид.", "source_start_vote_timeout")
		return
	if _group_mode and _lobby_owner and _lobby.phase == "lobby":
		for id in _pending.keys():
			if now - int(_pending[id]) > REGISTER_TIMEOUT_MS:
				_pending.erase(id)
				if _enet != null:
					_enet.disconnect_peer(int(id))
		_discovery.advertise(now, _lobby.room_id, _room_port, peers.size())
	if _discovery.tick_scan(now):
		var open: bool = _discovery.scan_open()
		discovery_changed.emit(_discovery.listing(), open, "searching" if open else "use_manual_ip_if_missing")


func _game_data_allowed() -> bool:
	return not _group_mode and not _closing_group

func _transmit_world(target: int = 0, initial: bool = false) -> void:
	if _game_data_allowed():
		super._transmit_world(target, initial)

func _accept_player(id: int, value: Dictionary) -> void:
	if _game_data_allowed():
		super._accept_player(id, value)

func _accept_world(payload: PackedByteArray, sequence: int) -> void:
	if _game_data_allowed():
		super._accept_world(payload, sequence)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _receive_player(id: int, value: Dictionary) -> void:
	if _game_data_allowed():
		super._receive_player(id, value)

@rpc("authority", "call_remote", "reliable", 0)
func _receive_seats(value: Dictionary) -> void:
	if _game_data_allowed():
		super._receive_seats(value)

@rpc("authority", "call_remote", "reliable", 0)
func _receive_seat_result(id: int, seat: int, accepted: bool, reason: String) -> void:
	if _game_data_allowed():
		super._receive_seat_result(id, seat, accepted, reason)

@rpc("authority", "call_remote", "reliable", 2)
func _receive_chat(message: Dictionary) -> void:
	if _game_data_allowed():
		super._receive_chat(message)

@rpc("authority", "call_remote", "reliable", 2)
func _receive_call(status: String, other: int) -> void:
	if _game_data_allowed():
		super._receive_call(status, other)

@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _receive_voice(sender: int, pcm: PackedByteArray, sequence: int) -> void:
	if _game_data_allowed():
		super._receive_voice(sender, pcm, sequence)
