extends RefCounted
## UI state, typed backend observations and single-use transition tickets. No scene changes.
const PolicyScript = preload("res://game/lr099_startup/startup_policy.gd")
var policy = PolicyScript.new()
var page: String = "home"
var solo_state: String = "checking"
var solo_ticket: int = 0
var solo_connected := false
var solo_new_safe := false
var lan_enabled := false
var lan_ticket: int = 0
var room_generation: int = -1
var retired_generation: int = -1
var membership_revision: int = -1
var membership_epoch: int = -1
var discovered: Array[Dictionary] = []
var discovery_ticket: int = 0
var lobby_key: String = ""
var lobby: Dictionary = {}
var room_wait := false
var host_start_requested := false
var host_start_ticket: int = 0
var local_ready_sent := false
var ready_pending := false
var ready_sent_revision: int = -1
var launch_ticket: int = 0
var launch_kind: String = ""
var committed := false
var last_message: String = "idle"
var _sequence: int = 0

func _ticket() -> int:
	_sequence += 1
	return _sequence

func _effect(kind: String, ticket: int, payload: Dictionary={}) -> Dictionary:
	return {"kind":kind,"ticket":ticket,"payload":payload}

func navigate(event: String) -> Dictionary:
	if committed:
		return {}
	var next: String = policy.transitions(page,event)
	if next.is_empty() or (event=="new_game" and not can_new()):
		return {}
	var previous: String = page
	page = next
	last_message = "idle"
	if event=="back":
		if previous=="lan":
			var cancel_ticket: int = lan_ticket
			var pending_world: int = launch_ticket
			lan_ticket = 0
			clear_room()
			_cancel_launch()
			last_message = "lan_outside"
			return _effect("lan_leave",cancel_ticket,{"cancel_launch_ticket":pending_world}) if lan_enabled and cancel_ticket>0 else {}
		if previous in ["new_confirm","solo"] and launch_ticket!=0:
			var pending: int = launch_ticket
			_cancel_launch()
			return _effect("abort_launch",pending)
		if previous=="solo":
			solo_ticket = 0
	elif next=="solo":
		solo_ticket = _ticket()
		solo_state = "checking"
		solo_new_safe = false
		return _effect("probe_solo",solo_ticket) if solo_connected else {}
	elif next=="lan":
		lan_ticket = _ticket()
		clear_room()
		last_message = "lan_idle" if lan_enabled else "lan_unavailable"
		return _effect("lan_open",lan_ticket) if lan_enabled else {}
	return {}

func set_solo_backend(connected: bool) -> Dictionary:
	if connected==solo_connected or committed:
		return {}
	solo_connected = connected
	if page not in ["solo","new_confirm"]:
		return {}
	# Receiver replacement is a detach followed by attach; neither old probe nor old New consent transfers.
	var pending: int = launch_ticket
	_cancel_launch()
	page = "solo"
	solo_new_safe = false
	solo_state = "checking"
	solo_ticket = _ticket() if connected else 0
	if pending!=0:
		last_message = "launch_failed"
		return _effect("abort_launch",pending)
	last_message = "idle"
	return _effect("probe_solo",solo_ticket) if connected else {}

func present_solo(ticket: int, status: String, verified_new_slot: bool) -> bool:
	if not solo_connected or ticket!=solo_ticket or page not in ["solo","new_confirm"] or committed:
		return false
	if status not in policy.spec.get("save_status",[]):
		return false
	solo_state = status
	# A file name, corrupted save or default empty Dictionary is not authority.
	solo_new_safe = verified_new_slot and status!="checking"
	if page=="new_confirm" and not solo_new_safe and launch_ticket==0:
		page = "solo"
	return true

func can_continue() -> bool:
	return solo_connected and page=="solo" and solo_state=="valid" and launch_ticket==0 and not committed

func can_new() -> bool:
	return solo_connected and page in ["solo","new_confirm"] and solo_new_safe and launch_ticket==0 and not committed

func _begin_launch(kind: String, context: Dictionary={}) -> Dictionary:
	if launch_ticket!=0 or committed:
		return {}
	launch_ticket = _ticket()
	launch_kind = kind
	last_message = "continuing" if kind=="continue_game" else "starting_game"
	return _effect(kind,launch_ticket,context)

