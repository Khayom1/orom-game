extends SceneTree
## Authorized shared launcher only. One real ENet engine process, separate actual SceneMultiplayer roots.
## This is not the game scene, Wi-Fi discovery, a mobile run or a second lease authority.
const GROUP_SCRIPT := "res://game/lr099/lan_group_session.gd"
const MODE := "full-v1"
const CASE_ID := "lan-single-process-full-v1"
const MARKER := ".orom-checkpoint-native-exclusive-fixture"
const RESULT_PREFIX := "OROM_LR103_LAN_NATIVE_RESULT_V1 "
const LOOPBACK := "127.0.0.1"
const INNER_MS := 65000
const MAX_LABELS := 120
const PINS := {
	"game/lan_session.gd": "acdc80e81e65ab1c29f8165fd4f6d51b57650984b707b241a540a5c8b522a0d1",
	"game/rural_layout.gd": "f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9",
	"game/shore.gd": "56ba88eaa2a106af18b1810e0207807dc58512fa4ebf579ca6c022f8f117b1bb",
	"game/village_layout.gd": "6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce",
	"game/lr099/lan_group_session.gd": "2ed9bea347e782d2489d6d66cb9dd627f957f2bc290fa1b0ec66267242192a27",
	"game/lr099/lan_lobby_policy.gd": "284d61d6e85075838ab82825f9e486eff3cc55b3d14ac09073da20f4842e17fa",
	"game/lr099/lan_beacon.gd": "9110a82c3ce82ac3b874d45d5e7ccf358f67f59d297d2d0e39fd3b66b22fda32",
}
# Correct exact stock row set also checked by the independent portable fixture.
const NATIVE_FIXTURE_BASE := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const PUBLISHED_LOBBY := "8ed819de6afc63da540a7e416cab421b20fa8bd9"

class Participant extends RefCounted:
	var branch: Node
	var api: SceneMultiplayer
	var lobby: Variant
	var slot: int
	var poll_paused := false
	var holds := 0
	var largest := 0
	var lobby_seen := false
	var last_error_reason := ""
	var pending_seen := 0

var _entries: Array[Participant] = []
var _cases: Array[Dictionary] = []
var _failures: Array[String] = []
var _until := 0
var _next_slot := 0
var _source_guarded := false
var _group_script: Script

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, code: String) -> bool:
	if not ok and _failures.size() < MAX_LABELS:
		_failures.append(code)
	return ok

func _hex64(value: String) -> bool:
	if value.length() != 64:
		return false
	for i in range(64):
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true

func _guard_source() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or args[0]!=MODE or OS.get_environment("OROM_LR103_NATIVE_FIXTURE")!=CASE_ID \
		or DisplayServer.get_name()!="headless" or OS.get_name()!="Linux":
		return false
	# The launcher owns engine/archive approval and the only-lo namespace.
	# This read-only check rejects an accidental live/previously used data root.
	var expected := OS.get_environment("OROM_CHECKPOINT_NATIVE_FIXTURE_HOME")
	var nonce := OS.get_environment("OROM_CHECKPOINT_NATIVE_FIXTURE_NONCE")
	if not _hex64(nonce) or not expected.is_absolute_path() or expected.simplify_path()!=expected \
		or expected!=OS.get_user_data_dir() or not expected.get_file().begins_with("orom-checkpoint-native-fixture-"):
		return false
	if str(ProjectSettings.get_setting("application/run/main_scene",""))!="" \
		or bool(ProjectSettings.get_setting("debug/file_logging/enable_file_logging",true)) \
		or bool(ProjectSettings.get_setting("debug/file_logging/enable_file_logging.pc",true)):
		return false
	var dir := DirAccess.open("user://")
	if dir==null:
		return false
	dir.include_hidden = true
	dir.include_navigational = false
	if dir.list_dir_begin()!=OK:
		return false
	var item := dir.get_next()
	var marker_only := item==MARKER and not dir.current_is_dir() and not dir.is_link(item) and dir.get_next().is_empty()
	dir.list_dir_end()
	if not marker_only:
		return false
	var marker := FileAccess.open("user://"+MARKER, FileAccess.READ)
	if marker==null or marker.get_length()!=64 or marker.get_as_text()!=nonce:
		return false
	for path: String in PINS:
		if not FileAccess.file_exists("res://"+path) or FileAccess.get_sha256("res://"+path)!=PINS[path]:
			return false
	return current_scene==null and root.get_child_count()==0

