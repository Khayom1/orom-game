extends SceneTree
## Real Phone/PhoneUI buttons and SceneTreeTimer callbacks. This isolated
## headless fixture does not claim a rendered handset or Android touch result.
const Phone = preload("res://game/phone.gd")
const Climate = preload("res://game/climate.gd")
const SOURCES := ["game/phone_ui.gd","game/phone.gd","game/phone_model.gd","game/phone_store.gd","game/phone_video.gd","game/phone_map.gd","game/model.gd","game/climate.gd","game/shore.gd","game/village_layout.gd","game/rural_layout.gd","assets/phone/manifest.json","qa/phone_memory_lifecycle_test.gd"]
var checks: Array[Dictionary] = []
var before: Dictionary = {}
var stage: Node3D
var phone: Node3D
var ui: Control
var finished := false

class Body:
	extends Node3D
	var yaw := 0.0
	var sitting := false
	var camera: Camera3D

func _initialize() -> void:
	run.call_deferred()

func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path in SOURCES: result[path] = FileAccess.get_sha256("res://"+path)
	return result

func snapshot() -> Dictionary:
	var cards: Array[Dictionary] = []
	for card in ui._memory_cards:
		cards.append({"text":card.text,"disabled":card.disabled} if is_instance_valid(card) else {"freed":true})
	return {"app":ui.current_app,"deck":ui._memory_deck.duplicate(),"open":ui._memory_open.duplicate(),
		"found":ui._memory_found.duplicate(),"turns":ui._memory_turns,"cards":cards,
		"score":ui._memory_label.text if is_instance_valid(ui._memory_label) else ""}

