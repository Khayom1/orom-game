extends RefCounted
## Inert replacement for v1's mounted lifecycle. There is no native mount/enable or saved-sidecar writer.
const Geometry=preload("res://game/lr106_livestock_v21/corrected_geometry.gd")
const IDS:=Geometry.IDS
const MAX_EPOCH:=1000000000
var _epoch:=0
var _owner: RefCounted
var _ticket: RefCounted
var _in_flight:=false
var _pack: Array[String] = []
var _committed: Array[String] = []
var _phase: String="default_idle"
var _native_inaccessible: bool=true

func open_preview(owner_identity: RefCounted) -> RefCounted:
	if owner_identity==null or _ticket!=null or _epoch>=MAX_EPOCH:return null
	_epoch+=1
	_owner=owner_identity
	_ticket=RefCounted.new()
	_in_flight=false
	_pack.clear()
	_committed.clear()
	_phase="staging_metadata_only"
	return _ticket

func _matches(owner_identity: RefCounted, ticket: RefCounted) -> bool:
	return _ticket!=null and ticket==_ticket and _owner!=null and owner_identity==_owner

func _stable(owner_identity: RefCounted, ticket: RefCounted, epoch: int) -> bool:
	return _matches(owner_identity,ticket) and epoch==_epoch and _phase=="staging_metadata_only"

func prepare_one(owner_identity: RefCounted,ticket: RefCounted, animal: String, verify_metadata: Callable) -> bool:
	if not _matches(owner_identity,ticket) or _phase!="staging_metadata_only" or _in_flight or not verify_metadata.is_valid():
		return false
	if _pack.size()>=IDS.size() or animal!=IDS[_pack.size()]:return false
	# Snapshot the lease before any callback may synchronously unload/reenter/release.
	var epoch: int=_epoch
	_in_flight=true
	var ok: Variant=verify_metadata.call(animal,epoch)
	if not _stable(owner_identity,ticket,epoch):return false
	_in_flight=false
	if not ok is bool or not ok:
		reset_preview(owner_identity,ticket)
		return false
	_pack.append(animal)
	return true

func publish_preview(owner_identity: RefCounted,ticket: RefCounted, verify_metadata: Callable) -> bool:
	if not _matches(owner_identity,ticket) or _phase!="staging_metadata_only" or _in_flight or not verify_metadata.is_valid():
		return false
	if _pack.size()!=IDS.size() or _pack!=IDS:return false
	var epoch: int=_epoch
	_in_flight=true
	var ok: Variant=verify_metadata.call(_pack.duplicate(),epoch)
	if not _stable(owner_identity,ticket,epoch):return false
	_in_flight=false
	if not ok is bool or not ok:
		reset_preview(owner_identity,ticket)
		return false
	_committed=_pack.duplicate()
	_pack.clear()
	_phase="paper_preview_complete"
	return true

func reset_preview(owner_identity: RefCounted,ticket: RefCounted) -> bool:
	if not _matches(owner_identity,ticket):return false
	# Clear synchronously before anyone can obtain a new ticket. Never defer an owned release.
	_ticket=null
	_owner=null
	_pack.clear()
	_committed.clear()
	_in_flight=false
	_phase="default_idle"
	return true

func preview_status() -> Dictionary:
	return {"phase":_phase,"paper_animal_ids":_committed.duplicate(),"staged_metadata_count":_pack.size(),
		"native_mount":false,"native_present_bodies":0,"live_owned_animals":0,
		"native_authority_unimplemented":_native_inaccessible,"legacy_or_LAN_write":false}

func admit_native(_untrusted: Variant,_digest: String="") -> Dictionary:
	# The source-only cut has no capability for attaching, even for a mock correctly shaped proof.
	return {"admitted":false,"state":"HOLD_NATIVE_INTERFACE_NOT_EXPOSED","owned_live_bodies":0,"attached_enclosures":0}
