extends "res://vehicle_body.gd"
## Drives the reviewed body using the ordinary parked command, not by imposing
## a pose, velocity, sleep, contact force or transform on the tested chassis.
var harness: SceneTree
var calls := 0

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
 var called := calls
 calls+=1
 set_driver(0.0,0.0,0.0,true,0.0)
 super(state)
 harness.capture_current(self,state,called)
