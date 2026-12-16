extends RefCounted
## LR-103 opt-in plan only. Never assigns Engine, Viewport, world, or settings.
## A separate, authorized owner can consume a lease-scoped suggestion.
const ROUTES := ["dense_fog", "dense_clear", "drive_crossing", "npc_detour"]
const CAPS := [30, 60, 120]
const MAX_TOKEN := 2147483647
const MIN_US := 2000000
const MAX_US := 30000000
const STEP := 60 # milli-scale; 1.000 is 1000
const MIB := 1048576
const TIMING_SOURCE := "monotonic_rendering_server_frame_post_draw"
const REQUEST := ["lease", "epoch", "route", "context", "stock_scale"]
const PROFILE := ["cap_fps", "paced_goal_fps", "display_hz", "framebuffer", "quality", "adaptive",
	"audio_enabled", "npc_simulation", "streaming", "fog_original", "physics_ticks_per_second", "policy_token"]
const SAMPLE := ["lease", "epoch", "route", "window", "begin", "end", "scale",
	"context", "complete", "foreground", "panel", "pace_confirmed", "stats", "thermal",
	"pss_peak", "rss_peak", "physics_us", "draw_index_gaps", "timing_source",
	"presentation_timing", "gpu_completion_timing", "observed_goal_fps"]
const STATS := ["count", "duration_us", "p95_us", "p99_us", "over_50ms", "over_100ms",
	"over_250ms", "over_150pct_goal_budget"]
const SEVERE := ["over_100ms", "over_250ms"]
const THERMAL := ["sample_us", "status", "headroom_milli"]

var _max_lease: int = 0
var _max_epoch: int = 0
var _max_window: int = 0
var _plan: Dictionary = {}
var _expected_window: int = 0
var _last_end: int = -1
var _baseline: Dictionary = {}
var _intervention: Dictionary = {}
var _phase: int = 0
var _original: int = 0
var _trial: int = 0

static func _shape(obj: Dictionary, keys: Array) -> bool:
	if obj.size() != keys.size():
		return false
	for key: String in keys:
		if not obj.has(key):
			return false
	return true

static func _bounded(x: Variant, lo: int, hi: int) -> bool:
	return x is int and x >= lo and x <= hi

static func balanced_budget(size: Vector2i) -> Vector2i:
	if size.x < 1 or size.y < 1 or size.x > 8192 or size.y > 8192:
		return Vector2i.ZERO
	var short_edge: int = mini(size.x, size.y)
	var long_edge: int = maxi(size.x, size.y)
	var ceiling: int = mini(850, mini(floori(720000.0 / short_edge), floori(1600000.0 / long_edge)))
	return Vector2i(mini(600, ceiling), ceiling)

static func _profile_shape(profile: Dictionary) -> bool:
	if not _shape(profile, PROFILE):
		return false
	if not _bounded(profile["cap_fps"], 30, 120) or profile["cap_fps"] not in CAPS \
			or not _bounded(profile["paced_goal_fps"], 30, 120) or profile["paced_goal_fps"] not in CAPS \
			or not _bounded(profile["display_hz"], 30, 360) \
			or profile["paced_goal_fps"] > mini(profile["cap_fps"], profile["display_hz"]):
		return false
	if not profile["framebuffer"] is Vector2i or balanced_budget(profile["framebuffer"]) == Vector2i.ZERO \
			or not _bounded(profile["quality"], 0, 2) or not _bounded(profile["policy_token"], 1, MAX_TOKEN) \
			or not _bounded(profile["physics_ticks_per_second"], 1, 1000):
		return false
	for key: String in ["adaptive", "audio_enabled", "npc_simulation", "streaming", "fog_original"]:
		if not profile[key] is bool:
			return false
	return true

func _notice(action: String, reason: String, scale: int = 0, serial: int = 0) -> Dictionary:
	return {"action": action, "reason": reason, "lease": int(_plan.get("lease", 0)),
		"epoch": int(_plan.get("epoch", 0)), "window": serial, "requested_scale_milli": scale,
		"applies_automatically": false, "physical_device_pass": false}

func _forget() -> void:
	_plan.clear()
	_baseline.clear()
	_intervention.clear()
	_expected_window = 0
	_last_end = -1
	_original = 0
	_trial = 0
	_phase = 0

