extends RefCounted

const PERIOD_TICKS := 240
const MAX_AMPLITUDE_M := 0.16
const DIRECTION := Vector2(0.8, 0.6)
const PROFILE := {
	"mountain_juniper": {"amplitude": 0.15, "height": 3.06, "offset": 0.0},
	"sage_scrub": {"amplitude": 0.045, "height": 0.48, "offset": 0.125},
	"alpine_cushion": {"amplitude": 0.012, "height": 0.21, "offset": 0.375},
}

static func phase_at(tick: int) -> float:
	return float(posmod(tick, PERIOD_TICKS)) / float(PERIOD_TICKS)

static func sway(tick: int, species: String) -> float:
	var profile: Dictionary = PROFILE[species]
	return sin(TAU * (phase_at(tick) + float(profile.offset))) * clampf(float(profile.amplitude), 0.0, MAX_AMPLITUDE_M)

static func displaced(point: Vector3, weight: float, tick: int, species: String) -> Vector3:
	var w := clampf(weight, 0.0, 1.0)
	var distance := sway(tick, species) * w * w
	return point + Vector3(DIRECTION.x * distance, 0.0, DIRECTION.y * distance)

static func corrected_normal(normal: Vector3, weight: float, tick: int, species: String) -> Vector3:
	var w := clampf(weight, 0.0, 1.0)
	var inverse_height := clampf(1.0 / float(PROFILE[species].height), 0.0, 5.0)
	var shear := 2.0 * w * sway(tick, species) * inverse_height
	return Vector3(normal.x, normal.y - shear * DIRECTION.dot(Vector2(normal.x, normal.z)), normal.z).normalized()