func solo_intent(kind: String) -> Dictionary:
	if kind=="continue_game" and can_continue():
		return _begin_launch(kind,{"save_mode":"continue_exact_verified_existing"})
	if kind=="new_game" and page=="new_confirm" and can_new():
		return _begin_launch(kind,{"save_mode":"create_distinct_new_slot","preserve_previous":true})
	return {}

func _cancel_launch() -> void:
	launch_ticket = 0
	launch_kind = ""

func present_launch(ticket: int, result_code: String) -> Dictionary:
	if ticket==0 or ticket!=launch_ticket or committed or result_code not in ["accepted","refused"]:
		return {}
	var accepted_kind: String = launch_kind
	var still_valid: bool = false
	match accepted_kind:
		"continue_game": still_valid = solo_connected and page=="solo" and solo_state=="valid"
		"new_game": still_valid = solo_connected and page=="new_confirm" and solo_new_safe
	_cancel_launch()
	if result_code=="refused" or not still_valid:
		last_message = "launch_failed"
		return _effect("show_refusal",ticket)
	committed = true
	return _effect("scene_handoff",ticket,{"kind":accepted_kind})

func _cancel_host_start() -> void:
	host_start_requested = false
	host_start_ticket = 0

func clear_room() -> void:
	room_generation = -1
	retired_generation = -1
	membership_revision = -1
	membership_epoch = -1
	discovered.clear()
	discovery_ticket = 0
	lobby_key = ""
	lobby = {}
	room_wait = false
	_cancel_host_start()
	ready_pending = false
	ready_sent_revision = -1
	local_ready_sent = false

func set_lan_backend(enabled: bool) -> Dictionary:
	lan_enabled = enabled
	if page=="lan":
		lan_ticket = _ticket() if enabled else 0
		clear_room()
		last_message = "lan_idle" if enabled else "lan_unavailable"
		return _effect("lan_open",lan_ticket) if enabled else {}
	return {}

func allow_lan_command(kind: String) -> bool:
	if page!="lan" or not lan_enabled or lan_ticket<=0 or committed or launch_ticket!=0:
		return false
	var phase: String = str(lobby.get("phase","offline"))
	if kind=="lan_leave":
		return true
	if kind in ["lan_host","lan_discover","lan_join_manual","lan_join_discovered","lan_reconnect"]:
		return not room_wait and phase in ["offline","error"]
	if kind=="lan_set_ready":
		return not room_wait and not ready_pending and phase=="lobby"
	if kind=="lan_start":
		return not room_wait and not ready_pending and phase=="lobby" and bool(lobby.get("is_host",false)) and _everyone_ready(lobby)
	return false

func lan_intent(kind: String, args: Dictionary={}) -> Dictionary:
	if not allow_lan_command(kind):
		return {}
	var payload: Dictionary = {}
	if kind in ["lan_host","lan_join_manual"]:
		if not args.get("port") is int or int(args["port"])<1024 or int(args["port"])>65535:
			last_message = "lan_invalid_address"
			return {}
		payload["port"] = int(args["port"])
		payload["name"] = policy.bounded_room_name(str(args.get("name","")))
		if kind=="lan_join_manual":
			var ip: String = str(args.get("address","")).strip_edges()
			if not policy.local_endpoint(ip,int(args["port"])):
				last_message = "lan_invalid_address"
				return {}
			payload["address"] = ip
	if kind=="lan_join_discovered":
		if not args.get("key") is String:
			return {}
		var selected: String = str(args["key"])
		var verified := false
		for room: Dictionary in discovered:
			if room["key"]==selected and int(room["player_count"])<4:
				verified = true
		if not verified:
			return {}
		payload["key"] = selected
		payload["name"] = policy.bounded_room_name(str(args.get("name","")))
	if kind=="lan_set_ready":
		if not args.get("ready") is bool or bool(args["ready"])==_local_ready(lobby):
			return {}
		payload = {"ready":args["ready"],"generation":room_generation,"room_id":lobby["room_id"],
			"epoch":membership_epoch,"revision":membership_revision,"local_peer_id":lobby["local_peer_id"]}
		local_ready_sent = bool(args["ready"])
		ready_sent_revision = membership_revision
		ready_pending = true
		last_message = "lan_wait"
	elif kind=="lan_leave":
		var old: int = lan_ticket
		clear_room()
		lan_ticket = _ticket() # stale callbacks to old room cannot enter Main
		last_message = "lan_outside"
		return _effect(kind,old)
	else:
		room_wait = true
		if kind in ["lan_host","lan_join_manual","lan_join_discovered","lan_discover","lan_reconnect"]:
			discovered.clear()
		_cancel_host_start()
		match kind:
			"lan_host": last_message = "lan_hosting"
			"lan_discover":
				discovery_ticket = _ticket()
				payload["scan_ticket"] = discovery_ticket
				last_message = "lan_discovering"
			"lan_join_manual","lan_join_discovered","lan_reconnect": last_message = "lan_joining"
			"lan_start":
				host_start_requested = true
				host_start_ticket = _ticket()
				payload["start_ticket"] = host_start_ticket
				last_message = "lan_starting"
	return _effect(kind,lan_ticket,payload)