func _on_view(view: Dictionary, e: Participant) -> void:
	var phase := str(view.get("phase",""))
	e.largest = maxi(e.largest, view.get("peers",[]).size())
	e.lobby_seen = e.lobby_seen or phase=="lobby"
	if phase=="error":
		e.last_error_reason = str(view.get("reason",""))
	if phase=="start_pending":
		e.pending_seen += 1

func _on_held(view: Dictionary, e: Participant) -> void:
	e.holds += 1
	_check(view.get("phase")=="start_held" and view.get("gameplay_permitted")==false,
		"held_signal_is_not_gameplay")
	_check(e.holds==1, "held_signal_exactly_once")

func _new_peer() -> Participant:
	var e := Participant.new()
	_next_slot += 1
	e.slot = _next_slot
	e.branch = Node.new()
	e.branch.name = "FixturePeer%02d" % e.slot
	root.add_child(e.branch)
	e.api = SceneMultiplayer.new()
	set_multiplayer(e.api,e.branch.get_path())
	e.lobby = _group_script.new()
	e.lobby.name = "LAN"
	# Unique fixture-owned profile per context, not a production profile or a caller path.
	e.lobby.storage_path = "user://orom-lr103-peer-%02d.json" % e.slot
	e.branch.add_child(e.lobby)
	e.lobby.set_lobby_route_token(100+e.slot)
	e.lobby.lobby_changed.connect(_on_view.bind(e))
	e.lobby.lobby_start_held.connect(_on_held.bind(e))
	_entries.append(e)
	_check(e.lobby.multiplayer==e.api and e.api.root_path==e.branch.get_path()
		and str(e.branch.get_path_to(e.lobby))=="LAN", "exact_separate_rpc_root")
	_check(e.lobby.get_parent()==e.branch and not e.lobby.profile_id.is_empty(),
		"private_fixture_profile_ready")
	return e

func _step() -> void:
	await process_frame
	for e: Participant in _entries:
		if not e.poll_paused and is_instance_valid(e.lobby) and e.lobby._enet!=null:
			var error: Error = e.api.poll()
			if error!=OK and e.lobby._enet!=null:
				_check(false,"live_multiplayer_poll_failed")

func _wait(condition: Callable, budget_ms: int) -> bool:
	var until := mini(_until, Time.get_ticks_msec()+budget_ms)
	while not bool(condition.call()) and Time.get_ticks_msec() < until:
		await _step()
	return bool(condition.call())

func _pace(ms: int) -> bool:
	var start := Time.get_ticks_msec()
	return await _wait(func() -> bool: return Time.get_ticks_msec()-start>=ms,ms+200)

func _case_end(name: String, checked_from: int, completed: bool) -> void:
	_cases.append({"id":name,"ok":completed and _failures.size()==checked_from})

func _cleanup() -> void:
	var old: Array[Participant] = _entries.duplicate()
	_entries.clear()
	var paths: Array[NodePath] = []
	for e: Participant in old:
		e.lobby.group_leave()
		_check(e.lobby._enet==null and e.lobby.world_state.is_empty() and e.lobby.player_states.is_empty(),
			"transport_and_replica_cleanup")
		paths.append(e.branch.get_path())
		e.branch.queue_free()
	await process_frame
	await process_frame
	for path: NodePath in paths:
		set_multiplayer(null,path)
	_check(root.get_child_count()==0 and current_scene==null,"fixture_tree_teardown")

func _ephemeral_loopback_port() -> int:
	# Bind exactly once on the only approved interface, no peers or socket probes.
	# The exclusive namespace/launcher makes the release-to-ENet handoff private.
	var allocator := PacketPeerUDP.new()
	if allocator.bind(0,LOOPBACK,4096)!=OK:
		return 0
	var port := allocator.get_local_port()
	allocator.close()
	return port if port>=1024 and port!=24566 else 0

func _open_host(p: Participant) -> int:
	var port := _ephemeral_loopback_port()
	if not _check(port>0,"private_ephemeral_port"):
		return 0
	if not _check(p.lobby.group_host("Мизбон",LOOPBACK,port,false)==OK,"real_fixture_enet_host"):
		return 0
	return port

