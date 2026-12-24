extends "res://game/npc.gd"
## Reuse the collision capsule, locomotion, animations and bounded detour
## planner. Only the destination policy differs from the archived coast NPC.
var itinerary:Array[Vector3]=[]
var completed_legs:=0
var _homeward:=false
var _leave_at:=-1
var trip_day:=-1
var finished:=false

func _ready()->void:
	super()
	remove_meta("interaction_label")
	begin_visit(trip_day)

func allows_detour(at:Vector3)->bool:
	return ecosystem.outside_lane(at)

func begin_visit(day:int)->void:
	trip_day=day;finished=false;_homeward=false;_leave_at=-1
	_new_leg()

func _decide()->void:
	if finished or not route.is_empty() or not is_on_floor() or not _arrived():return
	var now:int=ecosystem.minute()
	if now<0:return
	if _leave_at<0:
		completed_legs+=1
		if _homeward:
			finished=true;state="rest";set_meta(&"district_intent",&"inside_home");return
		_leave_at=now+24;state="view"
		set_meta(&"district_intent",&"visiting_neighbour")
	elif now>=_leave_at:leave_visit()

func visiting()->bool:return not finished and _leave_at>=0 and not _homeward
func leave_minute()->int:return _leave_at
func leave_visit()->void:
	if not visiting():return
	_homeward=true;_new_leg()

func _arrived()->bool:
	return Vector2(destination.x,destination.z).distance_squared_to(Vector2(global_position.x,global_position.z))<.38*.38 and absf(destination.y-global_position.y)<.45

func _new_leg()->void:
	obstacle_steering.reset();_leave_at=-1
	route.assign(itinerary)
	if _homeward:route.reverse()
	route.pop_front()
	destination=route.back();state="walk";state_age=0.
	set_meta(&"district_intent",&"return_home" if _homeward else &"visit_neighbour")