func present_discovered(ticket: int, scan_ticket: int, rooms: Array) -> bool:
	if page!="lan" or not lan_enabled or lan_ticket!=ticket or not lobby_key.is_empty() or committed:
		return false
	if not room_wait or last_message!="lan_discovering" or scan_ticket==0 or scan_ticket!=discovery_ticket:
		return false
	discovery_ticket = 0
	room_wait = false
	discovered.clear()
	var addresses: Dictionary = {}
	var keys: Dictionary = {}
	# Bound scanning as well as presentation, so an untrusted list cannot stall the menu.
	for i: int in range(mini(32,rooms.size())):
		var item: Variant = rooms[i]
		if not item is Dictionary:
			continue
		var r: Dictionary = item
		if not r.get("room_id") is String or str(r["room_id"]).is_empty() or str(r["room_id"]).length()>96:
			continue
		if not r.get("address") is String or not r.get("port") is int or not r.get("player_count") is int:
			continue
		if not r.get("key") is String or str(r["key"]).is_empty() or str(r["key"]).length()>256 or keys.has(r["key"]):
			continue
		var count: int = int(r["player_count"])
		var address: String = str(r["address"]).strip_edges()
		var port: int = int(r["port"])
		if count<1 or count>4 or not policy.local_endpoint(address,port):
			continue
		var endpoint: String = "%s/%d" % [address,port]
		if addresses.has(endpoint):
			continue
		addresses[endpoint] = true
		keys[r["key"]] = true
		discovered.append({"id":r["room_id"],"key":r["key"],"address":address,"port":port,"name":policy.bounded_room_name(str(r.get("name",""))),"player_count":count})
		if discovered.size()>=8:
			break
	lobby = {"phase":"offline"}
	last_message = "lan_no_rooms" if discovered.is_empty() else "lan_rooms"
	return true

func _local_ready(snapshot: Dictionary) -> bool:
	for peer: Dictionary in snapshot.get("peers",[]):
		if peer["peer_id"]==snapshot.get("local_peer_id"):
			return bool(peer["ready"])
	return false

func _same_member_identity(a: Dictionary, b: Dictionary) -> bool:
	var left: Array = a.get("peers",[])
	var right: Array = b.get("peers",[])
	if left.size()!=right.size():
		return false
	for i: int in range(left.size()):
		if left[i]["peer_id"]!=right[i]["peer_id"] or left[i]["name"]!=right[i]["name"]:
			return false
	return true

func _everyone_ready(snapshot: Dictionary) -> bool:
	var peers: Array = snapshot.get("peers",[])
	if peers.size()<2 or peers.size()>4:
		return false
	for peer: Dictionary in peers:
		if peer["ready"] != true:
			return false
	return true

func _known_error(code: String) -> String:
	match code:
		"full","room_full","capacity": return "lan_full"
		"disconnected","connection_lost": return "lan_disconnected"
		"host_left","host_departed": return "lan_host_left"
		"no_rooms","discovery_empty": return "lan_no_rooms"
		"permission","network_permission": return "lan_permission"
		"invalid_address": return "lan_invalid_address"
	return "lan_error"

