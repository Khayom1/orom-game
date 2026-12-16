extends "runtime/chassis/road_chassis_3d.gd"
## Detached LR129 fixture variant, not product: correct the parent's one zero-CoM
## velocity assumption only when the source axle protocol justifies a moved CoM.
## Parent tire forces, springs, damping, geometry and all coefficients are unchanged.

func _relative_velocity_at(state: PhysicsDirectBodyState3D, world_point: Vector3,
		collider: Object) -> Vector3:
	return super._relative_velocity_at(state, world_point, collider) 		- state.angular_velocity.cross(state.center_of_mass)