func _phase(p: Participant, expected: String) -> bool:
	return p.lobby.lobby_view().get("phase","")==expected

func _count(p: Participant, wanted: int) -> bool:
	var x: Dictionary = p.lobby.lobby_view()
	return x.get("phase")=="lobby" and x.get("peers",[]).size()==wanted

func _everyone_count(group: Array[Participant], wanted: int) -> bool:
	for e: Participant in group:
		if not _count(e,wanted):
			return false
	return group.size()==wanted

func _join(group: Array[Participant], port: int) -> bool:
	var guest := _new_peer()
	group.append(guest)
	return _check(guest.lobby.group_join_manual(LOOPBACK,port,"Меҳмон")==OK,"request_real_local_join") \
		and _check(await _wait(_everyone_count.bind(group,group.size()),4000),"authoritative_roster_on_all_peers")

func _peer_ready(who: Participant, id: int) -> bool:
	for v: Dictionary in who.lobby.lobby_view()["peers"]:
		if v["peer_id"]==id:
			return bool(v["ready"])
	return false

func _all_unready(who: Participant) -> bool:
	for v: Dictionary in who.lobby.lobby_view()["peers"]:
		if v["ready"]:
			return false
	return true

func _all_ready(group: Array[Participant]) -> bool:
	var host: Participant = group[0]
	for p: Participant in group:
		if not _check(p.lobby.group_set_ready(true)==OK,"each_peer_intends_ready"):
			return false
	return _check(await _wait(func() -> bool: return host.lobby._lobby.ready_to_start(),2400),
		"verified_unanimous_ready")

func _held_everywhere(group: Array[Participant]) -> bool:
	for p: Participant in group:
		if not _phase(p,"start_held") or p.holds!=1:
			return false
	return true

func _assert_no_gameplay(group: Array[Participant]) -> bool:
	for p: Participant in group:
		p.lobby.publish_world_state({"fixture_counter":1})
		p.lobby.publish_player_state({"position":Vector3(0,1,80),"pose":"idle"})
		if p.lobby.is_host() or p.lobby.is_connected_session() or p.lobby.lobby_view().get("gameplay_permitted")!=false:
			return false
	if not await _pace(205):
		return false
	for p: Participant in group:
		if not p.lobby.world_state.is_empty() or not p.lobby.player_states.is_empty() or not p.lobby.seat_owners.is_empty():
			return false
	return current_scene==null and root.get_child_count()==_entries.size()

func _held_success(group: Array[Participant], wanted: int) -> bool:
	var h := group[0]
	if not await _all_ready(group):
		return false
	if not _check(group[1].lobby.group_start()==ERR_UNAUTHORIZED and h.lobby.group_start()==ERR_UNCONFIGURED,
		"nonhost_and_no_precheck_never_start"):
		return false
	h.lobby.before_lobby_play = func(snap: Dictionary) -> String:
		return "" if snap["peers"].size()==wanted else "fixture_mismatch"
	if not _check(h.lobby.group_start()==OK,"host_explicitly_requests_consent"):
		return false
	if not _check(await _wait(_held_everywhere.bind(group),4700),"all_separate_peers_receive_held"):
		return false
	var baseline: Dictionary = h.lobby.lobby_view()
	var ids: Dictionary = {}
	for e: Participant in group:
		var view: Dictionary = e.lobby.lobby_view()
		if not _check(view["room_id"]==baseline["room_id"] and view["epoch"]==baseline["epoch"]
			and view["revision"]==baseline["revision"] and view["peers"]==baseline["peers"]
			and int(view["route_token"])==100+e.slot and not ids.has(view["local_peer_id"]),
			"same_exact_held_cohort_distinct_local_routes"):
			return false
		ids[view["local_peer_id"]] = true
	if not _check(ids.has(1) and ids.size()==wanted and h.lobby._lobby.start_votes.size()==wanted-1,
		"exact_votes_and_transport_identity"):
		return false
	return _check(await _assert_no_gameplay(group),"held_does_not_enable_stock_gameplay")

func _case_two() -> bool:
	var group: Array[Participant] = [_new_peer()]
	var port := _open_host(group[0])
	if port==0 or not await _join(group,port):
		return false
	return await _held_success(group,2)

