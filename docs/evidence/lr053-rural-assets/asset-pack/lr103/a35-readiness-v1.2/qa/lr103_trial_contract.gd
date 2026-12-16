extends SceneTree
## Deferred Godot semantic fixture. The offline receipt does not execute this.
const Trial := preload("res://game/lr103_perf/a35_render_trial.gd")
const Observer := preload("res://game/lr103_perf/a35_frame_windows.gd")
const Meter := preload("res://game/performance_meter.gd")
var _failed: int = 0
var _packets: Array[Dictionary] = []
var _cuts: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		push_error("LR103: " + what)

func _arm(lease: int, epoch: int = 4) -> Dictionary:
	return {"lease": lease, "epoch": epoch, "route": "dense_fog", "stock_scale": 666,
		"context": {"cap_fps": 120, "paced_goal_fps": 60, "display_hz": 120,
			"framebuffer": Vector2i(2340, 1080), "quality": 1, "adaptive": true, "policy_token": 92,
			"audio_enabled": true, "npc_simulation": true, "streaming": true, "fog_original": true,
			"physics_ticks_per_second": 60}}

func _phase(req: Dictionary, serial: int, scale: int, p95: int, p99: int,
		tails: Vector3i = Vector3i.ZERO) -> Dictionary:
	var at: int = 100000000 + serial * 4000000
	var end_at: int = at + 2500000
	return {"lease": req["lease"], "epoch": req["epoch"], "route": req["route"], "context": req["context"].duplicate(true),
		"window": serial, "begin": at, "end": end_at, "scale": scale,
		"complete": true, "foreground": true, "panel": false, "pace_confirmed": true,
		"timing_source": Observer.METRIC_SOURCE, "presentation_timing": false, "gpu_completion_timing": false,
		"draw_index_gaps": 0, "observed_goal_fps": req["context"]["paced_goal_fps"],
		"stats": {"duration_us": 2500000, "count": 130, "p95_us": p95, "p99_us": p99,
			"over_50ms": tails.x, "over_100ms": tails.y, "over_250ms": tails.z, "over_150pct_goal_budget": 4},
		"thermal": {"sample_us": end_at - 1500000, "status": 0, "headroom_milli": 410},
		"pss_peak": 710000000, "rss_peak": 860000000, "physics_us": 6200}

func _reserve(t: Trial, req: Dictionary, serial: int) -> void:
	var r: Dictionary = t.expect_window(req["lease"], req["epoch"], serial, true)
	_check(r["action"] == "await" and r["window"] == serial, "exact owner preregistration")

func _run() -> void:
	_trial_cases()
	_observer_cases()
	if _failed == 0:
		print("LR103_TRIAL_CONTRACT_SOURCE_FIXTURE_OK")
	quit(0 if _failed == 0 else 1)

func _trial_cases() -> void:
	var t := Trial.new()
	var req: Dictionary = _arm(11)
	_check(t.balanced_budget(Vector2i(2340,1080)) == Vector2i(600,666), "exact display arithmetic")
	_check(t.arm(req)["action"] == "hold", "default off")
	var wrong_profile: Dictionary = _arm(11)
	wrong_profile["context"]["quality"] = 0
	_check(t.arm(wrong_profile,true)["reason"] == "balanced_adaptive_opt_in_only", "reject Eco")
	wrong_profile["context"]["quality"] = 1
	wrong_profile["context"]["adaptive"] = false
	_check(t.arm(wrong_profile,true)["reason"] == "balanced_adaptive_opt_in_only", "reject manual")
	wrong_profile["context"]["adaptive"] = true
	wrong_profile["context"]["fog_original"] = false
	_check(t.arm(wrong_profile,true)["reason"] == "protected_render_or_simulation_profile_changed", "no fog changes")
	_check(t.arm(req,true)["reason"] == "capture_stock_a0", "explicit bounded opt-in")
	_check(t.observe(_phase(req,1,666,24000,29500),true)["action"] == "hold", "unreserved delivery")
	_reserve(t,req,1)
	_check(t.observe(_phase(req,1,666,24000,29500),true)["requested_scale_milli"] == 606, "single trial step")
	_reserve(t,req,2)
	var wrong: Dictionary = _phase(req,2,606,20000,24900)
	wrong["epoch"] += 1
	_check(t.observe(wrong,true)["action"] == "hold", "wrong surface epoch cannot consume current window")
	_check(t.interrupt_window("old",11,4,1)["action"] == "hold", "queued old interruption cannot cancel")
	var mid: Dictionary = _phase(req,2,606,20500,24500)
	var wrong_goal: Dictionary = mid.duplicate(true)
	wrong_goal["observed_goal_fps"] = 30
	_check(t.observe(wrong_goal,true)["action"] == "hold", "wrong budget goal does not consume reserved window")
	_check(t.observe(mid,true)["requested_scale_milli"] == 666, "restore suggestion only")
	_check(t.observe(mid,true)["action"] == "hold", "duplicate window")
	_reserve(t,req,3)
	_check(t.observe(_phase(req,3,666,24100,29000),true)["reason"] ==
			"matched_tail_gain_repeat_before_acceptance", "bounded matched evidence")
	_check(t.arm(req,true)["reason"] == "stale_lease_or_epoch", "closed lease cannot be reused")
	_check(t.arm(_arm(12,3),true)["reason"] == "stale_lease_or_epoch", "new lease cannot rewind epoch")
	req = _arm(12,5)
	_check(t.arm(req,true)["action"] == "await", "fresh lease/new epoch")
	_check(t.expect_window(12,5,3,true)["action"] == "hold", "serial cannot rewind under a new lease")
	_reserve(t,req,4)
	var swapped: Dictionary = _phase(req,4,666,24100,29000)
	swapped["context"]["framebuffer"] = Vector2i(1080,2340)
	var response: Dictionary = t.observe(swapped,true)
	_check(response["reason"] == "live_render_context_or_policy_changed" and response["window"] == 4
		and response["requested_scale_milli"] == 0, "render shape ABA releases without applying")
	_check(t.cancel(12,5)["action"] == "hold", "cancel cannot reapply retired settings")

	for n: int in [0,1]:
		req = _arm(13+n,5)
		var start: int = 5+2*n
		_check(t.arm(req,true)["action"] == "await", "arm severe-tail gate")
		_reserve(t,req,start)
		_check(t.observe(_phase(req,start,666,24200,34200,Vector3i(2,2*n,0)),true)["action"] ==
				"trial_hint", "lower p95 can still have severe-tail guard")
		_reserve(t,req,start+1)
		response = t.observe(_phase(req,start+1,606,20800,24000,Vector3i(1,1,n)),true)
		_check(response["reason"] == "intervention_severe_tail_no_automatic_raise" and
				response["requested_scale_milli"] == 0, "guard each severe rate before restore")

	req = _arm(15,5)
	_check(t.arm(req,true)["action"] == "await", "arm returned bracket control")
	_reserve(t,req,9)
	_check(t.observe(_phase(req,9,666,24200,34200,Vector3i(3,2,1)),true)["action"] == "trial_hint", "A0")
	_reserve(t,req,10)
	_check(t.observe(_phase(req,10,606,20800,24000,Vector3i(1,1,1)),true)["action"] == "restore_hint", "B")
	_reserve(t,req,11)
	response = t.observe(_phase(req,11,666,24300,34400,Vector3i(3,2,0)),true)
	_check(response["reason"] == "returned_bracket_severe_tail_gain_refused" and
			response["requested_scale_milli"] == 0, "A1 independently protects severe tail")
	req = _arm(16,6)
	_check(t.arm(req,true)["action"] == "await", "fresh exact window")
	_reserve(t,req,12)
	_check(t.interrupt_window("foreground_lost",16,6,12)["action"] == "release", "exact interruption retires advisory")
	_check(t.observe(_phase(req,12,666,24100,29000),true)["action"] == "hold", "retired result cannot replay")

