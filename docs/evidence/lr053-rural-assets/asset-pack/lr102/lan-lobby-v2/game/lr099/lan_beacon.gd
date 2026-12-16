extends RefCounted
## Bounded passive LAN listing. Advertisements are hints, not identity or authority.
## There is no peer scan, DNS, request/response amplification or automatic join.
const RULES = preload("res://game/lr099/lan_lobby_policy.gd")
const DISCOVERY_PORT := 24566
const MAX_BYTES := 64
const MAX_RECORDS := 12
const MAX_DRAIN := 16
const BROADCAST_MS := 1000
const SCAN_MS := 4500
const FRESH_MS := 2500
const PREFIX := "OROM-LR099"
const LIMIT_BROADCAST := "255.255.255.255"

var _listener: PacketPeerUDP
var _sender: PacketPeerUDP
var _listing: Dictionary = {}
var _scan_until := 0
var _next_beacon := 0
var _wire_destination := LIMIT_BROADCAST

static func literal_lan(v: String) -> bool:
	if v.length() < 7 or v.length() > 15:
		return false
	var fields := v.split(".")
	if fields.size() != 4:
		return false
	var values: Array[int] = []
	for text in fields:
		if text.length() < 1 or text.length() > 3 or not text.is_valid_int():
			return false
		var n := int(text)
		if n < 0 or n > 255 or str(n) != text:
			return false
		values.append(n)
	return values[0] == 10 or values[0] == 127 or (values[0] == 192 and values[1] == 168) \
		or (values[0] == 172 and values[1] >= 16 and values[1] <= 31) \
		or (values[0] == 169 and values[1] == 254)

static func port_valid(port: int) -> bool:
	return port >= 1024 and port <= 65535 and port != DISCOVERY_PORT

static func owned_address(addr: String) -> bool:
	return literal_lan(addr) and (IP.get_local_addresses().has(addr) or addr == "127.0.0.1")

static func encode(room: String, port: int, count: int) -> PackedByteArray:
	if not RULES.room_valid(room) or not port_valid(port) or count < 1 or count > RULES.MAX_PLAYERS:
		return PackedByteArray()
	return ("%s|%d|%s|%d|%d" % [PREFIX, RULES.PROTOCOL, room, port, count]).to_ascii_buffer()

static func decode(data: PackedByteArray, addr: String) -> Dictionary:
	if data.size() < 1 or data.size() > MAX_BYTES or not literal_lan(addr):
		return {}
	for octet in data:
		if octet < 33 or octet > 126:
			return {}
	var parts := data.get_string_from_ascii().split("|")
	if parts.size() != 5 or parts[0] != PREFIX or parts[1] != str(RULES.PROTOCOL) \
		or not RULES.room_valid(parts[2]) or parts[3].length() < 4 or parts[3].length() > 5 \
		or not parts[3].is_valid_int() or parts[4].length() != 1 or not parts[4].is_valid_int():
		return {}
	var port := int(parts[3])
	var count := int(parts[4])
	if str(port) != parts[3] or str(count) != parts[4] or not port_valid(port) or count < 1 or count > RULES.MAX_PLAYERS:
		return {}
	return {"room_id": parts[2], "address": addr, "port": port, "players": count}

func start_advertising(interface_ip: String) -> Error:
	stop_advertising()
	if not owned_address(interface_ip):
		return ERR_INVALID_PARAMETER
	var udp := PacketPeerUDP.new()
	var error := udp.bind(0, interface_ip, 4096)
	if error != OK:
		return error
	_wire_destination = "127.0.0.1" if interface_ip == "127.0.0.1" else LIMIT_BROADCAST
	if _wire_destination == LIMIT_BROADCAST:
		udp.set_broadcast_enabled(true)
	error = udp.set_dest_address(_wire_destination, DISCOVERY_PORT)
	if error != OK:
		udp.close()
		return error
	_sender = udp
	_next_beacon = 0
	return OK

func advertise(now_ms: int, room: String, port: int, count: int) -> void:
	if _sender == null or now_ms < _next_beacon:
		return
	_next_beacon = now_ms + BROADCAST_MS
	var raw := encode(room, port, count)
	if not raw.is_empty():
		_sender.put_packet(raw)

func start_scan(interface_ip: String, now_ms: int) -> Error:
	cancel()
	if not owned_address(interface_ip):
		return ERR_INVALID_PARAMETER
	var udp := PacketPeerUDP.new()
	# An explicit passive IPv4 scan must receive the limited broadcast destination.
	# This socket sends no responses, is rate-bounded and closes after four seconds.
	var addr := "127.0.0.1" if interface_ip == "127.0.0.1" else "0.0.0.0"
	var error := udp.bind(DISCOVERY_PORT, addr, 8192)
	if error != OK:
		return error
	_listener = udp
	_scan_until = now_ms + SCAN_MS
	return OK

func scan_open() -> bool:
	return _listener != null

func tick_scan(now_ms: int) -> bool:
	var updated := false
	for key in _listing.keys():
		if now_ms > int(_listing[key]["deadline"]):
			_listing.erase(key)
			updated = true
	if _listener == null:
		return updated
	if now_ms >= _scan_until:
		_listener.close()
		_listener = null
		return true
	for _i in range(mini(_listener.get_available_packet_count(), MAX_DRAIN)):
		var bytes := _listener.get_packet()
		var row := decode(bytes, _listener.get_packet_ip())
		if row.is_empty():
			continue
		var key := str(row["address"]) + ":" + str(row["port"]) + "/" + str(row["room_id"])
		if not _listing.has(key) and _listing.size() >= MAX_RECORDS:
			continue
		updated = updated or not _listing.has(key) or int(_listing[key]["players"]) != int(row["players"])
		row["deadline"] = now_ms + FRESH_MS
		row["key"] = key
		_listing[key] = row
	return updated

func listing() -> Array:
	var result: Array = []
	var keys := _listing.keys()
	keys.sort()
	for id in keys:
		var row: Dictionary = _listing[id].duplicate()
		row.erase("deadline")
		result.append(row)
	return result

func select(key: String, now_ms: int) -> Dictionary:
	if key.length() > 48 or not _listing.has(key) or now_ms > int(_listing[key]["deadline"]):
		return {}
	var row: Dictionary = _listing[key]
	return row.duplicate() if int(row["players"]) < RULES.MAX_PLAYERS else {}

func stop_advertising() -> void:
	if _sender != null:
		_sender.close()
	_sender = null

func cancel() -> void:
	if _listener != null:
		_listener.close()
	_listener = null
	_scan_until = 0
	_listing.clear()

func close() -> void:
	cancel()
	stop_advertising()