func check(label: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func pair_different() -> Array[int]:
	for a in ui._memory_deck.size():
		for b in range(a+1,ui._memory_deck.size()):
			if ui._memory_deck[a]!=ui._memory_deck[b]: return [a,b]
	return []

func matching(index: int) -> int:
	for other in ui._memory_deck.size():
		if other!=index and ui._memory_deck[other]==ui._memory_deck[index]: return other
	return -1

func press_card(index: int) -> void:
	# Dispatch the actual connected Button signal. No deck, timer, selected
	# array, generation, card text or match state is assigned by this fixture.
	ui._memory_cards[index].pressed.emit()

func press_text(text: String) -> bool:
	for child in ui.content.get_children():
		if child is Button and child.text==text:
			child.pressed.emit()
			return true
	return false

func reset_round() -> void:
	check("actual restart button dispatches its connected action",press_text("Аз нав"))

func fresh_round() -> bool:
	if ui._memory_cards.size()!=12 or ui._memory_deck.size()!=12 or not ui._memory_open.is_empty() or not ui._memory_found.is_empty() or ui._memory_turns!=0: return false
	var counts: Dictionary = {}
	for value in ui._memory_deck: counts[value]=int(counts.get(value,0))+1
	return counts.size()==6 and counts.values().all(func(value):return value==2)

func face_up(index: int) -> bool:
	return is_instance_valid(ui._memory_cards[index]) and ui._memory_cards[index].text!="?"

func wait_for_mismatch() -> void:
	# The production delay remains exactly0.85. This waits for its real timer,
	# without manually emitting timeout or advancing/replacing its clock.
	await create_timer(0.95).timeout

func run() -> void:
	var started := Time.get_ticks_msec()
	var old_cap := Engine.max_fps
	Engine.max_fps=60 # Functional timer/input cadence only; never a device FPS measurement.
	# Keep the long-lived fixture watchdog explicitly owned and retired.
	var watchdog := Timer.new()
	watchdog.one_shot=true;watchdog.process_mode=Node.PROCESS_MODE_ALWAYS
	root.add_child(watchdog)
	watchdog.timeout.connect(func():
		if not finished: push_error("Phone memory lifecycle fixture exceeded its15-second simulation watchdog");quit(2))
	watchdog.start(15.0)
	before=hashes()
	stage=Node3D.new();root.add_child(stage)
	var body:=Body.new();stage.add_child(body)
	body.camera=Camera3D.new();body.add_child(body.camera);body.camera.current=true
	phone=Phone.new();phone.save_directory="user://phone-memory-qa-"+str(Time.get_ticks_usec())
	stage.add_child(phone);phone.setup(body,Climate.new())
	check("actual optional-app installation succeeds in a fresh private store",phone.store.install("memory",true)==OK)
	phone.open_app("memory");ui=phone.ui
	await process_frame
	check("normal app creates twelve real cards containing six shuffled pairs",fresh_round(),snapshot())

	var first:=0
	press_card(first)
	var deck: Array[int]=ui._memory_deck.duplicate()
	var symbol: String=ui._memory_cards[first].text
	check("one real card selection remains pending and visible",ui._memory_open==[first] and symbol!="?",snapshot())
	phone.open_app("calculator");phone.open_app("memory")
	check("reopening retains the same selected card and its visible face",ui._memory_deck==deck and ui._memory_open==[first] and ui._memory_cards[first].text==symbol,snapshot())
	var partner:=matching(first)
	press_card(partner)
	check("the reopened selection can complete its real matching pair",ui._memory_open.is_empty() and ui._memory_found.size()==2 and first in ui._memory_found and partner in ui._memory_found and ui._memory_turns==1,snapshot())
	phone.open_app("clock");phone.open_app("memory")
	check("reopened matched cards and score preserve their completed state",ui._memory_cards[first].disabled and ui._memory_cards[partner].disabled and face_up(first) and face_up(partner) and ui._memory_label.text=="1 / 6 ҷуфт · 1 кӯшиш",snapshot())

	reset_round()
	var different:=pair_different()
	press_card(different[0]);press_card(different[1])
	check("an ordinary mismatching pair is visible until its native timer",ui._memory_open==different and face_up(different[0]) and face_up(different[1]),snapshot())
	var third:=0
	while third in different:third+=1
	press_card(third)
	check("a third card cannot replace the pending pair",ui._memory_open==different and not face_up(third),snapshot())
	await wait_for_mismatch()
	check("the original0.85-second mismatch timer turns back exactly its pair",ui._memory_open.is_empty() and not face_up(different[0]) and not face_up(different[1]) and ui._memory_turns==1,snapshot())

	reset_round();different=pair_different()
	press_card(different[0]);press_card(different[1])
	phone.open_app("calculator");phone.open_app("memory")
	check("reopening a still-pending mismatch restores both visible faces",ui._memory_open==different and face_up(different[0]) and face_up(different[1]),snapshot())
	await wait_for_mismatch()
	check("that same pending timer clears the rebuilt screen without a new comparison",ui._memory_open.is_empty() and not face_up(different[0]) and not face_up(different[1]) and ui._memory_turns==1,snapshot())

	reset_round();different=pair_different()
	press_card(different[0]);press_card(different[1])
	check("old-round timer is actually suspended before restart",ui._memory_open.size()==2,snapshot())
	reset_round()
	check("the restart creates a fresh playable round before old timeout delivery",fresh_round(),snapshot())
	press_card(first);symbol=ui._memory_cards[first].text
	phone.open_app("calculator");phone.open_app("memory")
	await wait_for_mismatch()
	check("old-round timeout cannot hide or consume the replacement selection",ui._memory_open==[first] and ui._memory_cards[first].text==symbol and ui._memory_found.is_empty() and ui._memory_turns==0,snapshot())
	partner=matching(first);press_card(partner)
	check("replacement round still completes its selected pair after stale timeout",ui._memory_open.is_empty() and ui._memory_found.size()==2 and ui._memory_turns==1,snapshot())

	# Two outstanding obsolete callbacks must not consume a third round.
	for round_index in 2:
		reset_round();different=pair_different()
		press_card(different[0]);press_card(different[1])
	reset_round();press_card(first);symbol=ui._memory_cards[first].text
	await wait_for_mismatch()
	check("two stale callbacks leave the newest round and face intact",ui._memory_open==[first] and ui._memory_cards[first].text==symbol and ui._memory_turns==0,snapshot())

	reset_round();different=pair_different()
	press_card(different[0]);press_card(different[1])
	phone.open_app("calculator")
	for key in ["2","+","3","="]:check("actual calculator button remains available "+key,press_text(key))
	await wait_for_mismatch()
	check("a mismatch expiring in another app cannot touch that app or its result",ui.current_app=="calculator" and ui._calc_display.text=="5" and ui._memory_open.is_empty())
	phone.open_app("memory")
	check("returning after expiry has no invisible selected card",ui._memory_open.is_empty() and not face_up(different[0]) and not face_up(different[1]),snapshot())

	reset_round();different=pair_different()
	press_card(different[0]);press_card(different[1])
	var weak_ui: WeakRef = weakref(ui)
	stage.queue_free();await process_frame;await process_frame
	await wait_for_mismatch()
	check("destroying the real phone with a pending comparison leaves no live UI",weak_ui.get_ref()==null)
	check("all captured runtime and fixture source hashes remain unchanged",hashes()==before)
	finished=true
	watchdog.stop();watchdog.queue_free()
	# Let the final real wait-helper timeout return and queued Node deletion
	# finish before SceneTree shutdown. Production0.85-second timers are untouched.
	await process_frame;await process_frame
	Engine.max_fps=old_cap
	var passed:bool=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	var report:={"passed":passed,"checks":checks,"source_hashes":before,"source_unchanged":hashes()==before,
		"fixture_watchdog_retired":not is_instance_valid(watchdog),"engine":Engine.get_version_info().string,"wall_seconds":float(Time.get_ticks_msec()-started)/1000.0,
		"scope":"Actual isolated Phone/PhoneUI controls, installation/store, connected Button signals and unmodified native0.85-second timers. A simple Node3D supplies the body transform. No fake timer emissions or direct deck/selection mutations. Not a visual, full-main, physical-touch or device-performance result."}
	var file:=FileAccess.open("res://build/phone-memory-lifecycle.json",FileAccess.WRITE)
	if file==null:push_error("Phone memory lifecycle report could not be written");quit(2);return
	file.store_string(JSON.stringify(report,"\t"));file.close()
	if passed:print("OROM_PHONE_MEMORY_LIFECYCLE_OK: ",checks.size())
	quit(0 if passed else 1)
