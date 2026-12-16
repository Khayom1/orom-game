extends RefCounted
## Passive LR-103 observer for a later explicitly approved runtime.
## Does not enable the stock meter, change its HUD, touch an app file, or poll Android.
signal window_ready(packet: Dictionary)
signal window_interrupted(reason: String, lease: int, epoch: int, serial: int)

const METER_PATH := "res://game/performance_meter.gd"
const STOCK_METER := preload("res://game/performance_meter.gd")
const METRIC_SOURCE := "monotonic_rendering_server_frame_post_draw"
const MAX_WINDOW := 2147483647
const MAX_INTERVALS := 4000
const MIN_US := 2000000
const MAX_TARGET_US := 20000000
const CAPTURE_LIMIT_US := 30000000

var _meter: CanvasLayer
var _lease: int = 0
var _epoch: int = 0
var _window: int = 0
var _last_window: int = 0
var _last_lease: int = 0
var _last_epoch: int = 0
var _previous_usec: int = -1
var _previous_draw: int = -1
var _first: int = -1
var _sum: int = 0
var _gaps: int = 0
var _goal: int = 0
var _target: int = 0
var _raw := PackedInt64Array()

func bind(source: CanvasLayer, approved: bool = false) -> bool:
	if not approved or not is_instance_valid(source) or is_instance_valid(_meter):
		return false
	var script: Script = source.get_script()
	if script != STOCK_METER or script.resource_path != METER_PATH or not source.has_signal(&"frame_observed") \
			or not source.has_signal(&"foreground_changed"):
		return false
	_meter = source
	_meter.connect(&"frame_observed", _seen)
	_meter.connect(&"foreground_changed", _foreground)
	return true

func unbind() -> void:
	if is_instance_valid(_meter):
		if _meter.is_connected(&"frame_observed", _seen):
			_meter.disconnect(&"frame_observed", _seen)
		if _meter.is_connected(&"foreground_changed", _foreground):
			_meter.disconnect(&"foreground_changed", _foreground)
	_meter = null
	_stop("observer_unbound")

func request(lease: int, epoch: int, serial: int, target_us: int, goal: int, approved: bool = false) -> bool:
	if not approved or not is_instance_valid(_meter) or _window != 0 \
			or lease < 1 or lease > MAX_WINDOW or epoch < 1 or epoch > MAX_WINDOW \
			or serial <= _last_window or serial > MAX_WINDOW or lease < _last_lease or epoch < _last_epoch \
			or target_us < MIN_US or target_us > MAX_TARGET_US or goal not in [30, 60, 120]:
		return false
	# Exact stock properties are observations only; never force the meter/HUD or capture on.
	if _meter.get("foreground") != true or (_meter.get("enabled") != true and _meter.get("capture_enabled") != true):
		return false
	_window = serial
	_last_window = serial
	_last_lease = lease
	_last_epoch = epoch
	_lease = lease
	_epoch = epoch
	_goal = goal
	_target = target_us
	_previous_usec = -1
	_previous_draw = -1
	_first = -1
	_sum = 0
	_gaps = 0
	_raw.clear()
	return true

func invalidate(lease: int, epoch: int, serial: int, reason: String) -> bool:
	if _window == 0 or lease != _lease or epoch != _epoch or serial != _window:
		return false
	_stop("host_invalidated:" + reason.left(36))
	return true

func _stop(reason: String) -> void:
	if _window == 0:
		return
	var old_lease: int = _lease
	var old_epoch: int = _epoch
	var old_window: int = _window
	_window = 0
	_raw.clear()
	window_interrupted.emit(reason, old_lease, old_epoch, old_window)

func _foreground(active: bool) -> void:
	if not active:
		_stop("foreground_lost_discard_entire_window")

func _seen(meter_interval_ms: float, tick: int, draw: int) -> void:
	if _window == 0:
		return
	if not is_finite(meter_interval_ms) or tick < 0 or draw < 0:
		_stop("malformed_meter_record")
		return
	if _previous_usec == -1:
		_previous_usec = tick
		_previous_draw = draw
		_first = tick
		return
	var delta: int = tick - _previous_usec
	if delta < 1000 or delta > 10000000 or draw <= _previous_draw \
			or absf(meter_interval_ms * 1000.0 - float(delta)) > 3.0:
		_stop("non_continuous_monotonic_meter")
		return
	_gaps += maxi(0, draw - _previous_draw - 1)
	_previous_usec = tick
	_previous_draw = draw
	_sum += delta
	_raw.append(delta) # Keep active long frames. Clocks, not clipping, decide validity.
	if _sum > CAPTURE_LIMIT_US or _raw.size() >= MAX_INTERVALS:
		_stop("bounded_capture_limit")
	elif _sum >= _target:
		_emit_window()

func _emit_window() -> void:
	var sorted: PackedInt64Array = _raw.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var count50: int = 0
	var count100: int = 0
	var count250: int = 0
	var count_budget: int = 0
	for us: int in sorted:
		count50 += int(us > 50000)
		count100 += int(us > 100000)
		count250 += int(us > 250000)
		count_budget += int(us * _goal > 1500000)
	var stats: Dictionary = {"count": n, "duration_us": _sum,
		"p95_us": sorted[ceili(n * 0.95) - 1], "p99_us": sorted[ceili(n * 0.99) - 1],
		"over_50ms": count50, "over_100ms": count100, "over_250ms": count250, "over_150pct_goal_budget": count_budget}
	var packet: Dictionary = {"lease": _lease, "epoch": _epoch, "window": _window,
		"begin": _first, "end": _previous_usec, "stats": stats, "observed_goal_fps": _goal,
		"raw_interval_us": _raw.duplicate(), "draw_index_gaps": _gaps,
		"complete": _gaps == 0 and n >= 40, "timing_source": METRIC_SOURCE,
		"presentation_timing": false, "gpu_completion_timing": false}
	_window = 0
	_raw.clear()
	window_ready.emit(packet)

static func _optional_metric(key: Performance.Monitor) -> Variant:
	var observed: float = Performance.get_monitor(key)
	return observed if is_finite(observed) and observed > 0.0 else null

static func sample_engine_counters() -> Dictionary:
	# Caller may sample at a low cadence after separately opting in.
	# Debug/static, backend counters, and actual Android process memory differ.
	return {"observed_us": Time.get_ticks_usec(),
		"physics_seconds": _optional_metric(Performance.TIME_PHYSICS_PROCESS),
		"draw_calls": _optional_metric(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": _optional_metric(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"engine_static_bytes": _optional_metric(Performance.MEMORY_STATIC),
		"renderer_video_bytes": _optional_metric(Performance.RENDER_VIDEO_MEM_USED),
		"process_rss_bytes": null, "process_pss_bytes": null, "thermal": null,
		"process_or_device_memory_measured": false}

