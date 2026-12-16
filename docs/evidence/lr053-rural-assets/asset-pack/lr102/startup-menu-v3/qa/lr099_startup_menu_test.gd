extends SceneTree
## Optional native tests. Run only once a separate native verification lease is confirmed.
const PolicyScript = preload("res://game/lr099_startup/startup_policy.gd")
const FlowScript = preload("res://game/lr099_startup/startup_flow.gd")
const StoreScript = preload("res://game/lr099_startup/startup_settings.gd")
const MenuScene = preload("res://game/lr099_startup/startup_menu.tscn")
var assertions := 0
var failures: Array[String] = []

func _initialize() -> void:
	run_tests.call_deferred()

func check(value: bool, name: String) -> void:
	assertions += 1
	if not value:
		failures.append(name)
		push_error("LR099_QA_FAIL: "+name)

func snapshot(ticket: int, gen: int, phase: String, as_host: bool=true, ready: bool=true) -> Dictionary:
	var reason: String = "waiting_for_source_start_votes" if phase=="start_pending" else ("source_start_validated_gameplay_held" if phase=="start_held" else "")
	return {
		"route_token":ticket, "phase":phase, "reason":reason, "room_id":"0123456789abcdef",
		"is_host":as_host,"local_peer_id":1 if as_host else 2,"host_peer_id":1,"max_players":4,
		"peers":[{"peer_id":1,"name":"Мизбон","ready":ready},{"peer_id":2,"name":"Меҳмон","ready":ready}],
		"generation":gen, "epoch":1, "revision":1, "gameplay_permitted":false
	}

func test_flow() -> void:
	var f = FlowScript.new()
	f.set_solo_backend(true)
	var first: Dictionary = f.navigate("solo")
	check(first.get("kind")=="probe_solo" and not f.can_continue() and not f.can_new(),"cold asks for save probe")
	check(not f.present_solo(int(first["ticket"])+1,"valid",true),"stale save probe declined")
	check(f.present_solo(first["ticket"],"protected",false) and not f.can_continue() and not f.can_new(),"checkpoint protected")
	check(f.present_solo(first["ticket"],"valid",false) and f.can_continue() and not f.can_new(),"valid continue without a new empty slot")
	var cont: Dictionary = f.solo_intent("continue_game")
	check(cont.get("kind")=="continue_game" and f.solo_intent("continue_game").is_empty(),"single continue request")
	check(f.present_solo(first["ticket"],"protected",false),"authoritative loss of save")
	check(f.present_launch(cont["ticket"],"accepted").get("kind")=="show_refusal","invalidated checkpoint cannot launch")
	check(f.present_solo(first["ticket"],"valid",true),"verified distinct new")
	check(f.solo_intent("new_game").is_empty(),"new requires confirmation page")
	f.navigate("new_game")
	var n: Dictionary = f.solo_intent("new_game")
	check(n["payload"]["preserve_previous"]==true and n["payload"]["save_mode"]=="create_distinct_new_slot","new save preserves prior")
	check(f.navigate("back").get("kind")=="abort_launch" and f.present_launch(n["ticket"],"accepted").is_empty(),"cancelled start callback ignored")
	f.navigate("new_game")
	var declined: Dictionary = f.solo_intent("new_game")
	check(f.set_solo_backend(false).get("kind")=="abort_launch" and f.page=="solo","receiver detach cancels old New approval")
	var reprobe: Dictionary = f.set_solo_backend(true)
	check(reprobe.get("kind")=="probe_solo" and not f.can_new() and reprobe["ticket"]!=first["ticket"],"replacement receiver needs fresh probe")
	check(not f.present_solo(first["ticket"],"valid",true),"old receiver probe cannot reopen New")
	check(f.present_launch(declined["ticket"],"accepted").is_empty(),"old receiver acceptance cannot enter Main")
	check(f.present_solo(reprobe["ticket"],"valid",true) and f.can_new(),"only a fresh verified slot unlocks New")
	f.navigate("new_game")
	f.set_solo_backend(false)
	check(f.page=="solo" and not f.can_new(),"detaching on confirmation screen discards consent even without pending intent")
	f.set_solo_backend(true)
	f.navigate("back")
	var again: Dictionary = f.navigate("solo")
	check(f.present_solo(again["ticket"],"valid",true),"fresh saved world")
	var final: Dictionary = f.solo_intent("continue_game")
	check(f.present_launch(final["ticket"],"accepted").get("kind")=="scene_handoff","only exact approved current action emits entry")
	check(f.present_launch(final["ticket"],"accepted").is_empty(),"can't enter twice")