func _case_stale_rejoin() -> bool:
	var group: Array[Participant] = [_new_peer()]
	var host := group[0]
	var port := _open_host(host)
	if port==0 or not await _join(group,port):
		return false
	var guest := group[1]
	var old: Dictionary = guest.lobby.lobby_view()
	var id := int(old["local_peer_id"])
	var profile: String = guest.lobby.profile_id
	if not _check(guest.lobby.group_set_ready(true)==OK and
		await _wait(_peer_ready.bind(host,id),1400),"initial_valid_ready_delivered"):
		return false
	var rate_key := "%d:lobby_ready" % id
	var old_rate := int(host.lobby._rate.get(rate_key,-1))
	if not await _join(group,port) or not await _pace(155):
		return false
	var r: Dictionary = host.lobby.lobby_view()
	if not _check(r["epoch"]>old["epoch"] and _all_unready(host),"new_member_resets_old_consent"):
		return false
	# Deliver one previously valid readiness intent from this same live client, late.
	if not _check(guest.lobby._group_ready_rpc.rpc_id(1,true,str(old["room_id"]),int(old["epoch"]))==OK,
		"old_legitimate_intent_enqueued"):
		return false
	if not _check(await _wait(func() -> bool: return int(host.lobby._rate.get(rate_key,-1))>old_rate,1400)
		and not _peer_ready(host,id) and host.lobby.lobby_view()["revision"]==r["revision"],
		"stale_ready_observed_on_wire_but_did_not_mutate"):
		return false
	if not await _pace(155):
		return false
	if not _check(guest.lobby.group_set_ready(true)==OK and
		await _wait(_peer_ready.bind(host,id),1400),"new_epoch_ready_is_delivered"):
		return false
	guest.lobby.group_leave()
	if not _check(await _wait(_count.bind(host,2),7000),"host_observes_explicit_guest_leave"):
		return false
	if not _check(guest.lobby.group_reconnect()==OK and await _wait(_everyone_count.bind(group,3),4000),
		"same_room_explicit_rejoin"):
		return false
	var now: Dictionary = guest.lobby.lobby_view()
	if not _check(guest.lobby.profile_id==profile and now["room_id"]==old["room_id"]
		and now["generation"]>old["generation"] and now["epoch"]>r["epoch"] and _all_unready(host),
		"rejoin_keeps_profile_but_not_old_consent"):
		return false
	return await _held_success(group,3)

func _case_capacity() -> bool:
	var group: Array[Participant] = [_new_peer()]
	var owner := group[0]
	var port := _open_host(owner)
	if port==0:
		return false
	for _step_id in range(3):
		if not await _join(group,port):
			return false
	var fifth := _new_peer()
	if not _check(fifth.lobby.group_join_manual(LOOPBACK,port,"Панҷум")==OK,"fifth_enet_connection_attempted"):
		return false
	if not _check(await _wait(_phase.bind(fifth,"error"),14200) and not fifth.lobby_seen
		and fifth.largest==0 and owner.largest==4 and _everyone_count(group,4),
		"fifth_not_admitted_real_room_remains_four"):
		return false
	return await _held_success(group,4)