func arm(request: Dictionary, approved: bool = false) -> Dictionary:
	if not approved or not _plan.is_empty() or not _shape(request, REQUEST):
		return _notice("hold", "default_off_or_bad_request")
	if not _bounded(request["lease"], _max_lease + 1, MAX_TOKEN) or not _bounded(request["epoch"], maxi(1, _max_epoch), MAX_TOKEN):
		return _notice("hold", "stale_lease_or_epoch")
	if not request["route"] is String or request["route"] not in ROUTES:
		return _notice("hold", "unsupported_route")
	if not request["context"] is Dictionary or not _profile_shape(request["context"]):
		return _notice("hold", "invalid_render_profile")
	var profile: Dictionary = request["context"]
	if not profile["adaptive"] or profile["quality"] != 1:
		return _notice("hold", "balanced_adaptive_opt_in_only")
	if not profile["audio_enabled"] or not profile["npc_simulation"] or not profile["streaming"] \
			or not profile["fog_original"] or profile["physics_ticks_per_second"] != 60:
		return _notice("hold", "protected_render_or_simulation_profile_changed")
	var range_: Vector2i = balanced_budget(profile["framebuffer"])
	if not _bounded(request["stock_scale"], range_.x, range_.y):
		return _notice("hold", "stock_budget_mismatch")
	_original = request["stock_scale"]
	_trial = maxi(range_.x, _original - STEP)
	if _trial == _original:
		return _notice("hold", "stock_floor_no_headroom")
	_plan = request.duplicate(true)
	_max_lease = request["lease"]
	_max_epoch = request["epoch"]
	return _notice("await", "capture_stock_a0")

func expect_window(lease: int, epoch: int, serial: int, approved: bool = false) -> Dictionary:
	# Bind an exact observer window before capture. Serial is monotonic across all plans.
	if not approved or _plan.is_empty() or lease != _plan["lease"] or epoch != _plan["epoch"] \
			or _expected_window != 0 or not _bounded(serial, _max_window + 1, MAX_TOKEN):
		return _notice("hold", "off_stale_or_unreserved_window")
	_expected_window = serial
	_max_window = serial
	return _notice("await", "capture_exact_window", 0, serial)

func interrupt_window(reason: String, lease: int, epoch: int, serial: int) -> Dictionary:
	# Exact observer signal tuple. A queued old interruption cannot cancel a newer window.
	if _plan.is_empty() or _expected_window == 0 or lease != _plan["lease"] \
			or epoch != _plan["epoch"] or serial != _expected_window or reason.is_empty():
		return _notice("hold", "stale_window_interruption")
	var response: Dictionary = _notice("release", "exact_window_interrupted", 0, serial)
	_forget()
	return response

func cancel(lease: int, epoch: int) -> Dictionary:
	if _plan.is_empty() or lease != _plan["lease"] or epoch != _plan["epoch"]:
		return _notice("hold", "stale_cancel")
	# Ask the owner to release. Never reapply an old setting into a new context.
	var response: Dictionary = _notice("release", "restore_only_after_owner_rechecks_same_context", 0, _expected_window)
	_forget()
	return response

func _sample_shape(row: Dictionary) -> bool:
	if not _shape(row, SAMPLE) or not _bounded(row["lease"], 1, MAX_TOKEN) \
			or not _bounded(row["epoch"], 1, MAX_TOKEN) or not _bounded(row["window"], 1, MAX_TOKEN) \
			or not row["route"] is String or not _bounded(row["begin"], 0, 1000000000000000) \
			or not _bounded(row["end"], row["begin"] + MIN_US, row["begin"] + MAX_US) \
			or not _bounded(row["scale"], 1, 1000) \
			or not row["context"] is Dictionary or not _profile_shape(row["context"]):
		return false
	for key: String in ["complete", "foreground", "panel", "pace_confirmed"]:
		if not row[key] is bool:
			return false
	if not _bounded(row["observed_goal_fps"], 30, 120) or row["observed_goal_fps"] not in CAPS \
			or row["observed_goal_fps"] != row["context"]["paced_goal_fps"] \
			or not _bounded(row["draw_index_gaps"], 0, MAX_TOKEN) or row["timing_source"] != TIMING_SOURCE \
			or not row["presentation_timing"] is bool or row["presentation_timing"] \
			or not row["gpu_completion_timing"] is bool or row["gpu_completion_timing"] \
			or (row["complete"] and row["draw_index_gaps"] != 0):
		return false
	if not row["stats"] is Dictionary or not row["thermal"] is Dictionary \
			or not _shape(row["stats"], STATS) or not _shape(row["thermal"], THERMAL):
		return false
	var s: Dictionary = row["stats"]
	if not _bounded(s["count"], 40, 4000) or not _bounded(s["duration_us"], MIN_US, MAX_US) \
			or s["duration_us"] != row["end"] - row["begin"] \
			or not _bounded(s["p95_us"], 1000, 10000000) or not _bounded(s["p99_us"], s["p95_us"], 10000000) \
			or not _bounded(s["over_50ms"], 0, s["count"]) or not _bounded(s["over_100ms"], 0, s["over_50ms"]) \
			or not _bounded(s["over_250ms"], 0, s["over_100ms"]) \
			or not _bounded(s["over_150pct_goal_budget"], s["over_50ms"], s["count"]):
		return false
	for key: String in ["pss_peak", "rss_peak"]:
		if row[key] != null and not _bounded(row[key], 1, 35184372088832):
			return false
	if row["pss_peak"] != null and row["rss_peak"] != null and row["pss_peak"] > row["rss_peak"]:
		return false
	return row["physics_us"] == null or _bounded(row["physics_us"], 1, 2000000)

