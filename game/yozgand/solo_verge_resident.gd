extends "res://game/npc.gd"
## Reuse the collision capsule, locomotion, animations and bounded detour
## planner. Only the destination policy differs from the archived coast NPC.
var itinerary:Array[Vector3]=[]
var completed_legs:=0
var _homeward:=false
var _leave_at:=0.0

func _ready()->void:
	super()
	# This rollout is just movement. Do not advertise unimplemented dialogue.
	remove_meta("interaction_label")
	_new_leg()

func _decide()->void:
	if not route.is_empty():return
	if not is_on_floor() or not _arrived():return
	if _leave_at==0.0:
		completed_legs+=1
		_leave_at=state_age+1.4
	if state_age>=_leave_at:
		_homeward=not _homeward
		_new_leg()

func _arrived()->bool:
	return Vector2(destination.x,destination.z).distance_squared_to(Vector2(global_position.x,global_position.z))<.38*.38

func _new_leg()->void:
	obstacle_steering.reset()
	_leave_at=0.
	route.assign(itinerary)
	if _homeward:route.reverse()
	route.pop_front() # Leaving the point where the body already stands.
	destination=route.back()
