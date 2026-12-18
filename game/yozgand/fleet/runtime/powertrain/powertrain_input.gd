extends RefCounted
## Positive means vehicle forward (-Z in chassis space), including when reversing.
## The body, brakes, tyres, traction and wheel normal load belong to the host.
var delta_s: float = 1.0 / 120.0
var throttle: float = 0.0
var service_brake: float = 0.0 # Selector interlock only. Host owns actual braking.
var wheel_rad_s: float = 0.0 # Share-weighted simultaneous driven-wheel speed.
var vehicle_speed_mps: float = 0.0 # Separate to reject direction changes with locked/spinning wheels.
var manual_gear: int = 0 # -1 reverse, 0 neutral, 1...forward speed count.
var clutch_engagement: float = 0.0 # 0 = open/pedal down; 1 = engaged/pedal up.
var automatic_range: int = 0 # -1 reverse, 0 neutral, 1 drive. No simulated parking pawl.
var ignition_on: bool = true
var starter: bool = false
var crank_parasitic_nm: float = 0.0 # Auxiliary crank demand only; never reflect tyre load here.
var combustion_derate: float = 1.0 # Host-supplied [0,1] condition/fuel enable multiplier.
