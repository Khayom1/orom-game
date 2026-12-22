extends RefCounted
## Detached sampled output; not an engine/player/Control/AudioStream authority.
var ok: bool = false
var error: StringName = &""
var guard: StringName = &""
var model_id: StringName = &""
var gearbox: StringName = &""
var engine_rpm: float = 0.0
var shaft_rpm: float = 0.0 # Signed equivalent crank-side RPM; ratio included.
var drive_torque_nm: float = 0.0 # Signed total, frame average at driven wheels. Distribute once.
var crank_torque_nm: float = 0.0 # Instant net engine torque before transmission feedback.
var engine_load: float = 0.0 # Normalized resisted positive load at crank.
var clutch_slip: float = 0.0 # Signed effective crank minus transmission speed, rad/s.
var gear: int = 0
var range_selected: int = 0
var engine_running: bool = false
var stalled: bool = false
var limiter: bool = false
var engine_braking: bool = false
var shift_in_progress: bool = false
var converter_lock: float = 0.0
var audio_rpm_norm: float = 0.0
var audio_load: float = 0.0
var audio_overrun: float = 0.0
var coupling_torque_nm: float = 0.0 # Final substep signed crank reaction.
var converter_torque_ratio: float = 1.0 # Representative final substep turbine/pump multiplication.
