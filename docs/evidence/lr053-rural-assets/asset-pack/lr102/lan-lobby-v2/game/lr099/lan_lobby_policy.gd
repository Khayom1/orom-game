extends RefCounted
## Host-owned LR-099 room policy. Never allocates a player or alters a save.
## Network callers supply identity from the existing validated ENet peer, not a payload.
const HOST_PEER_ID := 1
const MIN_PLAYERS := 2
const MAX_PLAYERS := 4
const PROTOCOL := 12
const MAX_PEER_ID := 2147483647
const MAX_REVISION := 2147483647

var room_id := ""
var phase := "offline"
var epoch := 0
var revision := 0
var members: Dictionary = {}
var snapshot_current: Dictionary = {}
var start_votes: Dictionary = {}
var party_changed_after_start := false

static func room_valid(value: String) -> bool:
	if value.length() != 16:
		return false
	for i in range(value.length()):
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true

static func profile_valid(value: String) -> bool:
	if value.length() != 32:
		return false
	var label := value.to_lower()
	for i in range(label.length()):
		if not "0123456789abcdef".contains(label[i]):
			return false
	return true

static func id_valid(peer_id: int) -> bool:
	return peer_id >= HOST_PEER_ID and peer_id <= MAX_PEER_ID

static func text_valid(value: String) -> bool:
	if value.is_empty() or value.length() > 24 or value != value.strip_edges():
		return false
	for i in range(value.length()):
		var code := value.unicode_at(i)
		if code < 32 or code == 127 or (code >= 0x202a and code <= 0x202e) or (code >= 0x2066 and code <= 0x2069):
			return false
	return true

func clear() -> void:
	room_id = ""
	phase = "offline"
	epoch = 0
	revision = 0
	members.clear()
	snapshot_current.clear()
	start_votes.clear()
	party_changed_after_start = false

func begin(token: String, display_name: String) -> bool:
	if phase != "offline" or not room_valid(token) or not text_valid(display_name):
		return false
	room_id = token
	phase = "lobby"
	members[HOST_PEER_ID] = {"name": display_name, "ready": false}
	epoch = 1
	revision = 1
	return true

func can_admit(id: int) -> bool:
	return phase == "lobby" and id > HOST_PEER_ID and id_valid(id) and not members.has(id) \
		and members.size() < MAX_PLAYERS and epoch < MAX_REVISION and revision < MAX_REVISION

func admit(id: int, display_name: String) -> bool:
	if not can_admit(id) or not text_valid(display_name):
		return false
	members[id] = {"name": display_name, "ready": false}
	roster_changed()
	return true

func remove(id: int) -> bool:
	if id <= HOST_PEER_ID or not members.has(id):
		return false
	members.erase(id)
	roster_changed()
	return true

func roster_changed() -> void:
	epoch = mini(epoch + 1, MAX_REVISION)
	revision = mini(revision + 1, MAX_REVISION)
	start_votes.clear()
	if phase == "started":
		party_changed_after_start = true
	# Before play resumes each person confirms the new party, not an old roster.
	if phase == "lobby":
		for id in members:
			members[id]["ready"] = false

func ready(actor: int, value: bool, token: String, membership_epoch: int) -> bool:
	if phase != "lobby" or not members.has(actor) or token != room_id or membership_epoch != epoch \
		or revision >= MAX_REVISION:
		return false
	if bool(members[actor]["ready"]) != value:
		members[actor]["ready"] = value
		revision += 1
	return true

func ready_to_start() -> bool:
	if phase != "lobby" or members.size() < MIN_PLAYERS or members.size() > MAX_PLAYERS:
		return false
	for row in members.values():
		if not bool(row["ready"]):
			return false
	return true

func start(actor: int, token: String, membership_epoch: int, sequence: int) -> bool:
	if actor != HOST_PEER_ID or token != room_id or membership_epoch != epoch or sequence != revision \
		or revision >= MAX_REVISION or not ready_to_start():
		return false
	phase = "started"
	revision += 1
	start_votes.clear()
	return true

