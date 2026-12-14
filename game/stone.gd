extends Node3D

signal touched_water(at: Vector2, power: float)
const GRAVITY: float = 9.81
var velocity: Vector3
var bounced: bool = false
var life: float = 0.0
var sinking: bool = false

func _physics_process(delta: float) -> void:
	life += delta
	if life > 7.0:
		queue_free()
		return
	if sinking:
		position += velocity * delta
		velocity = velocity.lerp(Vector3(0.0, -0.24, 0.0), minf(1.0, delta * 4.0))
		if position.y < -0.6:
			queue_free()
		return
	var previous: Vector3 = position
	velocity.y -= GRAVITY * delta
	position += velocity * delta
	rotate_x(delta * 2.4)
	if previous.y >= 0.025 and position.y < 0.025 and velocity.y < 0.0:
		var fraction: float = (previous.y - 0.025) / maxf(previous.y - position.y, 0.0001)
		position = previous.lerp(position, fraction)
		touched_water.emit(Vector2(position.x, position.z), 0.85 if not bounced else 0.36)
		if not bounced and Vector2(velocity.x, velocity.z).length() > 2.3:
			bounced = true
			velocity = Vector3(velocity.x * 0.46, minf(-velocity.y * 0.23, 1.1), velocity.z * 0.46)
		else:
			sinking = true
			velocity *= 0.15