func test_lan() -> void:
	var f = FlowScript.new()
	f.set_lan_backend(true)
	var open: Dictionary = f.navigate("multiplayer")
	var ticket: int = int(open["ticket"])
	check(open["kind"]=="lan_open" and not f.allow_lan_command("lan_start"),"multiplayer navigation does not host or start")
	var scan: Dictionary = f.lan_intent("lan_discover")
	check(scan.get("kind")=="lan_discover" and scan["payload"]["scan_ticket"]>ticket,"explicit discovery tagged per scan")
	var scan_ticket: int = scan["payload"]["scan_ticket"]
	var listing: Array = [{"room_id":"0123456789abcdef","address":"192.168.4.12","port":24565,"name":"Мизбон","player_count":1,"key":"fixture-opaque"},
		{"room_id":"external","address":"8.8.8.8","port":24565,"name":"External","player_count":1,"key":"outside"}]
	check(not f.present_discovered(ticket+1,scan_ticket,listing),"discovery routed to wrong view rejected")
	check(not f.present_discovered(ticket,scan_ticket+1,listing),"stale scan cannot consume current discovery")
	check(f.present_discovered(ticket,scan_ticket,listing) and f.discovered.size()==1,"discovery filters external and awaits explicit selection")
	check(not f.present_discovered(ticket,scan_ticket,[]),"duplicate terminal discovery cannot erase room list")
	check(f.lan_intent("lan_join_manual",{"address":"8.8.8.8","port":24565}).is_empty(),"external address input guard")
	check(f.lan_intent("lan_join_discovered",{"key":"stale"}).is_empty(),"arbitrary discovery token declined")
	var joined: Dictionary = f.lan_intent("lan_join_discovered",{"key":"fixture-opaque"})
	check(joined.get("kind")=="lan_join_discovered" and joined["payload"]["key"]=="fixture-opaque","fresh discovery token passed unchanged")
	check(f.lan_intent("lan_join_manual",{"address":"192.168.4.12","port":24565}).is_empty(),"joined pending duplicate suppressed")
	check(f.present_lan(ticket,snapshot(ticket,1,"started")).is_empty(),"started without verified lobby refused")
	check(f.present_lan(ticket+1,snapshot(ticket,1,"lobby")).is_empty(),"wrong screen route token declined")
	var bad: Dictionary = snapshot(ticket,1,"lobby")
	bad["peers"].append({"peer_id":2,"name":"Такрор","ready":true})
	check(f.present_lan(ticket,bad).get("kind")=="refresh" and f.last_message=="lan_malformed","duplicate peer IDs refuse")
	check(f.present_lan(ticket,snapshot(ticket,1,"lobby")).get("kind")=="refresh","real lobby observation")
	var bad_revision: Dictionary = snapshot(ticket,244,"lobby")
	bad_revision["revision"] = true
	check(f.present_lan(ticket,bad_revision).get("kind")=="refresh" and f.room_generation==1 and f.lobby.get("phase")=="lobby","malformed higher generation cannot displace active room")
	var unbound: Dictionary = snapshot(ticket,245,"lobby")
	unbound.erase("route_token")
	check(f.present_lan(ticket,unbound).is_empty() and f.room_generation==1,"unbound room callback cannot displace active room")
	var mismatched: Dictionary = snapshot(ticket,1,"lobby")
	mismatched["room_id"] = "0123456789abcdee"
	check(f.present_lan(ticket,mismatched).is_empty() and f.lobby.get("room_id")=="0123456789abcdef","same generation cannot replace room")
	check(f.present_lan(ticket,snapshot(ticket,1,"start_held")).is_empty(),"host not authorized to start by mere snapshot")
	var reason_status: Dictionary = {
		"requires_two_to_four_and_all_ready":"lan_start_requires_ready",
		"source_start_precheck_not_wired":"lan_start_unavailable",
		"source_start_deferred":"lan_start_deferred",
		"party_changed_during_start":"lan_start_party_changed"
	}
	var old_start: int = 0
	for reason: String in reason_status.keys():
		var request: Dictionary = f.lan_intent("lan_start")
		var now_start: int = request["payload"]["start_ticket"]
		check(request.get("kind")=="lan_start" and now_start>old_start and not f.allow_lan_command("lan_start"),"explicit per-attempt start intent")
		var veto: Dictionary = snapshot(ticket,1,"lobby")
		veto["reason"] = reason
		veto["start_ticket"] = old_start
		check(f.present_lan(ticket,veto).is_empty() and f.room_wait,"stale same-room refusal cannot unlock a different attempt")
		veto["start_ticket"] = now_start
		check(f.present_lan(ticket,veto).get("kind")=="refresh" and f.last_message==reason_status[reason]
			and f.allow_lan_command("lan_start") and f.allow_lan_command("lan_set_ready"),"real v2 same-lobby veto shows reason and clears wait")
		old_start = now_start
	var start: Dictionary = f.lan_intent("lan_start")
	var start_ticket: int = start["payload"]["start_ticket"]
	var pend: Dictionary = snapshot(ticket,1,"start_pending")
	pend["start_ticket"] = start_ticket
	pend["revision"] = 2
	var held: Dictionary = snapshot(ticket,1,"start_held")
	held["start_ticket"] = start_ticket
	held["revision"] = 2
	check(f.present_lan(ticket,held).is_empty(),"held phase cannot skip host pending observation")
	var wrong_pending: Dictionary = pend.duplicate(true)
	wrong_pending["epoch"] = 2
	check(f.present_lan(ticket,wrong_pending).is_empty() and f.membership_epoch==1,"wrong pending epoch cannot rewrite prior party")
	wrong_pending = pend.duplicate(true)
	wrong_pending["revision"] = 3
	check(f.present_lan(ticket,wrong_pending).is_empty() and f.membership_revision==1,"skipped pending revision refused without mutation")
	wrong_pending = pend.duplicate(true)
	wrong_pending["peers"][1]["name"] = "Дигар"
	check(f.present_lan(ticket,wrong_pending).is_empty(),"pending requires entire same roster, not just ready count")
	check(f.present_lan(ticket,pend).get("kind")=="refresh" and f.last_message=="lan_starting","exact +1 source vote is pending")
	held["gameplay_permitted"] = true
	check(f.present_lan(ticket,held).get("kind")=="refresh" and f.lobby.get("phase")=="start_pending","claimed gameplay permission malformed, prior roster unchanged")
	held["gameplay_permitted"] = false
	held["revision"] = 3
	check(f.present_lan(ticket,held).is_empty() and f.membership_revision==2,"held cannot increment frozen prepared revision")
	held["revision"] = 2
	check(f.present_lan(ticket,held).get("kind")=="refresh" and f.last_message=="lan_held" and f.launch_ticket==0,"transport vote held, no Main")
	check(f.present_lan(ticket,held).is_empty() and f.last_message=="lan_held","duplicate held signal is idempotent")
	check(f.present_lan(ticket,pend).is_empty() and f.last_message=="lan_held","same-revision old start-pending cannot regress held")
	var legacy: Dictionary = snapshot(ticket,1,"started")
	legacy["gameplay_permitted"] = true
	check(f.present_lan(ticket,legacy).is_empty() and f.last_message=="lan_held" and f.launch_ticket==0,"old or unproved readiness never enters Main")
	var left: Dictionary = f.navigate("back")
	check(left.get("kind")=="lan_leave" and f.present_lan(ticket,legacy).is_empty(),"leave blocks stale multiplayer status")
	var reopened: Dictionary = f.navigate("multiplayer")
	var newer: int = int(reopened["ticket"])
	check(f.present_lan(newer,snapshot(newer,10,"lobby",false)).get("kind")=="refresh","fresh guest lobby")
	var guest_held: Dictionary = snapshot(newer,10,"start_held",false)
	guest_held["revision"] = 2
	check(f.present_lan(newer,guest_held).is_empty(),"guest held cannot bypass exact preparing observation")
	var guest_pending: Dictionary = snapshot(newer,10,"start_pending",false)
	guest_pending["revision"] = 2
	check(f.present_lan(newer,guest_pending).get("kind")=="refresh" and f.last_message=="lan_starting","guest consumes prepared cohort without host UI ticket")
	var guest_changed: Dictionary = guest_held.duplicate(true)
	guest_changed["peers"][1]["name"] = "Дигар"
	check(f.present_lan(newer,guest_changed).is_empty(),"guest refuses held with mismatched cohort")
	check(f.present_lan(newer,guest_held).get("kind")=="refresh" and f.last_message=="lan_held" and f.launch_ticket==0,"guest exact held remains display only")
	var error := snapshot(newer,10,"error",false)
	error["reason"] = "host_left"
	check(f.present_lan(newer,error).get("kind")=="refresh","host-departure feedback")
	check(f.present_lan(newer,snapshot(newer,10,"lobby",false)).is_empty(),"retired-generation stale lobby refused")
	check(f.present_lan(newer,snapshot(newer,10,"started",false)).is_empty(),"retired-generation stale start refused")