func _start_refusal_status(reason: String) -> String:
	match reason:
		"requires_two_to_four_and_all_ready": return "lan_start_requires_ready"
		"source_start_precheck_not_wired": return "lan_start_unavailable"
		"source_start_deferred": return "lan_start_deferred"
		"party_changed_during_start": return "lan_start_party_changed"
	return ""

func _known_room_id(value: String) -> bool:
	if value.length()!=16:
		return false
	for i: int in range(value.length()):
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true

func _same_start_cohort(a: Dictionary, b: Dictionary) -> bool:
	return a.get("generation") == b.get("generation") and a.get("room_id") == b.get("room_id") \
		and a.get("epoch") == b.get("epoch") and a.get("is_host") == b.get("is_host") \
		and a.get("local_peer_id") == b.get("local_peer_id") and a.get("peers") == b.get("peers")

func _room_rank(phase: String) -> int:
	match phase:
		"lobby": return 0
		"start_pending": return 1
		"start_held": return 2
	return -1

func _bound_snapshot(raw: Dictionary) -> Dictionary:
	var phase: String = str(raw.get("phase",""))
	if not raw.get("phase") is String or not raw.get("reason") is String or not raw.get("generation") is int or int(raw["generation"])<0 or phase not in policy.spec.get("lan_phases",[]):
		return {}
	var snapshot: Dictionary = {"phase":phase,"generation":raw["generation"],"reason":str(raw["reason"]).left(64)}
	if _room_rank(phase)<0:
		return snapshot
	if not raw.get("revision") is int or not raw.get("epoch") is int:
		return {}
	if int(raw["epoch"])<1 or int(raw["revision"])<int(raw["epoch"]) or int(raw["revision"])>2147483647:
		return {}
	if not raw.get("gameplay_permitted") is bool or bool(raw["gameplay_permitted"]):
		return {}
	snapshot["revision"] = raw["revision"]
	snapshot["epoch"] = raw["epoch"]
	if not raw.get("peers") is Array or not raw.get("local_peer_id") is int or not raw.get("is_host") is bool:
		return {}
	if not raw.get("max_players") is int or not raw.get("host_peer_id") is int or raw["max_players"]!=4 or raw["host_peer_id"]!=1:
		return {}
	var room: Variant = raw.get("room_id")
	if not room is String or not _known_room_id(str(room)):
		return {}
	var roster: Array = raw["peers"]
	var here: int = int(raw["local_peer_id"])
	if roster.is_empty() or roster.size()>4 or here<1 or (here==1)!=bool(raw["is_host"]):
		return {}
	var ids: Dictionary = {}
	var peers: Array[Dictionary] = []
	var previous_id: int = 0
	for x: Variant in roster:
		if not x is Dictionary:
			return {}
		var peer: Dictionary = x
		if peer.size()!=3 or not peer.get("peer_id") is int or not peer.get("ready") is bool or not peer.get("name") is String:
			return {}
		var id: int = int(peer["peer_id"])
		var name: String = str(peer["name"])
		if id<=previous_id or id>2147483647 or (previous_id==0 and id!=1) or name!=policy.bounded_room_name(name):
			return {}
		previous_id = id
		ids[id] = true
		peers.append({"peer_id":id,"name":name,"ready":peer["ready"]})
	if not ids.has(1) or not ids.has(here):
		return {}
	snapshot.merge({"room_id":room,"is_host":raw["is_host"],"local_peer_id":here,"peers":peers})
	return snapshot

