extends RigidBody3D
## Finite stones: the same body moves from ground to hand to water.
signal touched_water(at: Vector2, power: float)
signal disturbed(at: Vector3, loudness: float, kind: StringName)
const GRAVITY := 9.81
var held := false
var submerged := false
var skips := 0
var terrain_height: Callable
var water_height:Callable
var previous_height := 0.2
var previous_water_level:=0.0
var water_cooldown := 0.0
var settled_seconds := 0.0
var radius := 0.065

func _ready() -> void:
	add_to_group("orom_stone")
	mass = 0.14
	collision_layer = 8
	collision_mask = 1 | 4 | 8 | 16
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 3
	linear_damp = 0.08
	angular_damp = 0.55
	var material := PhysicsMaterial.new()
	material.friction = 0.85
	material.bounce = 0.16
	physics_material_override = material
	var collision := CollisionShape3D.new()
	# A sphere rolls every resting pebble downhill. This invisible flattened
	# convex hull has actual stable faces, matching the irregular scanned stone.
	var hull:=ConvexPolygonShape3D.new()
	var points:=PackedVector3Array()
	for ring in range(2):
		for side in range(8):
			var angle:=float(side)*TAU/8.0
			var size:=radius*(0.90 if ring==0 else 0.75)
			points.append(Vector3(cos(angle)*size,-0.04 if ring==0 else 0.035,sin(angle)*size*0.82))
	hull.points=points
	collision.shape = hull
	add_child(collision)
	body_entered.connect(_on_body_entered)
	previous_height = global_position.y
	previous_water_level=_water_level(global_position)
	sleeping=true

func _water_level(at:Vector3) -> float:
	return float(water_height.call(at.x,at.z)) if water_height.is_valid() else 0.0

func pick_up() -> void:
	held = true
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	submerged = false
	skips = 0
	water_cooldown = 0.0

func release(at: Transform3D, impulse_velocity: Vector3) -> void:
	global_transform = at
	held = false
	freeze = false
	sleeping = false
	collision_layer = 8
	collision_mask = 1 | 4 | 8 | 16
	linear_velocity = impulse_velocity
	angular_velocity = Vector3(3.1,1.4,6.8) if impulse_velocity.length() > 3.0 else Vector3(0.2,0.1,0.3)
	previous_height = global_position.y
	previous_water_level=_water_level(global_position)
	submerged=is_finite(previous_water_level) and global_position.y<previous_water_level-.035
	settled_seconds = 0.0
	disturbed.emit(global_position,minf(impulse_velocity.length()*0.045,0.65),&"throw" if impulse_velocity.length()>3 else &"place")

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if held:
		return
	water_cooldown = maxf(0.0,water_cooldown-state.step)
	var at := state.transform.origin
	var bottom: float = terrain_height.call(at.x,at.z) if terrain_height.is_valid() else -3.0
	var level:=_water_level(at)
	var old_level:=previous_water_level if is_finite(previous_water_level) else level
	if not is_finite(level) or at.y>level+.08:submerged=false
	if is_finite(level) and bottom<level-.1 and at.y<=level+.035 and (previous_height>old_level+.035 or not is_finite(previous_water_level)) and state.linear_velocity.y<0.0 and water_cooldown<=0.0:
		var horizontal := Vector2(state.linear_velocity.x,state.linear_velocity.z).length()
		var fall_speed := absf(state.linear_velocity.y)
		touched_water.emit(Vector2(at.x,at.z),clampf((horizontal+fall_speed)*0.055,0.15,0.95))
		disturbed.emit(at,clampf((horizontal+fall_speed)*0.03,0.1,0.65),&"splash")
		if skips < 3 and horizontal > 4.2 and fall_speed/maxf(horizontal,0.1) < 0.48:
			skips += 1
			state.linear_velocity = Vector3(state.linear_velocity.x*0.70,clampf(fall_speed*0.5,0.7,1.8),state.linear_velocity.z*0.70)
			var t := state.transform
			t.origin.y = level+0.045
			state.transform = t
			water_cooldown = 0.08
		else:
			submerged = true
			state.linear_velocity *= 0.26
	if submerged:
		state.linear_velocity = state.linear_velocity.lerp(Vector3(0,-0.42,0),minf(state.step*3.5,1.0))
		state.angular_velocity *= 0.96
	previous_height = state.transform.origin.y
	previous_water_level=level
	settled_seconds = settled_seconds+state.step if state.linear_velocity.length_squared()<0.01 else 0.0
	if settled_seconds > 3.0:
		sleeping = true

func _on_body_entered(body: Node) -> void:
	if held or linear_velocity.length() < 1.5:
		return
	if body.is_in_group("orom_human") or body.is_in_group("orom_bird"):
		disturbed.emit(global_position,0.9,&"threat")
	else:
		disturbed.emit(global_position,minf(linear_velocity.length()*0.05,0.65),&"impact")
