extends RefCounted
## LR-102 source-only decision layer. No FileAccess, SceneTree or network actions.
const LEGACY := "legacy"
const REJECTED := "rejected"
const ARMED := "armed"
const HELD := "held"
const DECODING := "decoding"
const APPLYING := "applying"
const RESTORED := "restored"
const ADMITTED := "admitted"
const BLOCKED := "blocked"
const DEFAULT_PATH := "user://OROM-world-v2.save"

static func canonical(path: String) -> bool:
	if path == DEFAULT_PATH:
		return true
	for index in range(1, 9):
		if path == "user://OROM-world-v2-slot-%02d.save" % index:
			return true
	return false

static func intent_path_valid(intent: String, path: String) -> bool:
	if intent == "new" or intent == "continue":
		return canonical(path)
	if intent == "lan_guest" or intent == "lan_host":
		return path == ""
	return false

static func may_start_continue(phase: String, intent: String, role: String, locked: bool, path_matches: bool, slot_status: String) -> bool:
	return phase == HELD and intent == "continue" and role == "offline" and locked and path_matches and slot_status == "checkpoint"

static func may_read_disk(phase: String, intent: String, role: String, locked: bool, path_matches: bool) -> bool:
	return phase == LEGACY or (phase == DECODING and intent == "continue" and role == "offline" and locked and path_matches)

static func memory_role(role: String) -> bool:
	# Original LAN recovery uses disk-free in-memory copy on offline/error/host.
	return role == "offline" or role == "hosting" or role == "error"

static func may_queue_or_apply(phase: String, intent: String, role: String, locked: bool, path_matches: bool, queue: bool) -> bool:
	if phase == LEGACY:
		return true
	if phase == ADMITTED:
		return path_matches and memory_role(role)
	if intent != "continue" or role != "offline" or not locked or not path_matches:
		return false
	return (queue and phase == DECODING) or (not queue and phase == APPLYING)

static func may_admit(phase: String, intent: String, role: String, locked: bool, path_matches: bool, pending: bool, witness: String) -> bool:
	if role != "offline" or not locked or not path_matches or pending:
		return false
	return (phase == HELD and intent == "new" and witness == "place_once") or (phase == RESTORED and intent == "continue" and witness == "checkpoint_restored")

static func may_save_disk(phase: String, role: String, path_matches: bool) -> bool:
	return phase == LEGACY or (phase == ADMITTED and path_matches and (role == "offline" or role == "hosting"))

static func may_resume_player(phase: String, role: String) -> bool:
	return phase == LEGACY or (phase == ADMITTED and memory_role(role))

static func role_revokes_startup(phase: String, intent: String, role: String) -> bool:
	return (phase == HELD or phase == DECODING or phase == APPLYING or phase == RESTORED) and (intent == "new" or intent == "continue") and role != "offline"