func present_lan(ticket: int, raw: Dictionary) -> Dictionary:
	if page!="lan" or not lan_enabled or ticket==0 or ticket!=lan_ticket or committed:
		return {}
	if not raw.get("route_token") is int or raw["route_token"]!=ticket:
		return {}
	# Old adapters cannot supply the distinct v2 held proof.
	if raw.get("phase") in ["starting","started"]:
		return {}
	var incoming: Dictionary = _bound_snapshot(raw)
	if incoming.is_empty():
		last_message = "lan_malformed"
		return _effect("refresh",ticket)
	var gen: int = int(incoming["generation"])
	if gen<room_generation:
		return {}
	var phase: String = str(incoming["phase"])
	var rank: int = _room_rank(phase)
	var key: String = "%d:%s"%[gen,str(incoming.get("room_id",""))]
	var same: bool = gen==room_generation
	var previous_epoch: int = membership_epoch
	var start_match: bool = host_start_requested and raw.get("start_ticket") is int and raw["start_ticket"]==host_start_ticket
	var refusal: String = _start_refusal_status(str(incoming["reason"])) if phase=="lobby" else ""
	if rank>=0:
		if gen<=retired_generation:
			return {}
		if same and not lobby_key.is_empty() and (key!=lobby_key or rank<_room_rank(str(lobby.get("phase","")))):
			return {}
		var revision: int = int(incoming["revision"])
		var epoch: int = int(incoming["epoch"])
		if same and (revision<membership_revision or epoch<membership_epoch):
			return {}
		if same and not lobby_key.is_empty() and (incoming["is_host"]!=lobby.get("is_host") or incoming["local_peer_id"]!=lobby.get("local_peer_id")
				or (epoch==membership_epoch and not _same_member_identity(incoming,lobby))):
			return {}
		if same and revision==membership_revision and (epoch!=membership_epoch or incoming["peers"]!=lobby.get("peers",[])):
			return {}
		if rank>0 and (not same or key!=lobby_key or lobby_key.is_empty() or not _everyone_ready(incoming)):
			return {}
		if not refusal.is_empty() and (not same or key!=lobby_key or str(lobby.get("phase",""))!="lobby"
				or not bool(incoming["is_host"]) or not start_match):
			return {}
		if rank>0:
			if not _same_start_cohort(incoming,lobby) or (bool(incoming["is_host"]) and not start_match):
				return {}
			if phase=="start_pending" and (lobby.get("phase")!="lobby" or revision!=membership_revision+1
					or incoming["reason"]!="waiting_for_source_start_votes"):
				return {}
			if phase=="start_held" and (lobby.get("phase")!="start_pending" or revision!=membership_revision
					or incoming["reason"]!="source_start_validated_gameplay_held"):
				return {}
	elif phase in ["joining","discovering"] and same and not lobby_key.is_empty():
		return {}
	# Update room state only after typed metadata and all transition preconditions pass.
	if not same:
		lobby_key = ""
		membership_revision = -1
		membership_epoch = -1
		_cancel_host_start()
		room_generation = gen
	if rank>=0:
		membership_revision = int(incoming["revision"])
		membership_epoch = int(incoming["epoch"])
	if phase=="offline" or phase=="error":
		lobby_key = ""
		retired_generation = maxi(retired_generation,gen)
		_cancel_host_start()
		discovery_ticket = 0
		room_wait = false
		ready_pending = false
		ready_sent_revision = -1
		local_ready_sent = false
		lobby = incoming
		if phase=="error" or not str(incoming["reason"]).is_empty():
			last_message = _known_error(str(incoming["reason"]))
		else:
			last_message = "lan_idle"
	elif phase=="lobby":
		if launch_ticket!=0:
			return {}
		var changed_during_start: bool = host_start_requested and not _same_start_cohort(incoming,lobby)
		if key!=lobby_key or not refusal.is_empty() or changed_during_start:
			_cancel_host_start()
		var changed_cohort: bool = not same or key!=lobby_key or int(incoming["epoch"])!=previous_epoch
		lobby_key = key
		discovered.clear()
		lobby = incoming
		room_wait = host_start_requested
		var authoritative_ready: bool = _local_ready(lobby)
		if changed_cohort or not ready_pending:
			# Consent does not transfer to a new membership epoch, even when the local ID remains.
			ready_pending = false
			ready_sent_revision = -1
			local_ready_sent = authoritative_ready
		elif membership_revision>ready_sent_revision and authoritative_ready==local_ready_sent:
			ready_pending = false
			ready_sent_revision = -1
		last_message = refusal if not refusal.is_empty() else ("lan_start_party_changed" if changed_during_start else ("lan_starting" if room_wait else "lan_lobby"))
	elif phase=="start_held":
		# Acknowledged lobby barrier remains a display-only receipt, never gameplay admission.
		lobby = incoming
		room_wait = true
		last_message = "lan_held"
	elif phase=="start_pending":
		lobby = incoming
		room_wait = true
		last_message = "lan_starting"
	else:
		lobby = incoming
		room_wait = true
		last_message = "lan_joining" if phase=="joining" else "lan_discovering"
	return _effect("refresh",ticket)
