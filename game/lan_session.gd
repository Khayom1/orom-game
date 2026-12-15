extends Node
## Local-only ENet transport. Nothing connects until Host or Join is selected.
## The host owns shared state and seat claims; object deserialization is disabled.
## Voice is mono PCM on a separate unreliable channel, only during accepted calls.

signal status_changed(state: String, detail: String)
signal peers_changed()
signal peer_state_changed(peer_id: int, state: Dictionary)
signal peer_left(peer_id: int)
signal world_state_received(state: Dictionary)
signal chat_received(message: Dictionary)
signal location_received(peer_id: int, location: Vector3)
signal call_changed(state: String, peer_id: int)
signal microphone_changed(enabled: bool, detail: String)
signal seats_changed(seats: Dictionary)
signal seat_result(peer_id: int, seat: int, accepted: bool, reason: String)
signal vehicle_control_received(peer_id: int, throttle: float, steering: float, brake: float)
signal voice_packet_received(peer_id: int, pcm: PackedByteArray)

const Rural=preload("res://game/rural_layout.gd")
const PROTOCOL_VERSION := 9
const DEFAULT_PORT := 24565
const MAX_PLAYERS := 4
const MAX_VEHICLES := 4
const SEATS_PER_VEHICLE := 4
const TRANSPORT_CHANNELS := 5
const MAX_TEXT := 500
const MAX_HISTORY := 400
const MAX_WORLD_BYTES := 48000
const WORLD_DATAGRAM_BYTES := 1100 # Leave room for RPC and ENet headers below MTU.
const STATE_INTERVAL_MS := 90
const VOICE_RATE := 11025
const VOICE_FRAMES := 220
const VOICE_PACKET_BYTES := VOICE_FRAMES * 2
const MIC_PERMISSION := "android.permission.RECORD_AUDIO"

var state := "offline"
var detail := "Танҳо бозӣ"
var local_name := "Меҳмон"
var profile_id := ""
var sharing_location := false
var peers: Dictionary = {}
var player_states: Dictionary = {}
var world_state: Dictionary = {}
var seat_owners: Dictionary = {}
var call_state := "idle"
var call_peer := 0
var voice_available := false
var microphone_enabled := false
var microphone_detail := "Микрофон хомӯш"
var storage_path := "user://OROM-lan.json"
var before_session_start := Callable()
var before_vehicle_action := Callable()
var chat_history: Array[Dictionary] = []
var call_history: Array[Dictionary] = []
var metrics := {"sent_states": 0, "received_states": 0, "received_worlds": 0,
	"sent_voice_packets": 0, "received_voice_packets": 0, "rejected_packets": 0,
	"world_raw_bytes": 0, "world_wire_bytes": 0, "sent_worlds": 0, "reliable_worlds": 0, "rejected_controls": 0}

var _enet: ENetMultiplayerPeer
var _contacts: Dictionary = {}
var _pending: Dictionary = {}
var _calls: Dictionary = {}
var _rate: Dictionary = {}
var _last_player_send := -1000
var _last_world_send := -1000
var _last_control_send := -1000
var _sequence := 0
var _world_sequence := 0
var _world_wire := PackedByteArray()
var _received_world_sequence := -1
var _message_sequence := 0
var _session_id := ""
var _last_address := ""
var _last_port := DEFAULT_PORT
var _connecting_since := 0
var _vehicle_seats: Array[Vector3] = []
var _vehicle_speed := 0.0
var _vehicle_speeds: Array[float] = []
var _vehicle_access: Array[bool] = []
var _vehicle_reserved: Array[bool] = []
var _microphone_requested := false
var _microphone_permission_pending := false
var _application_paused := false
var _application_focused := true
var _mic_player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _voice_player: AudioStreamPlayer
var _voice_playback: AudioStreamGeneratorPlayback
var _voice_pending := PackedVector2Array()
var _voice_bus := -1
var _last_voice_sequence: Dictionary = {}
var _voice_buckets: Dictionary = {}
var _voice_sequence := 0
var _store_due := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_storage()
	voice_available = AudioServer.get_driver_name() != "Dummy"
	multiplayer.allow_object_decoding = false
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.connected_to_server.connect(_connected_to_server)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_server_disconnected)
	get_tree().on_request_permissions_result.connect(_permission_result)

func _exit_tree() -> void:
	_stop_audio()
	if _enet != null:
		_enet.close()
	if _store_due:
		_save_storage()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_application_paused = true
		_stop_microphone()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_application_focused = false
		_stop_microphone()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_application_paused = false
		_resume_microphone()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_application_focused = true
		_resume_microphone()

func _capture_foreground() -> bool:
	return not _application_paused and _application_focused

func _resume_microphone() -> void:
	# A system permission dialog may pause the activity. Preserve only the
	# explicit ongoing-call intent; native input stays closed until foreground,
	# accepted call and an actual grant all hold again. Hangup/mute revoke intent.
	if _microphone_requested and call_state == "active" and _capture_foreground():
		# Application notifications propagate with the parent's child list locked.
		# Defer the whole create-and-play operation, then recheck every condition in
		# _start_microphone: a queued resume must not outlive mute/hangup/background.
		_start_microphone.call_deferred()

func is_connected_session() -> bool:
	return state == "hosting" or state == "connected"

func is_host() -> bool:
	return state == "hosting"

func local_peer_id() -> int:
	return multiplayer.get_unique_id() if is_connected_session() else 0

static func is_lan_address(address: String) -> bool:
	# Only literal private/link-local/loopback IPv4 addresses: no DNS or public IPs.
	var parts := address.strip_edges().split(".")
	if parts.size() != 4:
		return false
	var values: Array[int] = []
	for part in parts:
		if not part.is_valid_int() or part.length() > 3:
			return false
		var value := int(part)
		if value < 0 or value > 255 or str(value) != part:
			return false
		values.append(value)
	return values[0] == 10 or values[0] == 127 \
		or (values[0] == 192 and values[1] == 168) \
		or (values[0] == 172 and values[1] >= 16 and values[1] <= 31) \
		or (values[0] == 169 and values[1] == 254)

