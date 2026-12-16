extends RefCounted
## Synthetic partner for bridge tests. Not world queries, policy installation,
## an authorization provider or a substitute for the LR-121 context package.

const LIVE_MAX_AGE_MS := 120
const RULES := {
	"drop": {"reach": 0.85, "hand": "carrying", "critical": false},
	"pocket": {"reach": 0.45, "hand": "carrying", "critical": false},
	"borrow_vehicle": {"reach": 2.45, "hand": "free", "critical": true},
}
const FLAGS := ["focused", "available", "visible", "clear", "hand_ready"]
const EPOCHS := ["layout_rev", "focus_rev", "target_rev", "hand_rev"]
static func needs_dialog(action: String) -> bool:
	return RULES[action].critical


static func blocked(live: Variant, now_ms: int, fresh: bool) -> String:
	if typeof(live) != TYPE_DICTIONARY:
		return "no_live_evidence"
	for flag in FLAGS:
		if typeof(live.get(flag)) != TYPE_BOOL or not live[flag]:
			return flag
	for key in EPOCHS + ["sample_ms", "target_id", "current_target_id",
			"current_target_rev", "held_id"]:
		if typeof(live.get(key)) != TYPE_INT or live[key] < 0:
			return key
	if live.target_id == 0 or live.current_target_id != live.target_id:
		return "target_id"
	if live.current_target_rev != live.target_rev:
		return "target_rev"
	if live.sample_ms > now_ms or now_ms - live.sample_ms > LIVE_MAX_AGE_MS:
		return "expired_sample"
	if fresh and live.sample_ms != now_ms:
		return "fresh_sample_required"
	if typeof(live.get("action")) != TYPE_STRING or not RULES.has(live.action):
		return "action"
	if typeof(live.get("current_action")) != TYPE_STRING or live.current_action != live.action:
		return "current_action"
	var rule: Dictionary = RULES[live.action]
	if typeof(live.get("hand")) != TYPE_STRING or live.hand != rule.hand:
		return "hand"
	if (live.hand == "free") != (live.held_id == 0):
		return "held_id"
	if typeof(live.get("distance_m")) not in [TYPE_FLOAT, TYPE_INT]:
		return "distance_m"
	var distance_m: float = live.distance_m
	if not is_finite(distance_m) or distance_m < 0 or distance_m > rule.reach:
		return "distance_m"
	return ""