func test_ready_epoch_rebase() -> void:
	var flow = FlowScript.new()
	flow.set_lan_backend(true)
	var route: int = flow.navigate("multiplayer")["ticket"]
	var first: Dictionary = snapshot(route,7,"lobby",false,false)
	first["epoch"] = 2
	first["revision"] = 8
	check(flow.present_lan(route,first).get("kind")=="refresh","guest sees exact base lobby epoch")
	var command: Dictionary = flow.lan_intent("lan_set_ready",{"ready":true})
	check(command["payload"]["epoch"]==2 and command["payload"]["generation"]==7
		and command["payload"]["local_peer_id"]==2 and flow.ready_pending,"Ready command captures exact room and epoch")
	check(flow.present_lan(route,first).get("kind")=="refresh" and flow.ready_pending
		and not flow.allow_lan_command("lan_set_ready"),"same-epoch old observation leaves pending Ready in place")
	var changed: Dictionary = first.duplicate(true)
	changed["revision"] = 9
	changed["peers"].append({"peer_id":3,"name":"Меҳмони нав","ready":false})
	check(flow.present_lan(route,changed).is_empty() and flow.ready_pending,"same epoch cannot silently replace member identities")
	changed["epoch"] = 3
	check(flow.present_lan(route,changed).get("kind")=="refresh" and flow.membership_epoch==3
		and not flow.ready_pending and not flow.local_ready_sent and flow.allow_lan_command("lan_set_ready"),
		"new authoritative cohort retires old Ready and can confirm again")
	var stale_ack: Dictionary = first.duplicate(true)
	stale_ack["revision"] = 10
	stale_ack["peers"][1]["ready"] = true
	check(flow.present_lan(route,stale_ack).is_empty() and not flow.local_ready_sent,
		"old epoch ACK cannot affect revised cohort even with a larger revision")
	var retry: Dictionary = flow.lan_intent("lan_set_ready",{"ready":true})
	check(retry["payload"]["epoch"]==3 and flow.ready_pending,"new Ready concerns only epoch three")
	var newer: Dictionary = changed.duplicate(true)
	newer["revision"] = 10
	newer["peers"][1]["ready"] = true
	check(flow.present_lan(route,newer).get("kind")=="refresh" and not flow.ready_pending and flow.local_ready_sent,
		"ready acknowledgement requires authoritative later revision in exact current cohort")


