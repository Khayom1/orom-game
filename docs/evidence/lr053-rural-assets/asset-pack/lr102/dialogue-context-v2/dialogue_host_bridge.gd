extends RefCounted
## Opt-in interface only. No native scene attaches this file yet.
## Authority, current LOS/distance/site, and caption ownership must be supplied
## by the existing local host; never deserialize these facts from an RPC.
var _selector: Variant = null

func attach_candidate(script: Script, corpus_path: String) -> bool:
	if _selector != null:
		return false
	var created: Variant = script.new()
	if not created.configure(corpus_path):
		return false
	_selector = created
	return true

func canonical_action(native_kind: StringName) -> String:
	match native_kind:
		&"talk", &"interact": return "talk"
		&"greet": return "greet"
		&"help", &"reassure": return "help"
		_: return ""

func prepare(snapshot: Dictionary, now_ms: int, is_host: bool) -> Dictionary:
	if _selector == null:
		return {"ok":false,"action":"silence","reason":"candidate_disabled"}
	return _selector.propose(snapshot,now_ms,is_host)

# ready means the existing host presenter successfully reserved its caption slot.
# Dispatch only if commit returns "subtitle"; don't present an offer.
func accept_offer(ticket: int, refreshed: Dictionary, now_ms: int, ready: bool, is_host: bool) -> Dictionary:
	if _selector == null:
		return {"ok":false,"action":"silence","reason":"candidate_disabled"}
	var d: Dictionary = _selector.commit(ticket,refreshed,now_ms,ready,is_host)
	if not d.get("ok",false):
		return d
	var line: Dictionary = d.duplicate(true)
	line["duration"] = float(line["duration_ms"])*0.001
	line["kind"] = "talk"
	# Retain exact #90 return-field types. No audio request or lip-sync energy
	# is emitted by this candidate; caption target is an authoritative host slot.
	return line

func invalidate(ticket: int, why: String, now_ms: int, audience: String, is_host: bool) -> Dictionary:
	if _selector == null:
		return {"ok":false,"action":"silence","reason":"candidate_disabled"}
	return _selector.cancel(ticket,why,now_ms,audience,is_host)

func read_existing_memory(rows: Dictionary, now_ms: int, is_host: bool, audience: String = "p0") -> int:
	return _selector.import_legacy(rows,now_ms,audience,is_host) if _selector != null else 0