func local_addresses() -> PackedStringArray:
	var result := PackedStringArray()
	for address in IP.get_local_addresses():
		if is_lan_address(address) and not address.begins_with("127."):
			result.append(address)
	return result

func host(display_name: String = "Меҳмон", port: int = DEFAULT_PORT) -> Error:
	if port < 1024 or port > 65535:
		return ERR_INVALID_PARAMETER
	if not _session_start_allowed():
		return ERR_BUSY
	leave()
	local_name = _clean_name(display_name)
	_enet = ENetMultiplayerPeer.new()
	var error := _enet.create_server(port, MAX_PLAYERS - 1, TRANSPORT_CHANNELS)
	if error != OK:
		_enet = null
		_set_status("error", "Ин порт банд аст; рақами дигарро интихоб кунед.")
		return error
	multiplayer.multiplayer_peer = _enet
	_session_id = Crypto.new().generate_random_bytes(8).hex_encode()
	peers[1] = {"name": local_name, "profile": profile_id, "sharing_location": false}
	_last_port = port
	_set_status("hosting", "Мизбон · Wi-Fi / Hotspot · %d" % port)
	peers_changed.emit()
	return OK

func join(address: String, display_name: String = "Меҳмон", port: int = DEFAULT_PORT) -> Error:
	address = address.strip_edges()
	if not is_lan_address(address) or port < 1024 or port > 65535:
		# Invalid input must not silently abandon authority while a socket is live.
		_set_status(state if is_connected_session() else "error", "IP-и маҳаллии мизбонро ворид кунед: масалан 192.168.1.10")
		return ERR_INVALID_PARAMETER
	if not _session_start_allowed():
		return ERR_BUSY
	leave()
	local_name = _clean_name(display_name)
	_enet = ENetMultiplayerPeer.new()
	var error := _enet.create_client(address, port, TRANSPORT_CHANNELS)
	if error != OK:
		_enet = null
		_set_status("error", "Пайвастшавӣ оғоз нашуд.")
		return error
	multiplayer.multiplayer_peer = _enet
	_last_address = address
	_last_port = port
	_connecting_since = Time.get_ticks_msec()
	_set_status("connecting", "Пайвастшавӣ ба %s…" % address)
	return OK

func reconnect() -> Error:
	return join(_last_address, local_name, _last_port) if not _last_address.is_empty() else ERR_UNCONFIGURED

func _session_start_allowed() -> bool:
	if not before_session_start.is_valid():
		return true
	var reason: Variant = before_session_start.call()
	if reason is String and reason.is_empty():
		return true
	_set_status(state, str(reason) if reason is String else "Аввал амали ҷориро анҷом диҳед.")
	return false

func leave() -> void:
	_stop_audio()
	_microphone_requested = false
	_microphone_permission_pending = false
	if _enet != null:
		_enet.close()
	_enet = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for id in peers:
		peer_left.emit(int(id))
	peers.clear()
	player_states.clear()
	world_state.clear()
	_pending.clear()
	_calls.clear()
	_rate.clear()
	_last_voice_sequence.clear()
	_voice_buckets.clear()
	seat_owners.clear()
	sharing_location = false
	call_state = "idle"
	call_peer = 0
	_sequence = 0
	_received_world_sequence = -1
	_world_wire.clear()
	_last_player_send = -1000
	_last_world_send = -1000
	_vehicle_seats.clear()
	_vehicle_speeds.clear()
	_vehicle_access.clear()
	_vehicle_reserved.clear()
	_set_status("offline", "Танҳо бозӣ")
	seats_changed.emit({})
	peers_changed.emit()
	call_changed.emit("idle", 0)

func _set_status(value: String, text: String) -> void:
	state = value
	detail = text
	status_changed.emit(state, detail)

func _peer_connected(id: int) -> void:
	if is_host():
		var peer := _enet.get_peer(id)
		var address := peer.get_remote_address()
		if address.begins_with("::ffff:"):
			address = address.trim_prefix("::ffff:")
		if not is_lan_address(address):
			_enet.disconnect_peer(id)
			return
		peer.set_timeout(16, 2000, 8000)
		_pending[id] = Time.get_ticks_msec()

func _connected_to_server() -> void:
	_register.rpc_id(1, local_name, profile_id, PROTOCOL_VERSION)

func _connection_failed() -> void:
	leave()
	_set_status("error", "Мизбон ёфт нашуд. Ба ҳамон Wi-Fi / Hotspot пайваст шавед.")

func _server_disconnected() -> void:
	leave()
	_set_status("error", "Пайваст қатъ шуд. Бозии танҳо дастрас аст; метавонед аз нав пайваст шавед.")

func _peer_disconnected(id: int) -> void:
	_pending.erase(id)
	peers.erase(id)
	if is_host():
		_finish_call(id, "ended")
		_release_seat_host(id)
	player_states.erase(id)
	_last_voice_sequence.erase(id)
	_voice_buckets.erase(id)
	for key in _rate.keys():
		if str(key).begins_with(str(id) + ":"):
			_rate.erase(key)
	peer_left.emit(id)
	if is_host():
		_sync_roster()
	else:
		peers_changed.emit()

@rpc("any_peer", "call_remote", "reliable", 0)
func _register(display_name: String, profile: String, protocol: int) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _pending.has(sender) or protocol != PROTOCOL_VERSION or profile.length() != 32:
		_enet.disconnect_peer(sender)
		return
	if not profile.is_valid_hex_number(false):
		_enet.disconnect_peer(sender)
		return
	for id in peers:
		if peers[id].get("profile", "") == profile:
			_enet.disconnect_peer(sender)
			return
	_pending.erase(sender)
	peers[sender] = {"name": _clean_name(display_name), "profile": profile, "sharing_location": false}
	_sync_roster()
	for id in player_states:
		_receive_player.rpc_id(sender, int(id), player_states[id])
	if not world_state.is_empty():
		_transmit_world(sender, true)
	_receive_seats.rpc_id(sender, seat_owners)