func _observer_cases() -> void:
	var meter := Meter.new() # Detached fixture only. Never added to the native tree or project.
	var p := Observer.new()
	p.window_interrupted.connect(func(reason: String, lease: int, epoch: int, serial: int) -> void:
		_cuts.append([reason, lease, epoch, serial]))
	p.window_ready.connect(func(row: Dictionary) -> void:
		_packets.append(row))
	_check(not p.request(1,4,1,2000000,60,true), "observer without exact bound meter fails")
	_check(not p.bind(meter), "observer default off")
	_check(p.bind(meter,true), "exact detached stock fixture meter")
	_check(not p.request(1,4,1,2000000,60,true), "observer cannot start stock capture")
	meter.set_capture_enabled(true) # Harness acts as owner; observer never calls this.
	_check(p.request(1,4,1,2000000,60,true), "first exact tuple accepted")
	_check(not p.invalidate(1,4,2,"wrong serial"), "wrong serial cannot cancel")
	_check(p.invalidate(1,4,1,"old"), "exact serial interruption")
	_check(_cuts.size() == 1 and _cuts[0] == ["host_invalidated:old",1,4,1], "exact old tuple emitted")
	_check(not p.request(1,3,2,2000000,60,true), "older epoch cannot follow same lease")
	_check(p.request(1,5,2,2000000,60,true), "explicit authorized newer epoch is valid")
	_check(not p.invalidate(1,5,1,"stale"), "old serial cannot cancel new epoch window")
	meter.set_foreground(false)
	_check(_cuts.size() == 2 and _cuts[1] == ["foreground_lost_discard_entire_window",1,5,2], "foreground cancels exact tuple")
	_check(not p.request(2,6,3,2000000,60,true), "no capture during background")
	meter.set_foreground(true)
	_check(not p.request(2,4,3,2000000,60,true), "new lease cannot rewind context")
	_check(p.request(2,6,3,2000000,60,true), "foreground/new tuple")
	_check(not p.invalidate(2,6,2,"stale replay"), "previous serial cannot invalidate current window")
	var draw: int = 100
	var time_us: int = 3600000
	meter.frame_observed.emit(16.0,time_us,draw)
	for delta: int in [50000,50001,100000,100001,250000,250001]:
		time_us += delta
		draw += 1
		meter.frame_observed.emit(float(delta)/1000.0,time_us,draw)
	for i: int in range(80):
		time_us += 16000
		draw += 2 if i == 3 else 1 # One missing draw means incomplete, not a fabricated timing.
		meter.frame_observed.emit(16.0,time_us,draw)
	_check(_packets.size() == 1, "one bounded synthetic callback window")
	if _packets.size() == 1:
		var r: Dictionary = _packets[0]
		_check(r["window"] == 3 and r["epoch"] == 6 and r["lease"] == 2 and not r["complete"]
			and r["draw_index_gaps"] == 1 and r["observed_goal_fps"] == 60 and not r["presentation_timing"] and not r["gpu_completion_timing"],
			"tuple, draw gap and callback-only placement")
		_check(r["stats"]["over_50ms"] == 5 and r["stats"]["over_100ms"] == 3
			and r["stats"]["over_250ms"] == 1, "strict thresholds preserve long active callbacks")
	p.unbind()
	meter.free()

