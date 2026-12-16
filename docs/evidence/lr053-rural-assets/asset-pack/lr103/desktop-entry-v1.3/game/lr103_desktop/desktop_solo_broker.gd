extends RefCounted
## Local trusted bridge for the exact accepted read-only Solo receiver API.
## Carries no network authority and never flips a WorldCheckpoint or actor writer on.
const DesktopLease = preload("res://game/lr103_desktop/desktop_lease.gd")
const MODE_NEW := "create_distinct_new_slot"

var _lease
var _sink := Callable()
var _menu_commit := Callable()
var _same_checkpoint := Callable()
var _expected: Dictionary = {}
var _pin: Dictionary = {}
var _storage: Dictionary = {}
var _owner: RefCounted
var _release_id: String = ""
var _witness: String = ""
var _pair_consumed := false
var _menu_consumed := false
var _new_slot: String = ""

func bind(lease: Variant, sink: Callable, menu_commit: Callable, exact_checkpoint: Callable) -> bool:
	if _lease!=null or not is_instance_valid(lease) or lease.get_script()!=DesktopLease or not lease.alive() or not sink.is_valid() or not menu_commit.is_valid() or not exact_checkpoint.is_valid():
		return false
	_lease=lease
	_sink=sink
	_menu_commit=menu_commit
	_same_checkpoint=exact_checkpoint
	return true

func probe() -> Dictionary:
	_new_slot=""
	if _lease==null or not _lease.alive() or not _pin.is_empty() or not _expected.is_empty():
		return {"status":"protected","new":false}
	_new_slot=_lease.first_empty_numbered()
	return {"status":"empty" if _lease.empty_fixture_status() else "protected","new":not _new_slot.is_empty()}

func formulate_request(kind: StringName, ticket: int, payload: Dictionary) -> Dictionary:
	if _lease==null or not _lease.alive() or ticket<=0 or not _expected.is_empty() or not _pin.is_empty():
		return {}
	if kind!=&"new_game":
		return {} # First shell never manufactures a native Continue proof.
	var intent: String = "new"
	var selected: String = _new_slot
	var mode: String = MODE_NEW
	if selected.is_empty() or payload.get("save_mode")!=mode or _lease.storage(intent,selected).is_empty():
		return {}
	if not payload.get("preserve_previous") is bool or not bool(payload["preserve_previous"]):
		return {}
	var issued: String = Crypto.new().generate_random_bytes(24).hex_encode()
	if not DesktopLease.hex_value(issued,48,48):
		return {}
	_expected={"intent":intent,"mode":mode,"slot":selected,"path":DesktopLease.slot_path(selected),
		"ui_ticket":ticket,"ticket":issued,"epoch":int(_lease.record["epoch"]),"profile_scope":str(_lease.record["profile_scope"])}
	var request: Dictionary = _expected.duplicate(true)
	request.erase("path") # Receiver derives and checks canonical path independently.
	request["role"]="offline"
	request["preserve_previous"]=true
	return request

func _owner_pin(pin: Dictionary, owner: RefCounted) -> bool:
	return _owner!=null and is_instance_valid(owner) and owner==_owner and not _pin.is_empty() and pin==_pin

func _live(pin: Dictionary) -> Dictionary:
	if _lease==null or not _lease.alive() or _owner==null or pin!=_pin or _pin.is_empty():
		return {}
	var current: Dictionary = _lease.storage(str(pin["intent"]),str(pin["slot"]))
	if current.is_empty() or current!=_storage:
		return {}
	var result: Dictionary = _pin.duplicate(true)
	result.merge(_storage,true)
	result.merge({"source_head":DesktopLease.BASE_HEAD,"role":"offline","exclusive":true,"untouched":true,
		"owner_capability":_owner},true)
	return result

func reserve_solo_ticket(expected: Dictionary) -> Dictionary:
	if _lease==null or not _lease.alive() or _expected.is_empty() or expected!=_expected or not _pin.is_empty():
		return {}
	_storage=_lease.storage(str(expected["intent"]),str(expected["slot"]))
	if _storage.is_empty():
		return {}
	_owner=RefCounted.new()
	_pin=expected.duplicate(true)
	_pin["root_id"]=str(_lease.record["root_id"])
	_pin["lease_id"]=str(_lease.record["lease_id"])
	_pin["slot_proof"]=JSON.stringify({"binding":_pin,"storage":_storage},"",true,true).sha256_text()
	return _live(_pin)

func inspect_current_solo_reservation(pin: Dictionary) -> Dictionary:
	return _live(pin)

func held_entry_input_sink_active(pin: Dictionary, owner: RefCounted) -> bool:
	if not _owner_pin(pin,owner) or not _sink.is_valid():
		return false
	var value: Variant = _sink.call()
	return value is bool and value

func held_grant() -> Dictionary:
	if _pin.is_empty() or not _release_id.is_empty() or _live(_pin).is_empty() or not held_entry_input_sink_active(_pin,_owner):
		return {}
	_witness="place_once"
	_release_id=Crypto.new().generate_random_bytes(24).hex_encode()
	if not DesktopLease.hex_value(_release_id,48,48):
		return {}
	var grant: Dictionary = _pin.duplicate(true)
	grant.merge({"held_input_only":true,"witness":_witness,"release_id":_release_id},true)
	return grant

func consume_held_solo_pair(pin: Dictionary, release_id: String, witness: String, owner: RefCounted) -> bool:
	if _pair_consumed or _menu_consumed or _release_id.is_empty() or release_id!=_release_id or witness!=_witness \
			or not _owner_pin(pin,owner) or not held_entry_input_sink_active(pin,owner) or _live(pin).is_empty():
		return false
	_pair_consumed=true
	return true

func commit_solo_menu_once(pin: Dictionary, release_id: String, witness: String, owner: RefCounted) -> Dictionary:
	if not _pair_consumed or _menu_consumed or release_id!=_release_id or witness!=_witness or not _owner_pin(pin,owner) \
			or _live(pin).is_empty() or not held_entry_input_sink_active(pin,owner) or not _menu_commit.is_valid():
		return {}
	_menu_consumed=true
	var matched: Variant = _menu_commit.call(pin.duplicate(true),release_id)
	if not matched is bool or not matched or _live(pin).is_empty() or not held_entry_input_sink_active(pin,owner):
		return {}
	var event: Dictionary = _pin.duplicate(true)
	event.merge({"event":"world_entry_approved","kind":"new_game",
		"release_id":release_id,"committed":true,"owner_capability":_owner},true)
	return event

func attest_restored_solo_checkpoint(_pin_value: Dictionary, _storage_receipt: Dictionary, _checkpoint: Node) -> Dictionary:
	return {} # Terminal hold: no independent exact native Continue fixture is provided.

func committed_solo_relationships(_pin_value: Dictionary, _receipt: Dictionary) -> Dictionary:
	return {}

func capability() -> RefCounted:
	return _owner

func ticket() -> int:
	return int(_pin.get("ui_ticket",0))

func pending_intent() -> String:
	return str(_pin.get("intent",""))

func retire() -> void:
	_pin={}
	_expected={}
	_storage={}
	_owner=null
	_release_id=""
	_witness=""
	_pair_consumed=false
	_menu_consumed=false
	_new_slot=""