func _sync_roster() -> void:
	if peers.size() > 1:
		_receive_roster.rpc(peers)
	_update_contacts()
	peers_changed.emit()

@rpc("authority", "call_remote", "reliable", 0)
func _receive_roster(roster: Dictionary) -> void:
	if roster.size() > MAX_PLAYERS or not roster.has(multiplayer.get_unique_id()):
		return
	var old := peers.keys()
	peers = roster.duplicate(true)
	for id in old:
		if not peers.has(id):
			player_states.erase(id)
			peer_left.emit(int(id))
	sharing_location = bool(peers[multiplayer.get_unique_id()].get("sharing_location", false))
	_update_contacts()
	_set_status("connected", "Пайваст · %d бозигар" % peers.size())
	peers_changed.emit()

func _update_contacts() -> void:
	for id in peers:
		var contact: Dictionary = peers[id]
		if contact.get("profile", "") != profile_id:
			_contacts[str(contact.get("profile", ""))] = str(contact.get("name", "Меҳмон"))
	while _contacts.size() > 100:
		_contacts.erase(_contacts.keys()[0])
	_store_due = true

func list_contacts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var online_profiles: Array[String] = []
	for id in peers:
		if int(id) == local_peer_id():
			continue
		var contact: Dictionary = peers[id]
		var row := {"peer_id": int(id), "name": str(contact.get("name", "Меҳмон")), "online": true,
			"sharing_location": bool(contact.get("sharing_location", false)), "profile": str(contact.get("profile", ""))}
		online_profiles.append(row.profile)
		if row.sharing_location and player_states.has(id):
			row["location"] = player_states[id].get("position", Vector3.ZERO)
		result.append(row)
	for profile in _contacts:
		if not online_profiles.has(str(profile)):
			result.append({"peer_id": _offline_id(str(profile)), "profile": str(profile),
				"name": str(_contacts[profile]), "online": false, "sharing_location": false})
	return result

func _profile_for(id: int) -> String:
	if peers.has(id):
		return str(peers[id].get("profile", ""))
	for profile in _contacts:
		if _offline_id(str(profile)) == id:
			return str(profile)
	return ""

func _offline_id(profile: String) -> int:
	return -int(profile.hash() % 2000000000) - 1

func publish_player_state(value: Dictionary) -> void:
	if not is_connected_session():
		return
	var now := Time.get_ticks_msec()
	if now - _last_player_send < STATE_INTERVAL_MS:
		return
	var safe := _player_data(value)
	if safe.is_empty():
		return
	_last_player_send = now
	_sequence += 1
	safe["sequence"] = _sequence
	if is_host():
		_accept_player(1, safe)
	else:
		_submit_player.rpc_id(1, safe)
	metrics.sent_states += 1

