extends RefCounted

const LIFETIME: float = 6.0
const SPEED: float = 1.45
var position: Vector2
var age: float = 100.0
var strength: float = 0.0

func start(at: Vector2, power: float) -> void:
	position = at
	age = 0.0
	strength = clampf(power, 0.0, 1.0)

func advance(delta: float) -> void:
	age = minf(age + maxf(delta, 0.0), 100.0)

func shader_data() -> Vector4:
	return Vector4(position.x, position.y, age, strength if age < LIFETIME else 0.0)
