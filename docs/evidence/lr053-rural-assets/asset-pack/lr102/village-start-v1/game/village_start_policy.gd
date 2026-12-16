extends RefCounted
## Pure startup policy. A result is not authorization to write a checkpoint.
## Offline WorldSave remains the sole owner of validation, recovery and saving.
const START_SITE_ID := "sarband"
const START_XZ := Vector2(-8.75, 154.0)
const START_SUPPORT_Y := 6.5
const START_FOOT_LIFT := 0.06
const START_YAW := 0.0
const START_PROBE_RADIUS := 6.0
const GUARD_RADIUS := 0.33
const STANDING_HEIGHT := 1.74
const MAX_SUPPORT_ERROR := 0.02
const MIN_SUPPORT_NORMAL_Y := 0.990268069

static func decision(intent: String, role: String, slot: String) -> String:
	if role == "connecting" or role == "connected":
		return "lan_guest_owned"
	if role == "hosting":
		return "lan_host_owned"
	if role != "offline":
		return "hold_unknown_authority"
	if intent != "new" and intent != "continue":
		return "hold_unknown_intent"
	if slot != "empty" and slot != "checkpoint" and slot != "preserve":
		return "hold_unknown_storage"
	if intent == "continue":
		if slot == "checkpoint":
			return "checkpoint_owned"
		if slot == "empty":
			return "no_checkpoint"
		return "hold_preserve_checkpoint"
	if slot == "empty":
		return "probe_new_spawn"
	if slot == "checkpoint":
		return "hold_existing_checkpoint"
	return "hold_preserve_checkpoint"

static func evidence_decision(terrain_ready: bool, physical_support: bool, volume_clear: bool) -> String:
	if not terrain_ready:
		return "wait_ground"
	if not physical_support:
		return "hold_bad_support"
	if not volume_clear:
		return "hold_occupied"
	return "place_once"