func snapshot() -> Dictionary:
	var ids := members.keys()
	ids.sort()
	var rows: Array = []
	for id in ids:
		rows.append({"peer_id": int(id), "name": str(members[id]["name"]), "ready": bool(members[id]["ready"])})
	return {"room_id": room_id, "phase": phase, "epoch": epoch, "revision": revision,
		"host_peer_id": HOST_PEER_ID, "max_players": MAX_PLAYERS, "peers": rows}

static func valid_snapshot(value: Dictionary, receiver: int, bound_room: String = "") -> bool:
	if value.size() != 7 or not value.get("room_id") is String or not value.get("phase") is String \
		or not value.get("epoch") is int or not value.get("revision") is int or not value.get("peers") is Array \
		or not value.get("host_peer_id") is int or not value.get("max_players") is int:
		return false
	var token: String = value["room_id"]
	var state_: String = value["phase"]
	var count: int = value["peers"].size()
	if not room_valid(token) or (not bound_room.is_empty() and token != bound_room) or not id_valid(receiver) \
		or state_ not in ["lobby", "started"] or value["epoch"] < 1 or value["revision"] < value["epoch"] \
		or value["revision"] > MAX_REVISION or value["host_peer_id"] != HOST_PEER_ID \
		or value["max_players"] != MAX_PLAYERS or count < 1 or count > MAX_PLAYERS:
		return false
	var previous := 0
	var local_found := false
	for row in value["peers"]:
		if not row is Dictionary or row.size() != 3 or not row.get("peer_id") is int \
			or not row.get("name") is String or not row.get("ready") is bool:
			return false
		var id: int = row["peer_id"]
		if not id_valid(id) or id <= previous or not text_valid(row["name"]) or (previous == 0 and id != HOST_PEER_ID):
			return false
		previous = id
		local_found = local_found or id == receiver
	return local_found

func accept_snapshot(authority: int, value: Dictionary, receiver: int, bound_room: String = "") -> bool:
	if authority != HOST_PEER_ID or not valid_snapshot(value, receiver, bound_room):
		return false
	if snapshot_current.is_empty():
		# No past-play rejoin: this protocol only admits members before start.
		if value["phase"] != "lobby":
			return false
	else:
		if value["room_id"] != snapshot_current["room_id"] or value["revision"] <= snapshot_current["revision"] \
			or value["epoch"] < snapshot_current["epoch"] \
			or (snapshot_current["phase"] == "started" and value["phase"] != "started"):
			return false
	if not snapshot_current.is_empty() and snapshot_current["phase"] == "lobby" and value["phase"] == "started":
		if value["epoch"] != snapshot_current["epoch"] or value["revision"] != snapshot_current["revision"] + 1 \
			or value["peers"] != snapshot_current["peers"] or value["peers"].size() < MIN_PLAYERS:
			return false
		for row in value["peers"]:
			if not row["ready"]:
				return false
	snapshot_current = value.duplicate(true)
	return true

static func emission_live(expected: Dictionary, current: Dictionary) -> bool:
	return not expected.is_empty() and current.get("active") == true and expected == current

static func source_start_matches(snap: Dictionary, token: String, party: int, sequence: int) -> bool:
	return snap.get("phase") == "started" and snap.get("room_id") == token \
		and snap.get("epoch") == party and snap.get("revision") == sequence

func ack_start(actor: int, token: String, party: int, sequence: int) -> bool:
	if party_changed_after_start or actor <= HOST_PEER_ID or not members.has(actor) or start_votes.has(actor) \
		or not source_start_matches(snapshot(), token, party, sequence):
		return false
	start_votes[actor] = true
	return true

func all_start_acked() -> bool:
	if party_changed_after_start or phase != "started" or members.size() < MIN_PLAYERS or members.size() > MAX_PLAYERS \
		or start_votes.size() != members.size() - 1:
		return false
	for id in members:
		if id != HOST_PEER_ID and not start_votes.has(id):
			return false
	return true