static func _player_data(value: Dictionary) -> Dictionary:
	if not value.get("position") is Vector3 or not value.get("velocity", Vector3.ZERO) is Vector3:
		return {}
	var point: Vector3 = value.position
	var velocity: Vector3 = value.get("velocity", Vector3.ZERO)
	var yaw := float(value.get("yaw", 0.0))
	if not point.is_finite() or not velocity.is_finite() or not is_finite(yaw):
		return {}
	if not Rural.contains_position(point,4.0):
		return {}
	var pose := str(value.get("pose", "idle"))
	if not pose in ["idle", "walk", "run", "sit", "swim", "jump", "phone", "drive"]:
		pose = "idle"
	return {"position": point, "velocity": velocity.limit_length(80.0), "yaw": wrapf(yaw, -PI, PI),
		"pose": pose, "sequence": int(value.get("sequence", 0))}

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _submit_player(value: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not is_host() or not peers.has(sender) or not _allow(sender, "state", 30):
		return
	_accept_player(sender, value)

func _accept_player(id: int, value: Dictionary) -> void:
	var safe := _player_data(value)
	if safe.is_empty():
		metrics.rejected_packets += 1
		return
	var previous: Dictionary = player_states.get(id, {})
	if not previous.is_empty() and int(safe.sequence) <= int(previous.get("sequence", -1)):
		return
	safe["host_tick"] = Time.get_ticks_msec()
	player_states[id] = safe
	if peers.size() > 1:
		_receive_player.rpc(id, safe)
	if id != local_peer_id():
		peer_state_changed.emit(id, safe)
	metrics.received_states += 1

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _receive_player(id: int, value: Dictionary) -> void:
	if not peers.has(id):
		return
	var safe := _player_data(value)
	if safe.is_empty():
		return
	var previous: Dictionary = player_states.get(id, {})
	if int(safe.sequence) <= int(previous.get("sequence", -1)):
		return
	player_states[id] = safe
	if id != local_peer_id():
		peer_state_changed.emit(id, safe)
	metrics.received_states += 1

static func encode_world(value: Dictionary) -> PackedByteArray:
	# Variant bytes preserve native Vector3 without enabling object construction.
	var raw := var_to_bytes(value)
	if raw.size() > MAX_WORLD_BYTES:
		return PackedByteArray()
	var compressed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var payload := PackedByteArray()
	payload.resize(4)
	payload.encode_u32(0, raw.size())
	payload.append_array(compressed)
	return payload

static func decode_world(payload: PackedByteArray) -> Dictionary:
	if payload.size() < 8 or payload.size() > MAX_WORLD_BYTES + 256:
		return {}
	var expected := payload.decode_u32(0)
	if expected < 8 or expected > MAX_WORLD_BYTES:
		return {}
	var raw := payload.slice(4).decompress(expected, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != expected or not raw.has_encoded_var(0, false):
		return {}
	var value: Variant = raw.decode_var(0, false)
	return value if value is Dictionary else {}

func publish_world_state(value: Dictionary) -> void:
	if not is_host() or Time.get_ticks_msec() - _last_world_send < STATE_INTERVAL_MS:
		return
	var payload := encode_world(value)
	if payload.is_empty():
		metrics.rejected_packets += 1
		return
	_last_world_send = Time.get_ticks_msec()
	_world_sequence += 1
	_world_wire = payload
	world_state = value.duplicate(true)
	metrics.world_raw_bytes = payload.decode_u32(0)
	metrics.world_wire_bytes = payload.size()
	if peers.size() > 1:
		_transmit_world()

func _transmit_world(target: int = 0, initial: bool = false) -> void:
	if _world_wire.is_empty():
		return
	# Current six-resident/car world fits one compressed datagram. A future large
	# snapshot uses ENet's reliable fragmentation, never oversized unreliable UDP.
	# Joining also gets a reliable baseline before ordinary pose snapshots arrive.
	if initial or _world_wire.size() > WORLD_DATAGRAM_BYTES:
		if target > 0: _receive_world_reliable.rpc_id(target, _world_wire, _world_sequence)
		else: _receive_world_reliable.rpc(_world_wire, _world_sequence)
		metrics.reliable_worlds += 1
	else:
		if target > 0: _receive_world.rpc_id(target, _world_wire, _world_sequence)
		else: _receive_world.rpc(_world_wire, _world_sequence)
	metrics.sent_worlds += 1

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _receive_world(payload: PackedByteArray, sequence: int) -> void:
	_accept_world(payload, sequence)

@rpc("authority", "call_remote", "reliable", 2)
func _receive_world_reliable(payload: PackedByteArray, sequence: int) -> void:
	_accept_world(payload, sequence)

func _accept_world(payload: PackedByteArray, sequence: int) -> void:
	if sequence <= _received_world_sequence:
		return
	var value := decode_world(payload)
	if value.is_empty():
		metrics.rejected_packets += 1
		return
	_received_world_sequence = sequence
	world_state = value
	metrics.world_raw_bytes = payload.decode_u32(0)
	metrics.world_wire_bytes = payload.size()
	metrics.received_worlds += 1
	world_state_received.emit(value)

func set_location_sharing(enabled: bool) -> void:
	# Live phone map visibility is off for every new session, regardless of history.
	if not is_connected_session():
		sharing_location = false
		return
	if is_host():
		_apply_sharing(1, enabled)
	else:
		_request_sharing.rpc_id(1, enabled)

@rpc("any_peer", "call_remote", "reliable", 0)
func _request_sharing(enabled: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host() and peers.has(sender) and _allow(sender, "sharing", 200):
		_apply_sharing(sender, enabled)

func _apply_sharing(id: int, enabled: bool) -> void:
	peers[id]["sharing_location"] = enabled
	if id == local_peer_id():
		sharing_location = enabled
	_sync_roster()

func share_location(target: int) -> Error:
	if not is_connected_session() or not peers.has(target) or target == local_peer_id():
		return ERR_UNAVAILABLE
	if not player_states.has(local_peer_id()):
		return ERR_UNCONFIGURED
	if is_host():
		_deliver_message(1, target, "Ҷойгиршавии ман", "location")
	else:
		_send_chat.rpc_id(1, target, "Ҷойгиршавии ман", "location")
	return OK

func send_message(target: int, text: String) -> Error:
	if not is_connected_session() or not peers.has(target) or target == local_peer_id():
		return ERR_UNAVAILABLE
	text = text.strip_edges()
	if text.is_empty() or text.length() > MAX_TEXT:
		return ERR_INVALID_PARAMETER
	if is_host():
		_deliver_message(1, target, text, "text")
	else:
		_send_chat.rpc_id(1, target, text, "text")
	return OK

@rpc("any_peer", "call_remote", "reliable", 2)
func _send_chat(target: int, text: String, kind: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not is_host() or not peers.has(sender) or not peers.has(target) or sender == target:
		return
	if not _allow(sender, "message", 180) or text.length() > MAX_TEXT or text.strip_edges().is_empty():
		return
	if kind not in ["text", "location"]:
		return
	_deliver_message(sender, target, text, kind)

func _deliver_message(sender: int, target: int, text: String, kind: String) -> void:
	_message_sequence += 1
	var message := {"id": _session_id + "-" + str(_message_sequence), "from": sender, "to": target,
		"from_profile": _profile_for(sender), "to_profile": _profile_for(target),
		"sender_name": str(peers[sender].name), "text": text, "kind": kind,
		"timestamp": int(Time.get_unix_time_from_system())}
	if kind == "location":
		if not player_states.has(sender):
			return
		var point: Vector3 = player_states[sender].position
		message["location"] = [point.x, point.y, point.z]
	for id in [sender, target]:
		if id == 1:
			_record_message(message)
		else:
			_receive_chat.rpc_id(id, message)

@rpc("authority", "call_remote", "reliable", 2)
func _receive_chat(message: Dictionary) -> void:
	_record_message(message)

func _record_message(message: Dictionary) -> void:
	if not str(message.get("text", "")).length() <= MAX_TEXT:
		return
	for old in chat_history:
		if old.get("id", "") == message.get("id", ""):
			return
	chat_history.append(message.duplicate(true))
	while chat_history.size() > MAX_HISTORY:
		chat_history.pop_front()
	_save_storage()
	chat_received.emit(_display_message(message))
	if message.get("kind", "") == "location" and int(message.get("from", 0)) != local_peer_id():
		var point: Variant = _display_message(message).get("location")
		if point is Vector3:
			location_received.emit(int(message.from), point)

func conversation(id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var profile := _profile_for(id)
	if profile.is_empty():
		return result
	for message in chat_history:
		if message.get("from_profile", "") == profile or message.get("to_profile", "") == profile:
			result.append(_display_message(message))
	return result

func _display_message(message: Dictionary) -> Dictionary:
	var result := message.duplicate(true)
	var point: Variant = result.get("location")
	if point is Array and point.size() == 3:
		result["location"] = Vector3(float(point[0]), float(point[1]), float(point[2]))
	result["outgoing"] = result.get("from_profile", "") == profile_id
	return result

func configure_vehicle_access(positions: Array, speed: float) -> void:
	configure_fleet_access([{"positions":positions,"speed":speed,"available":true}])

func configure_fleet_access(vehicles: Array) -> void:
	if not is_host() or vehicles.is_empty() or vehicles.size()>MAX_VEHICLES: return
	var positions: Array[Vector3]=[]
	var speeds: Array[float]=[]
	var access: Array[bool]=[]
	var reserved: Array[bool]=[]
	for value in vehicles:
		if not value is Dictionary: return
		var points: Variant=value.get("positions")
		var speed: Variant=value.get("speed")
		if not points is Array or points.size()!=SEATS_PER_VEHICLE or not (speed is float or speed is int): return
		if not is_finite(float(speed)): return
		for point in points:
			if not point is Vector3 or not point.is_finite(): return
			positions.append(point)
		speeds.append(absf(float(speed)))
		access.append(value.get("available",false)==true)
		var seats:Variant=value.get("reserved",[false,false,false,false])
		if not seats is Array or seats.size()!=SEATS_PER_VEHICLE:return
		for occupied in seats:
			if not occupied is bool:return
			reserved.append(occupied)
	# Replace atomically only after every car has a finite, complete safety row.
	_vehicle_seats=positions
	_vehicle_speeds=speeds
	_vehicle_access=access
	_vehicle_reserved=reserved
	_vehicle_speed=speeds[0] # Legacy single-car diagnostics.

func peer_seat(id: int) -> int:
	for index in seat_owners:
		if int(seat_owners[index])==id: return int(index)
	return -1

func driver_vehicle(id: int) -> int:
	var index:=peer_seat(id)
	return int(index/SEATS_PER_VEHICLE) if index>=0 and index%SEATS_PER_VEHICLE==0 else -1

func _seat_vehicle_speed(index: int) -> float:
	var vehicle_index:=int(index/SEATS_PER_VEHICLE)
	return _vehicle_speeds[vehicle_index] if index>=0 and vehicle_index<_vehicle_speeds.size() else INF

func request_seat(seat: int) -> Error:
	if not is_connected_session() or seat < 0 or seat >= MAX_VEHICLES*SEATS_PER_VEHICLE:
		return ERR_INVALID_PARAMETER
	if is_host():
		_claim_seat(1, seat)
	else:
		_request_seat.rpc_id(1, seat)
	return OK

@rpc("any_peer", "call_remote", "reliable", 0)
func _request_seat(seat: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host() and peers.has(sender) and _allow(sender, "seat", 200):
		_claim_seat(sender, seat)

func _claim_seat(id: int, seat: int) -> void:
	if before_vehicle_action.is_valid(): before_vehicle_action.call()
	var reason := ""
	if seat < 0 or seat >= _vehicle_seats.size():
		reason = "Мошин дастрас нест"
	elif not _vehicle_access[int(seat/SEATS_PER_VEHICLE)]:
		reason = "Аввал аз соҳиби мошин иҷозат пурсед"
	elif _vehicle_reserved[seat] or seat_owners.has(seat) or seat_owners.values().has(id):
		reason = "Курсӣ банд аст"
	elif _seat_vehicle_speed(seat) > 1.2:
		reason = "Аввал мошинро боздоред"
	elif not player_states.has(id) or player_states[id].position.distance_to(_vehicle_seats[seat]) > 3.5:
		reason = "Ба дар наздиктар биёед"
	if reason.is_empty():
		seat_owners[seat] = id
		_sync_seats()
	if id == 1:
		seat_result.emit(id, seat, reason.is_empty(), reason)
	else:
		_receive_seat_result.rpc_id(id, id, seat, reason.is_empty(), reason)
	# Host bridge must also know which remote actor is boarding.
	if id != 1:
		seat_result.emit(id, seat, reason.is_empty(), reason)

@rpc("authority", "call_remote", "reliable", 0)
func _receive_seat_result(id: int, seat: int, accepted: bool, reason: String) -> void:
	seat_result.emit(id, seat, accepted, reason)

func release_seat() -> void:
	if is_host():
		_release_seat_host(1, false)
	elif state == "connected":
		_release_seat.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable", 0)
func _release_seat() -> void:
	if is_host():
		_release_seat_host(multiplayer.get_remote_sender_id(), false)

func _release_seat_host(id: int, forced: bool = true) -> void:
	if not forced and before_vehicle_action.is_valid(): before_vehicle_action.call()
	var owned_seat:=peer_seat(id)
	if not forced and owned_seat>=0 and _seat_vehicle_speed(owned_seat) > 1.2:
		if id == 1:
			seat_result.emit(id, -1, false, "Аввал мошинро боздоред")
		elif peers.has(id):
			_receive_seat_result.rpc_id(id, id, -1, false, "Аввал мошинро боздоред")
		return
	for seat in seat_owners.keys():
		if int(seat_owners[seat]) == id:
			seat_owners.erase(seat)
	_sync_seats()
	if not forced:
		if id == 1:
			seat_result.emit(id, -1, true, "")
		elif peers.has(id):
			_receive_seat_result.rpc_id(id, id, -1, true, "")
			seat_result.emit(id, -1, true, "")

func _sync_seats() -> void:
	seats_changed.emit(seat_owners.duplicate())
	if is_host() and peers.size() > 1:
		_receive_seats.rpc(seat_owners)

@rpc("authority", "call_remote", "reliable", 0)
func _receive_seats(value: Dictionary) -> void:
	if value.size()>MAX_PLAYERS: return
	var unique: Array[int]=[]
	for index in value:
		if not index is int or index<0 or index>=MAX_VEHICLES*SEATS_PER_VEHICLE: return
		var id: Variant=value[index]
		if not id is int or id<=0 or id in unique: return
		unique.append(id)
	seat_owners = value.duplicate()
	seats_changed.emit(seat_owners.duplicate())

func send_vehicle_controls(throttle: float, steering: float, brake: float) -> void:
	if not is_connected_session() or driver_vehicle(local_peer_id())<0:
		return
	if Time.get_ticks_msec() - _last_control_send < 45:
		return
	_last_control_send = Time.get_ticks_msec()
	if is_host():
		_accept_controls(1, throttle, steering, brake)
	else:
		_drive.rpc_id(1, throttle, steering, brake)

# Homogeneous control datagrams have their own channel: large pose packets
# must not supersede a smaller steering command in unreliable-ordered delivery.
@rpc("any_peer", "call_remote", "unreliable_ordered", 4)
func _drive(throttle: float, steering: float, brake: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host() and peers.has(sender) and _allow(sender, "drive", 25):
		_accept_controls(sender, throttle, steering, brake)

func _accept_controls(id: int, throttle: float, steering: float, brake: float) -> void:
	if driver_vehicle(id)<0 or not is_finite(throttle) or not is_finite(steering) or not is_finite(brake):
		metrics.rejected_controls += 1
		return
	vehicle_control_received.emit(id, clampf(throttle, -1, 1), clampf(steering, -1, 1), clampf(brake, 0, 1))

func request_call(target: int) -> Error:
	if not is_connected_session() or not peers.has(target) or target == local_peer_id():
		return ERR_UNAVAILABLE
	if call_state in ["incoming", "outgoing", "active"]:
		return ERR_BUSY
	if not is_host():
		# The caller's explicit action can request mic permission immediately;
		# actual capture still waits for the host's accepted/active call state.
		_update_call("outgoing", target)
	_call_command(target, "request")
	return OK

func accept_call() -> void:
	if call_state == "incoming":
		_call_command(call_peer, "accept")

func reject_call() -> void:
	if call_state == "incoming":
		_call_command(call_peer, "reject")

func end_call() -> void:
	if call_state in ["incoming", "outgoing", "active"]:
		_call_command(call_peer, "end")
	_stop_audio()
	_microphone_requested = false
	_microphone_permission_pending = false

func _call_command(target: int, action: String) -> void:
	if is_host():
		_process_call(1, target, action)
	elif state == "connected":
		_call_request.rpc_id(1, target, action)

@rpc("any_peer", "call_remote", "reliable", 2)
func _call_request(target: int, action: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if action not in ["request", "accept", "reject", "end"]:
		return
	# An immediate Hangup/Reject is a legitimate cancellation, not request spam.
	# Rate-limiting it against Request used to leave a fast accepted call open.
	if is_host() and peers.has(sender) and (action in ["end", "reject"] or _allow(sender, "call:" + action, 90)):
		_process_call(sender, target, action)

func _process_call(sender: int, target: int, action: String) -> void:
	if not peers.has(target) or target == sender:
		return
	if action == "request":
		if _calls.has(sender) or _calls.has(target):
			_call_notify(sender, "busy", target)
			return
		var entry := {"caller": sender, "callee": target, "active": false, "started": Time.get_ticks_msec()}
		_calls[sender] = entry
		_calls[target] = entry
		_call_notify(sender, "outgoing", target)
		_call_notify(target, "incoming", sender)
	elif _calls.has(sender):
		var entry: Dictionary = _calls[sender]
		var other: int = int(entry.callee) if int(entry.caller) == sender else int(entry.caller)
		if other != target:
			return
		if action == "accept" and sender == int(entry.callee) and not entry.active:
			entry.active = true
			_call_notify(sender, "active", target)
			_call_notify(target, "active", sender)
		elif action in ["reject", "end"]:
			_finish_call(sender, "rejected" if action == "reject" else "ended")

func _finish_call(id: int, reason: String) -> void:
	if not _calls.has(id):
		return
	var entry: Dictionary = _calls[id]
	var caller := int(entry.caller)
	var callee := int(entry.callee)
	_calls.erase(caller)
	_calls.erase(callee)
	_call_notify(caller, reason, callee)
	_call_notify(callee, reason, caller)

func _call_notify(id: int, status: String, other: int) -> void:
	if id == 1:
		_update_call(status, other)
	elif peers.has(id):
		_receive_call.rpc_id(id, status, other)

@rpc("authority", "call_remote", "reliable", 2)
func _receive_call(status: String, other: int) -> void:
	_update_call(status, other)

func _update_call(status: String, other: int) -> void:
	var previous := call_state
	if previous == status and call_peer == other:
		return
	if other != call_peer and _microphone_requested:
		set_microphone_enabled(false)
	call_state = status
	call_peer = other
	if status == "active":
		_start_speaker()
		if _microphone_requested:
			_start_microphone()
	elif status not in ["incoming", "outgoing"]:
		_stop_audio()
		_microphone_requested = false
		_microphone_permission_pending = false
	if status in ["incoming", "outgoing"] or (status in ["ended", "rejected", "busy"] and previous != status):
		call_history.append({"peer_id": other, "profile": _profile_for(other), "name": str(peers.get(other, {}).get("name", "Меҳмон")),
			"state": status, "timestamp": int(Time.get_unix_time_from_system())})
		while call_history.size() > 80:
			call_history.pop_front()
		_save_storage()
	call_changed.emit(status, other)

func set_microphone_enabled(enabled: bool) -> Error:
	if not enabled:
		_microphone_requested = false
		_microphone_permission_pending = false
		_stop_microphone()
		return OK
	if call_state not in ["incoming", "outgoing", "active"] or call_peer <= 0:
		return ERR_UNAVAILABLE
	if not voice_available:
		microphone_detail = "Дастгоҳи сабти овоз дастрас нест"
		microphone_changed.emit(false, microphone_detail)
		return ERR_UNAVAILABLE
	if not _capture_foreground():
		return ERR_BUSY
	_microphone_requested = true
	# This is the only permission request, called after the player's call action.
	if not _has_microphone_permission():
		if not _microphone_permission_pending:
			_microphone_permission_pending = true
			_request_microphone_permission()
		microphone_detail = "Иҷозати микрофонро интихоб кунед"
		microphone_changed.emit(false, microphone_detail)
		return ERR_BUSY
	if call_state == "active":
		if not _start_microphone():
			return ERR_CANT_OPEN
	return OK

func _has_microphone_permission() -> bool:
	return OS.get_name() != "Android" or OS.get_granted_permissions().has(MIC_PERMISSION)

func _request_microphone_permission() -> void:
	OS.request_permission(MIC_PERMISSION)

func _permission_result(permission: String, granted: bool) -> void:
	if permission != MIC_PERMISSION:
		return
	_microphone_permission_pending = false
	if granted and _uses_android_permission_capture():
		# Godot's Android JNI callback starts the driver before emitting this
		# signal, even if the user hung up while its permission dialog was open.
		# Retire any old player, reconcile the AudioServer flag, and close that
		# unowned input immediately. Only the deferred guarded path may reopen it.
		var cleanup := _close_android_permission_capture()
		if cleanup != OK:
			_microphone_requested = false
			microphone_detail = "Микрофон оғоз нашуд; дастгоҳи сабти овозро санҷед"
			microphone_changed.emit(false, microphone_detail)
			return
	if not granted:
		_microphone_requested = false
		_stop_microphone()
		microphone_detail = "Микрофон иҷозат надорад; шунидан ҳанӯз имконпазир аст"
		microphone_changed.emit(false, microphone_detail)
	elif _microphone_requested and call_state == "active":
		_resume_microphone()

func _uses_android_permission_capture() -> bool:
	return OS.get_name() == "Android"

func _set_native_input_active(active: bool) -> Error:
	return AudioServer.set_input_device_active(active)

func _close_android_permission_capture() -> Error:
	_stop_microphone()
	ProjectSettings.set_setting("audio/driver/enable_input", true)
	# Godot 4.6.3 JNI calls AudioDriver.input_start directly: its recorder can be
	# running while AudioServer's ownership flag is still false. A false-only
	# call would early-return. Adopt then close; ERR_ALREADY_IN_USE is expected
	# only here, never accepted as proof that our AudioStreamMicrophone started.
	var adopted := _set_native_input_active(true)
	var closed := _set_native_input_active(false)
	if closed != OK:
		return closed
	return OK if adopted in [OK, ERR_ALREADY_IN_USE] else adopted

func _start_microphone() -> bool:
	# Enforce every privacy condition here as well as at callers: a late call,
	# permission or focus callback must never bypass the foreground/consent gate.
	if not is_inside_tree() or is_queued_for_deletion() or not _microphone_requested or not voice_available or call_state != "active" or call_peer <= 0 or not _capture_foreground() or not _has_microphone_permission():
		if microphone_enabled:
			_stop_microphone()
		return false
	if microphone_enabled:
		return true
	if not _open_microphone_capture():
		_stop_microphone()
		_microphone_requested = false
		_microphone_permission_pending = false
		microphone_detail = "Микрофон оғоз нашуд; дастгоҳи сабти овозро санҷед"
		microphone_changed.emit(false, microphone_detail)
		return false
	microphone_enabled = true
	_microphone_permission_pending = false
	microphone_detail = "Микрофон фаъол · танҳо ин занги LAN"
	microphone_changed.emit(true, microphone_detail)
	return true

func _open_microphone_capture() -> bool:
	# Set before first AudioStreamMicrophone.start; no microphone exists at cold start.
	ProjectSettings.set_setting("audio/driver/enable_input", true)
	_voice_bus = AudioServer.get_bus_index("OROMLANMicrophone")
	if _voice_bus < 0:
		AudioServer.add_bus()
		_voice_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_voice_bus, "OROMLANMicrophone")
	AudioServer.set_bus_mute(_voice_bus, true)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.12
	AudioServer.add_bus_effect(_voice_bus, _capture)
	_mic_player = AudioStreamPlayer.new()
	_mic_player.bus = "OROMLANMicrophone"
	_mic_player.stream = AudioStreamMicrophone.new()
	add_child(_mic_player)
	_mic_player.play()
	# Godot starts AudioStreamPlaybackMicrophone synchronously; its own active
	# state is true only when the native driver's input_start actually succeeded.
	# A granted permission alone must never appear as an active microphone.
	var playback := _mic_player.get_stream_playback()
	return playback != null and playback.is_playing()

func _stop_microphone() -> void:
	if is_instance_valid(_mic_player):
		# Close native capture immediately, before AudioServer's short playback
		# fade/retirement. Backgrounding and hangup must not keep input running.
		if _mic_player.has_stream_playback():
			_mic_player.get_stream_playback().stop()
		_mic_player.stop()
		_mic_player.stream = null
		_mic_player.queue_free()
	_mic_player = null
	# 4.6.3 clears/destroys the OpenSL recorder. This also clears AudioServer's
	# flag after input_start failed before the playback could become active.
	_set_native_input_active(false)
	if _voice_bus >= 0 and _voice_bus < AudioServer.bus_count:
		for i in range(AudioServer.get_bus_effect_count(_voice_bus) - 1, -1, -1):
			AudioServer.remove_bus_effect(_voice_bus, i)
	_capture = null
	microphone_enabled = false
	microphone_detail = "Микрофон хомӯш"
	microphone_changed.emit(false, microphone_detail)

func _start_speaker() -> void:
	if not voice_available or is_instance_valid(_voice_player):
		return
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = VOICE_RATE
	stream.buffer_length = 0.18
	_voice_player = AudioStreamPlayer.new()
	_voice_player.stream = stream
	_voice_player.bus = "Voices" if AudioServer.get_bus_index("Voices") >= 0 else "Master"
	add_child(_voice_player)
	_voice_player.play()
	_voice_playback = _voice_player.get_stream_playback()

func _stop_audio() -> void:
	_stop_microphone()
	if is_instance_valid(_voice_player):
		_voice_player.stop()
		_voice_player.queue_free()
	_voice_player = null
	_voice_playback = null
	_voice_pending.clear()

static func encode_voice(frames: PackedVector2Array) -> PackedByteArray:
	var pcm := PackedByteArray()
	if frames.is_empty():
		return pcm
	pcm.resize(VOICE_PACKET_BYTES)
	var ratio := float(frames.size()) / float(VOICE_FRAMES)
	for i in range(VOICE_FRAMES):
		var first := mini(int(float(i) * ratio), frames.size() - 1)
		var last := mini(maxi(first + 1, int(float(i + 1) * ratio)), frames.size())
		var sample := 0.0
		for j in range(first, last):
			sample += (frames[j].x + frames[j].y) * 0.5
		sample /= float(last - first)
		pcm.encode_s16(i * 2, int(clampf(sample, -0.98, 0.98) * 32767.0))
	return pcm

static func decode_voice(pcm: PackedByteArray) -> PackedVector2Array:
	var samples := PackedVector2Array()
	if pcm.size() != VOICE_PACKET_BYTES:
		return samples
	samples.resize(VOICE_FRAMES)
	for i in range(VOICE_FRAMES):
		var value := float(pcm.decode_s16(i * 2)) / 32767.0
		samples[i] = Vector2(value, value)
	return samples

func _transmit_voice(pcm: PackedByteArray) -> void:
	if call_state != "active" or pcm.size() != VOICE_PACKET_BYTES:
		return
	_voice_sequence += 1
	if is_host():
		_relay_voice(1, pcm, _voice_sequence)
	else:
		_submit_voice.rpc_id(1, pcm, _voice_sequence)
	metrics.sent_voice_packets += 1

@rpc("any_peer", "call_remote", "unreliable_ordered", 3)
func _submit_voice(pcm: PackedByteArray, sequence: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host() and peers.has(sender) and _voice_budget(sender):
		_relay_voice(sender, pcm, sequence)

func _voice_budget(id: int) -> bool:
	# 30 FPS delivers 1-2 audio packets in a single frame; a per-packet interval
	# would discard every second packet. A bounded token bucket allows that burst.
	var now := Time.get_ticks_msec()
	var bucket: Dictionary = _voice_buckets.get(id, {"time": now, "tokens": 6.0})
	var tokens := minf(6.0, float(bucket.tokens) + float(now - int(bucket.time)) * 0.055)
	var accepted := tokens >= 1.0
	_voice_buckets[id] = {"time": now, "tokens": tokens - 1.0 if accepted else tokens}
	if not accepted:
		metrics.rejected_packets += 1
	return accepted

func _relay_voice(sender: int, pcm: PackedByteArray, sequence: int) -> void:
	if pcm.size() != VOICE_PACKET_BYTES or not _calls.has(sender) or not _calls[sender].active:
		return
	var entry: Dictionary = _calls[sender]
	var target: int = int(entry.callee) if int(entry.caller) == sender else int(entry.caller)
	if target == 1:
		_accept_voice(sender, pcm, sequence)
	else:
		_receive_voice.rpc_id(target, sender, pcm, sequence)

@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _receive_voice(sender: int, pcm: PackedByteArray, sequence: int) -> void:
	_accept_voice(sender, pcm, sequence)

func _accept_voice(sender: int, pcm: PackedByteArray, sequence: int) -> void:
	if call_state != "active" or sender != call_peer or pcm.size() != VOICE_PACKET_BYTES:
		return
	if sequence <= int(_last_voice_sequence.get(sender, -1)):
		return
	_last_voice_sequence[sender] = sequence
	metrics.received_voice_packets += 1
	voice_packet_received.emit(sender, pcm)
	if _voice_playback != null:
		if _voice_pending.size() > VOICE_FRAMES * 8:
			_voice_pending.clear()
		_voice_pending.append_array(decode_voice(pcm))

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if state == "connecting" and now - _connecting_since > 12000:
		_connection_failed()
	if is_host():
		for id in _pending.keys():
			if now - int(_pending[id]) > 7000:
				_pending.erase(id)
				_enet.disconnect_peer(int(id))
		for id in _calls.keys():
			if _calls.has(id) and not _calls[id].active and now - int(_calls[id].started) > 25000:
				_finish_call(int(id), "ended")
	if microphone_enabled and _capture != null and call_state == "active":
		var count := maxi(1, int(AudioServer.get_mix_rate() * float(VOICE_FRAMES) / VOICE_RATE))
		var queued := _capture.get_frames_available()
		if queued > count * 5:
			# A slow render frame must not clear every packet forever. Retain a
			# bounded tail of queued samples, then drain at most four packets.
			# Capture overflow may already have discarded newer wall-time input.
			_capture.get_buffer(queued - count * 4)
		var packets := 0
		while _capture.can_get_buffer(count) and packets < 4:
			_transmit_voice(encode_voice(_capture.get_buffer(count)))
			packets += 1
	if _voice_playback != null and not _voice_pending.is_empty():
		var count := mini(_voice_pending.size(), _voice_playback.get_frames_available())
		if count > 0:
			_voice_playback.push_buffer(_voice_pending.slice(0, count))
			_voice_pending = _voice_pending.slice(count)
	if _store_due:
		_save_storage()

func _allow(id: int, kind: String, interval: int) -> bool:
	var key := str(id) + ":" + kind
	var now := Time.get_ticks_msec()
	if now - int(_rate.get(key, -10000)) < interval:
		metrics.rejected_packets += 1
		return false
	_rate[key] = now
	return true

func _clean_name(value: String) -> String:
	value = value.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ")
	return "Меҳмон" if value.is_empty() else value.left(24)

func _load_storage() -> void:
	if FileAccess.file_exists(storage_path):
		var file := FileAccess.open(storage_path, FileAccess.READ)
		if file != null and file.get_length() <= 1500000:
			var data: Variant = JSON.parse_string(file.get_as_text())
			if data is Dictionary:
				profile_id = str(data.get("profile", ""))
				local_name = _clean_name(str(data.get("name", "Меҳмон")))
				var contacts: Variant = data.get("contacts", {})
				if contacts is Dictionary and contacts.size() <= 100:
					_contacts = contacts
				for row in data.get("messages", []):
					if row is Dictionary and chat_history.size() < MAX_HISTORY:
						chat_history.append(row)
				for row in data.get("calls", []):
					if row is Dictionary and call_history.size() < 80:
						call_history.append(row)
	if profile_id.length() != 32 or not profile_id.is_valid_hex_number(false):
		profile_id = Crypto.new().generate_random_bytes(16).hex_encode()
	_save_storage()

func _save_storage() -> void:
	_store_due = false
	var temporary := storage_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"version": 1, "profile": profile_id, "name": local_name,
		"messages": chat_history, "calls": call_history, "contacts": _contacts}))
	file.close()
	DirAccess.rename_absolute(temporary, storage_path)