func test_settings() -> void:
	var store = StoreScript.new()
	var safe_suffix: String = str(OS.get_process_id()) + "a" + str(Time.get_ticks_msec()%1000)
	check(store.set_fixture_namespace(safe_suffix),"state QA private suffix only")
	var p: Dictionary = store.load_profile()["profile"]
	check(p["fps"]==0 and p["locale"]=="tg-TJ","safe default 30 and real locale")
	p["fps"] = 1
	p["left_handed"] = true
	p["music_volume"] = .45
	check(store.save_profile(p),"first validated settings seal")
	p["quality"] = 2
	check(store.save_profile(p),"second sealed settings revision")
	var cold = StoreScript.new()
	cold.set_fixture_namespace(safe_suffix)
	var loaded: Dictionary = cold.load_profile()["profile"]
	check(loaded==p and cold.policy.legacy_settings(loaded).size()==14,"cold read verified exact legacy projection")
	var temp: FileAccess = FileAccess.open(store._base+".b",FileAccess.WRITE)
	check(temp!=null,"private test can corrupt its own inactive copy")
	if temp!=null:
		temp.store_string("truncated generation")
		temp.close()
	var prior: Dictionary = cold.load_profile()
	check(prior["profile"]["fps"]==1 and prior["profile"]["quality"]==1 and prior["message"]=="settings_recovered","corrupt new slot preserves prior")
	var foreign: String = '{"schema":"orom.startup.settings/2","sibling":"'+"x".repeat(4096)+'"}'
	var oversize: FileAccess = FileAccess.open(store._base+".b",FileAccess.WRITE)
	check(oversize!=null,"private QA creates oversized alternate generation")
	if oversize!=null:
		oversize.store_string(foreign)
		oversize.close()
	var guarded: Dictionary = cold.load_profile()
	check(guarded["profile"]==prior["profile"] and guarded["message"]=="settings_protected","oversized inactive file preserved, active remains usable")
	check(not cold.save_profile(p) and FileAccess.get_file_as_string(store._base+".b")==foreign,"no bytes in foreign sidecar replaced")
	var smaller: String = '{"schema":"orom.startup.settings/2"}'
	var sibling: FileAccess = FileAccess.open(store._base+".b",FileAccess.WRITE)
	if sibling!=null:
		sibling.store_string(smaller)
		sibling.close()
	check(not cold.save_profile(p) and FileAccess.get_file_as_string(store._base+".b")==smaller,"under-budget sibling format also protected")
	p["fps"] = "90"
	check(not cold.save_profile(p),"unvalidated profile refused before persist")
	DirAccess.remove_absolute(store._base+".a")
	DirAccess.remove_absolute(store._base+".b")