func _blocked(row: Dictionary) -> String:
	if not row["complete"] or not row["foreground"] or row["panel"] or not row["pace_confirmed"]:
		return "untrusted_or_transitional_window"
	var th: Dictionary = row["thermal"]
	if not _bounded(th["sample_us"], maxi(0, row["end"] - 20000000), row["end"]) \
			or not _bounded(th["status"], 0, 6) or not _bounded(th["headroom_milli"], 1, 3000):
		return "unknown_or_stale_thermal"
	if th["status"] >= 2 or th["headroom_milli"] >= 850:
		return "thermal_pressure_no_quality_raise"
	if row["physics_us"] == null or row["physics_us"] * _plan["context"]["paced_goal_fps"] >= 650000:
		return "unmeasured_or_busy_physics"
	return ""

func observe(row: Dictionary, approved: bool = false) -> Dictionary:
	if not approved or _plan.is_empty() or not _sample_shape(row):
		return _notice("hold", "off_or_invalid_sample")
	var serial: int = row["window"]
	if row["lease"] != _plan["lease"] or row["epoch"] != _plan["epoch"] or row["route"] != _plan["route"] \
			or _expected_window == 0 or serial != _expected_window or row["begin"] <= _last_end:
		return _notice("hold", "old_route_epoch_lease_or_window")
	if row["context"] != _plan["context"]:
		var changed: Dictionary = _notice("release", "live_render_context_or_policy_changed", 0, serial)
		_forget()
		return changed
	var expected_scale: int = _trial if _phase == 1 else _original
	if row["scale"] != expected_scale:
		return _notice("hold", "expected_owner_scale_not_observed")
	var block: String = _blocked(row)
	_expected_window = 0
	_last_end = row["end"]
	if not block.is_empty():
		var unsafe_response: Dictionary = _notice("release", block, 0, serial)
		_forget()
		return unsafe_response
	if _phase == 0:
		if row["stats"]["p95_us"] * _plan["context"]["paced_goal_fps"] < 1150000:
			var already: Dictionary = _notice("done", "stock_tail_budget_already_ok", 0, serial)
			_forget()
			return already
		_baseline = row.duplicate(true)
		_phase = 1
		return _notice("trial_hint", "one_bounded_3d_scale_step_only", _trial, serial)
	if _phase == 1:
		if not _no_worse_severe(row["stats"], _baseline["stats"]):
			var severe: Dictionary = _notice("release", "intervention_severe_tail_no_automatic_raise", 0, serial)
			_forget()
			return severe
		_intervention = row.duplicate(true)
		_phase = 2
		return _notice("restore_hint", "close_a_b_a_bracket_at_original_scale", _original, serial)
	var severe_at_return: bool = not _no_worse_severe(_intervention["stats"], row["stats"])
	var compared: bool = not severe_at_return and _compare(_baseline, _intervention, row)
	var reason: String = "unproven_gain_keep_stock"
	if severe_at_return:
		reason = "returned_bracket_severe_tail_gain_refused"
	elif compared:
		reason = "matched_tail_gain_repeat_before_acceptance"
	var response: Dictionary = _notice("done", reason, _trial if compared else 0, serial)
	_forget()
	return response

static func _no_worse_severe(trial: Dictionary, stock: Dictionary) -> bool:
	for metric: String in SEVERE:
		if trial[metric] * stock["duration_us"] > stock[metric] * trial["duration_us"]:
			return false
	return true

func _compare(a: Dictionary, b: Dictionary, c: Dictionary) -> bool:
	var a_stats: Dictionary = a["stats"]
	var b_stats: Dictionary = b["stats"]
	var c_stats: Dictionary = c["stats"]
	var low: int = mini(a_stats["p95_us"], c_stats["p95_us"])
	if low * _plan["context"]["paced_goal_fps"] < 1150000 or absi(a_stats["p95_us"] - c_stats["p95_us"]) * 100 > low * 6:
		return false
	var durations: Array[int] = [a_stats["duration_us"], b_stats["duration_us"], c_stats["duration_us"]]
	durations.sort()
	if durations[2] * 100 > durations[0] * 120:
		return false
	var heads: Array[int] = [a["thermal"]["headroom_milli"], b["thermal"]["headroom_milli"], c["thermal"]["headroom_milli"]]
	heads.sort()
	if heads[2] - heads[0] > 120:
		return false
	for stock: Dictionary in [a_stats, c_stats]:
		if not _no_worse_severe(b_stats, stock):
			return false
		if b_stats["p95_us"] * 100 > stock["p95_us"] * 92 or b_stats["p99_us"] * 100 > stock["p99_us"] * 102:
			return false
		for metric: String in ["over_50ms", "over_150pct_goal_budget"]:
			if b_stats[metric] * stock["duration_us"] > stock[metric] * b_stats["duration_us"]:
				return false
	for metric: String in ["pss_peak", "rss_peak"]:
		if a[metric] == null or b[metric] == null or c[metric] == null:
			return false
		if b[metric] * 100 > mini(a[metric], c[metric]) * 105 + 16 * MIB * 100:
			return false
	return true

