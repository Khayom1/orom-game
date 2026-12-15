extends "res://game/vehicle_door.gd"
## A utility pickup lowers its load gate about the bottom edge, unlike an SUV.
func setup(owner_vehicle: RigidBody3D, seat: int, assembly: StringName, pivot: Vector3, art: Node3D = null) -> void:
	super.setup(owner_vehicle,seat,assembly,pivot,art)
	if kind==&"tailgate":
		axis=Vector3.RIGHT
		hinge_angle=PI*.5
		handle_local=Vector3(0,.395,.070)
		panel_size=Vector3(1.82,.49,.075)
		panel_center=Vector3(0,.245,0)
		(collider.shape as BoxShape3D).size=panel_size
		collider.position=panel_center

