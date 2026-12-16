extends RefCounted
## Pure acceptance math. The receiver, not menu, enforces this around side effects.
const COLD := "cold"
const RESERVED := "reserved"
const ARMING := "arming"
const HELD := "held"
const APPLYING := "applying"
const READY := "ready"
const PAIRING := "pairing"
const ADMITTED := "admitted"
const BLOCKED := "blocked"

static func slot_path(slot: String) -> String:
	if slot == "default":
		return "user://OROM-world-v2.save"
	for ordinal in range(1, 9):
		if slot == "%02d" % ordinal:
			return "user://OROM-world-v2-slot-%02d.save" % ordinal
	return ""

static func intent_allows(intent: String, mode: String, role: String, slot: String, preserve_previous: bool) -> bool:
	if role != "offline" or slot_path(slot) == "":
		return false
	if intent == "new":
		return mode == "create_distinct_new_slot" and slot != "default" and preserve_previous
	return intent == "continue" and mode == "continue_exact_verified_existing"

static func matching_storage(intent: String, classification: String, relationship: String, retained_households: bool, native_validated: bool) -> bool:
	if intent == "new":
		return classification == "empty" and relationship == "none_proven" and retained_households and not native_validated
	if intent == "continue":
		return classification == "checkpoint" and native_validated and retained_households and (relationship == "none_proven" or relationship == "committed")
	return false

static func next_step(phase: String, intent: String, signal_name: String, live: bool, input_held: bool, writer_held: bool) -> String:
	if not live or not input_held or not writer_held:
		return "block"
	if phase == HELD and intent == "new":
		if signal_name == "wait_physics" or signal_name == "wait_ground":
			return "wait"
		return "new_ready" if signal_name == "place_once" else "block"
	if phase == HELD and intent == "continue":
		return "restore_queued" if signal_name == "applying" else "block"
	if phase == APPLYING and intent == "continue":
		if signal_name == "applying":
			return "wait"
		return "restore_ready" if signal_name == "restored" else "block"
	return "block"

static func release_allowed(phase: String, purpose: String, witness: String, live: bool, input_held: bool,
		writer_held: bool, arbiter_grant: bool, same_pair: bool, continuity_bound: bool, read_only: bool) -> bool:
	if phase != READY or not live or not input_held or not writer_held or not arbiter_grant or not same_pair:
		return false
	if not read_only or continuity_bound:
		return false # Exact accepted InputGate v2 never mounts a writer.
	return (purpose == "new" and witness == "place_once") or (purpose == "continue" and witness == "checkpoint_restored")