func test_scene() -> void:
	var view = MenuScene.instantiate()
	view.store.set_fixture_namespace("navtest")
	get_root().add_child(view)
	await process_frame
	check(view.title.text=="Соҳили ором" and view.focusables.size()==4,"cold Tajik menu exposes four top-level intents")
	for item: Control in view.focusables:
		check(item.custom_minimum_size.y>=54.0 and item.focus_mode==Control.FOCUS_ALL and not item.accessibility_name.is_empty(),"touch/focus/accessibility target")
	view._go("settings")
	check(view.flow.page=="settings" and view.focusables.size()>=17,"real settings controls created")
	view._edit(1,"fps")
	check(view.edit_profile["fps"]==1,"actual scene state accepts validated edit")
	view._go_back()
	check(view._discard_prompt and view.flow.page=="settings","back cannot silently discard settings")
	view._discard_edits()
	check(view.flow.page=="home" and view.starting_profile()["fps"]==view.profile["fps"],"discard preserves committed profile")
	view.queue_free()
	await process_frame

func run_tests() -> void:
	test_flow()
	test_lan()
	test_ready_epoch_rebase()
	test_settings()
	await test_scene()
	print("OROM_LR099_QA: "+JSON.stringify({"assertions":assertions,"failures":failures,"scope":"isolated menu only; not world, Android or LAN transport"}))
	quit(0 if failures.is_empty() else 1)
