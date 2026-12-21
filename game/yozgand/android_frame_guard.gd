extends RefCounted
## Session-local visual budget. Measure monotonic wall intervals, not the game
## (physics/time-scaled) delta or a one-second rounded FPS number.
## This is a guard, NOT proof of display/GPU time or a device-wide 30 FPS floor.
const WARMUP_US := 4_000_000
const WINDOW_US := 2_000_000
const SLOW_US := 34_000 # allow pacing jitter at a clean 30 Hz
const RECOVERY_US := 26_000
var level := 0
var _view: SubViewport
var _sun: DirectionalLight3D
var _base_lod := 1.0
var _ultra_msaa := false
var _base_distance := 64.0
var _base_mode := DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
var _prev := -1
var _eligible_after := 0
var _elapsed := 0
var _count := 0
var _slow := 0
var _bad := 0
var _good := 0

func setup(view: SubViewport, sun: DirectionalLight3D) -> void:
	_view = view
	_sun = sun
	_base_lod = view.mesh_lod_threshold
	_ultra_msaa = view.get_meta(&"orom_ultra",false)
	if is_instance_valid(sun):
		_base_distance = sun.directional_shadow_max_distance
		_base_mode = sun.directional_shadow_mode

func interrupt() -> void:
	_prev = -1
	_elapsed = 0
	_count = 0
	_slow = 0
	_good = 0
	_bad = 0

func observe(now: int) -> void:
	if _prev == -1 or now <= _prev:
		interrupt()
		_prev = now
		_eligible_after = now + WARMUP_US
		return
	var dt := now - _prev
	_prev = now
	if now < _eligible_after: return
	# A single loading/staging hitch must not masquerade as an entire
	# measurement window. Still count successive very slow frames as load.
	_elapsed += mini(dt, 250_000)
	_count += 1
	if dt > SLOW_US: _slow += 1
	if _elapsed < WINDOW_US: return
	# Either the majority miss budget consistently, or a mixed 16/50 ms
	# cadence misses frequently AND its net cadence is below target.
	var pressure := _slow * 2 >= _count or (_elapsed > SLOW_US * _count and _slow * 5 >= _count)
	var room := _elapsed < RECOVERY_US * _count and _slow * 20 <= _count
	_bad = _bad + 1 if pressure else 0
	_good = _good + 1 if room else 0
	_elapsed = 0
	_count = 0
	_slow = 0
	if _bad >= 2 and level < 2:
		_set_level(level + 1)
	elif _good >= 6 and level > 0:
		_set_level(level - 1)

func _set_level(next: int) -> void:
	level = next
	if _view.has_meta(&"orom_breeze_bank"):
		var link:WeakRef=_view.get_meta(&"orom_breeze_bank")
		var bank:Node=link.get_ref()
		if is_instance_valid(bank):bank.configure_canopy(int(_view.get_meta(&"orom_breeze_quality",0)),level)
	_good = 0
	_bad = 0
	# Larger pixel error picks the already-authored distant mesh LOD earlier;
	# no new draws or scale/HUD changes. Canopy drops to its stock material at level 2.
	_view.mesh_lod_threshold = _base_lod * [1.0, 1.5, 2.25][level]
	# A rare, session-only buffer switch (after sustained load, never each frame).
	# Release multisample bandwidth before touching the native image/HUD.
	apply_sample_budget()
	if is_instance_valid(_sun):
		_sun.directional_shadow_max_distance = _base_distance * [1.0, 0.80, 0.60][level]
		# Only simplify four cascades; don't enable shadows or turn them off,
		# so day/night switching and assets with authored shadow state still win.
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if level > 0 and _base_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS else _base_mode


func apply_sample_budget() -> void:
	if not _ultra_msaa: return
	var aa:Viewport.MSAA = _view.get_meta(&"orom_ultra_target_aa",Viewport.MSAA_DISABLED) if level==0 else Viewport.MSAA_DISABLED
	if _view.msaa_3d!=aa:_view.msaa_3d=aa
