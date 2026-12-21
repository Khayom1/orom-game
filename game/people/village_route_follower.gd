extends RefCounted
## Optional public approach beyond the existing 78-m loop. Source waypoints:
## qa/settlement_routes/dehbaland_shoulder_evidence.json at 8bd2b49;
## only the checked public shoulder, no route into or link to a real house.
const Gate = preload("village_home_verge.gd")
const ROAD := [
	Vector2(-256.0,348.78),
	Vector2(-321.88,378.0),
	Vector2(-390.26,408.49),
	Vector2(-395.12,411.25),
	Vector2(-398.38,412.72),
	Vector2(-401.4,414.06),
	Vector2(-406.9,415.86),
	Vector2(-428.95,425.68),
	Vector2(-430.24,426.17),
	Vector2(-430.16,431.28),
	Vector2(-429.51,433.4),
	Vector2(-406.0,490.86),
	Vector2(-381.15,551.4),
	Vector2(-379.49,554.03),
	Vector2(-363.29,547.56),
	Vector2(-296.4,520.86),
	Vector2(-232.69,495.4),
	Vector2(-203.72,483.57)
]
const WAIT_EDGE := 8 # original survey index 17, near shoulder
const CLEAR_EDGE := 9 # original survey index 18, far shoulder
const MAX_FOLLOWED := 2
const WATCH_START_M := 13.
const WATCH_CONTINUE_M := 27.
const CHUNK_M := 18.
var actors:={}
var gate:=Gate.new()
var history:={}
var finished:=0
var released:=0
var crossings:=0

func clear()->void:
	actors.clear();gate.clear();history.clear()

func seen(d:Node3D,a:CharacterBody3D,range_m:float)->bool:
	if not is_instance_valid(d.session) or not is_instance_valid(d.session.visit_controls) or d.session.visit_controls.vehicle_mode:return false
	if d.player.global_position.distance_squared_to(a.global_position)>range_m*range_m:return false
	var cam:=d.get_viewport().get_camera_3d()
	if not is_instance_valid(cam) or not d._watched(a.global_position):return false
	var ray:=PhysicsRayQueryParameters3D.create(cam.global_position,a.global_position+Vector3.UP,1|16)
	return d.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _points(d:Node3D,edge:int,travel:float,last:float)->PackedVector3Array:
	var start:Vector2=ROAD[edge];var end:Vector2=ROAD[edge+1]
	var length:=start.distance_to(end)
	var result:=PackedVector3Array()
	var steps:=maxi(ceili((last-travel)/1.45),1)
	for i in range(1,steps+1):
		var v:=start.lerp(end,lerpf(travel,last,float(i)/float(steps))/length)
		var feet:Vector3=d.foot(Vector3(v.x,0.,v.y))
		if not feet.is_finite():return PackedVector3Array()
		result.append(feet)
	return result

func _next(d:Node3D,a:CharacterBody3D,r:Dictionary,now:float)->bool:
	var edge:int=r.edge
	var end:Vector2=ROAD[edge+1]
	var length:float=ROAD[edge].distance_to(end)
	var cross:=edge==WAIT_EDGE
	if cross:
		if a.speaking>0. or not gate.clear_between(d,ROAD[WAIT_EDGE],ROAD[CLEAR_EDGE],now):return false
	var last:float=length if cross else minf(length,float(r.travel)+CHUNK_M)
	var points:=_points(d,edge,r.travel,last)
	if points.is_empty():return false
	r.crossing=cross;r.travel=last
	a.follow_once(points);a.crossing_lock=cross
	if cross:a.set_meta(&"crossing_public_road",true)
	if length-last<.01:r.edge+=1;r.travel=0.
	return true

func begin(d:Node3D,a:CharacterBody3D,id:String,now:float)->bool:
	if actors.size()>=MAX_FOLLOWED or not seen(d,a,WATCH_START_M):return false
	var r:={"edge":0,"travel":0.,"crossing":false,"ended":false,"follow_miss":0.}
	if not _next(d,a,r,now):return false
	actors[id]=r;history[id]="on_public_verge"
	a.activity="village_public_walk";a.set_meta(&"activity",a.activity)
	return true

## Returns true only after the follow is no longer needed and hidden/out of
## range. Moving to another street never triggers spawning a new follower.
func update(d:Node3D,a:CharacterBody3D,id:String,dt:float,now:float)->bool:
	var r:Dictionary=actors[id]
	if a.guided_arrived and r.crossing:
		r.crossing=false;crossings+=1
		a.crossing_lock=false;a.remove_meta(&"crossing_public_road")
	var observed:=seen(d,a,WATCH_CONTINUE_M)
	r.follow_miss=0. if observed else float(r.follow_miss)+dt
	var gap:float=d.player.global_position.distance_to(a.global_position)
	if not r.crossing and r.follow_miss>=2.4 and (gap>36. or not d._watched(a.global_position)):
		actors.erase(id);released+=1;return true
	if not a.guided_arrived:return false
	if r.edge>=ROAD.size()-1:
		if not r.ended:finished+=1;r.ended=true;history[id]="at_public_marker_verge"
		# Only stand on the checked verge. No scene change, fence shortcut,
		# private-lot continuation, or disappearing while directly watched.
		return false
	if observed:_next(d,a,r,now)
	return false

func forget(id:String)->void:actors.erase(id)