func _case_ack_interrupt(leave_after_prepare: bool) -> bool:
	var group: Array[Participant] = [_new_peer()]
	var host := group[0]
	var port := _open_host(host)
	if port==0 or not await _join(group,port) or not await _join(group,port):
		return false
	var first := group[1]
	var delayed := group[2]
	var peer_id := int(first.lobby.lobby_view()["local_peer_id"])
	if not await _all_ready(group):
		return false
	var consumed_route: int = delayed.lobby._ui_route_token
	var original_route_revision: int = delayed.lobby._route_revision
	var original_transport: ENetMultiplayerPeer = delayed.lobby._enet
	if not _check(is_instance_valid(original_transport),"second_peer_original_transport_ready"):
		return false
	delayed.poll_paused = true
	delayed.lobby.lobby_changed.connect(func(view: Dictionary) -> void:
		if view["phase"]=="start_pending":
			if leave_after_prepare:
				delayed.lobby.group_leave()
			else:
				# A local route ABA while a genuine prepare callback is in progress.
				var old_route := int(view["route_token"])
				delayed.lobby.set_lobby_route_token(old_route+1)
				delayed.lobby.set_lobby_route_token(old_route)
	)
	host.lobby.before_lobby_play = func(_snap: Dictionary) -> String: return ""
	if not _check(host.lobby.group_start()==OK and _phase(host,"start_pending"),"prepare_started_for_exact_cohort"):
		return false
	if not _check(await _wait(func() -> bool:
			return host.lobby._lobby.start_votes.size()==1 and host.lobby._lobby.start_votes.has(peer_id),1600),
			"real_first_ack_before_interrupt"):
		return false
	if not _check(host.holds==0 and first.holds==0 and delayed.pending_seen==0,
		"partial_veto_cannot_publish_receipt"):
		return false
	delayed.poll_paused = false
	if not _check(await _wait(func() -> bool: return delayed.pending_seen==1,1600),
		"second_peer_received_real_prepare"):
		return false
	# The second peer is last in each manual poll turn. No next host turn here.
	if not _check(not delayed.lobby._client_ack_sent and host.lobby._lobby.start_votes.size()==1
			and host.lobby._lobby.start_votes.has(peer_id), "second_client_did_not_queue_ack_or_add_host_vote"):
		return false
	if leave_after_prepare:
		if not _check(delayed.lobby._enet==null and _phase(delayed,"offline"),"leave_retired_exact_transport"):
			return false
	elif not _check(delayed.lobby._ui_route_token==consumed_route
			and delayed.lobby._route_revision==original_route_revision+2
			and delayed.lobby._enet==original_transport and _phase(delayed,"start_pending"),
			"same_token_two_new_route_revisions_same_live_transport"):
		return false
	var reason := "source_start_party_lost" if leave_after_prepare else "source_start_vote_timeout"
	if not _check(await _wait(_phase.bind(host,"error"),6500) and host.last_error_reason==reason,
		"exact_abort_reason_after_partial_ack"):
		return false
	return _check(host.holds==0 and first.holds==0 and delayed.holds==0 and host.lobby._enet==null
		and await _assert_no_gameplay(group), "no_receipt_or_gameplay_after_partial_ack_cancel")

func _run() -> void:
	if not _guard_source():
		_check(false,"launcher_or_source_guard_refused")
		_finish(2)
		return
	_group_script = load(GROUP_SCRIPT) as Script
	if _group_script==null:
		_check(false,"launcher_or_source_guard_refused")
		_finish(2)
		return
	_source_guarded = true
	Engine.max_fps = 120
	multiplayer_poll = false
	_until = Time.get_ticks_msec()+INNER_MS
	for name: String in ["two_unanimous_held","three_stale_revision_rejoin","four_fifth_refused",
			"partial_ack_then_disconnect","partial_ack_route_aba_timeout"]:
		if Time.get_ticks_msec()>=_until:
			_check(false,"internal_suite_deadline")
			break
		var before := _failures.size()
		var result := false
		match name:
			"two_unanimous_held": result = await _case_two()
			"three_stale_revision_rejoin": result = await _case_stale_rejoin()
			"four_fifth_refused": result = await _case_capacity()
			"partial_ack_then_disconnect": result = await _case_ack_interrupt(true)
			"partial_ack_route_aba_timeout": result = await _case_ack_interrupt(false)
		await _cleanup()
		_case_end(name,before,result)
		if not result or _failures.size()!=before:
			break
	_finish(0 if _all_cases_passed() else 1)

func _all_cases_passed() -> bool:
	if _cases.size()!=5 or not _failures.is_empty():
		return false
	for row: Dictionary in _cases:
		if row.get("ok") != true:
			return false
	return true

func _finish(exit_code: int) -> void:
	print(RESULT_PREFIX+JSON.stringify({
		"schema":"orom.lr103.lan-loopback-result/1","fixture":CASE_ID,"base":NATIVE_FIXTURE_BASE,
		"lobby_release":PUBLISHED_LOBBY,"source_guarded":_source_guarded,"scope":"single_process_real_loopback",
		"engine_processes":1,"device_count":0,"cases":_cases,"failures":_failures,
		"gameplay_verified":false,"physical_device_verified":false,"external_network":false,
	}, "", true))
	quit(exit_code)
