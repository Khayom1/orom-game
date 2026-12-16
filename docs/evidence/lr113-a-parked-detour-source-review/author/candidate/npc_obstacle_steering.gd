extends RefCounted
## A bounded local detour for an existing, owned route. Physics remains the
## authority: this helper only supplies ordinary walking waypoints/velocity.
## Temporary obstruction never releases furniture or chooses another activity.
const CELL:=.75
const HALF:=12
const SIDE:=HALF*2+1
const CELLS:=SIDE*SIDE
const MAX_LOCAL_PATH:=96
const MAX_SAVED_ROUTE:=256
const MAX_ACTIVE:=3
const MAX_QUERIES_PER_FRAME:=48
const CELLS_PER_TICK:=8
const SOFT_WORK_USEC:=1800
const MAX_FLOOR_SLIDES:=8
# A short publish-time recheck only. Oversized paths wait for current passage.
const MAX_COMMIT_SUPPORT_POINTS:=24
const MAX_COMMIT_SEGMENTS:=8
const MAX_COMMIT_ORIGIN_DRIFT:=.055
const MAX_COMMIT_FLOOR_DRIFT:=.055
static var _frame:=-1
static var _frame_queries:=0
static var _frame_work_usec:=0
static var _peak_frame_queries:=0
static var _peak_active_jobs:=0
static var _jobs:Array[WeakRef]=[]

var waiting:=false
var searches:=0
var detours:=0
var failed_searches:=0
var cancellations:=0
var physics_queries:=0
var max_slice_usec:=0
var waiting_seconds:=0.0
var _preserve_goal:=false
var _saved_goal:=Vector3.ZERO
var _saved_state:=""
var _probe_timer:=0.0
var _retry:=0.0
var _blocked_age:=0.0
var _phase:=""
var _origin:=Vector3.ZERO
var _cursor:=0
var _grid:AStarGrid2D
var _heights:=PackedFloat32Array()
var _original:Array[Vector3]=[]
var _path:Array[Vector3]=[]
var _path_cells:Array[Vector2i]=[]
var _edge:=0
var _goal_index:=-1
var _goal_cell:=Vector2i.ZERO
var _attempts:=0
var _excluded:Array[RID]=[]
var _shape:CapsuleShape3D
var _sweep_shape:CapsuleShape3D
var _motion_result:=PhysicsTestMotionResult3D.new()
var _motion_parameters:=PhysicsTestMotionParameters3D.new()
var _query:PhysicsShapeQueryParameters3D
var _slice_start:=0
var _clock:=0.0
var _actor_ref:WeakRef
var _last_tick:=-1
var _local_waypoints:=0
var _job_world:World3D
var _job_tree:SceneTree
var _job_owner:Node
var _job_rid:=RID()
var _candidate:Array[Vector3]=[]
var _candidate_local:=0

func reset()->void:
	_cancel()
	waiting=false;_preserve_goal=false;_blocked_age=0.0;_retry=0.0
	_probe_timer=0.0;_local_waypoints=0

func waypoint_tolerance(actor:Node3D)->float:
	# A validated local corner cannot be cut by the ordinary 28 cm route
	# tolerance: that can place the real capsule back inside the obstacle.
	return .055 if _local_waypoints>0 and retains_goal(actor) else .28

func waypoint_reached()->void:
	_local_waypoints=maxi(0,_local_waypoints-1)

func retains_goal(actor:Node3D)->bool:
	return _preserve_goal and not actor.route.is_empty() and actor.destination.distance_squared_to(_saved_goal)<.0001 and actor.state==_saved_state

func steer(actor:CharacterBody3D,delta:float,direction:Vector3,speed:float,final_seat_distance:float)->Vector3:
	var started:=Time.get_ticks_usec()
	var before_detours:=detours
	_slice_start=started
	_clock+=delta
	_refresh_budget()
	if _last_tick>=0 and Engine.get_physics_frames()-_last_tick>2 and not _phase.is_empty():
		# Driver ownership, a remote replica or an unloaded simulation can pause
		# this actor. Resume with live collision data, never a stale partial grid.
		cancellations+=1;_cancel();_probe_timer=0.0;_retry=0.0
	_last_tick=Engine.get_physics_frames()
	if actor.route.is_empty() or actor.swimming or actor.swim_motion.weight>.01 or bool(actor.get_meta("npc_driving",false)) or bool(actor.get_meta("npc_trip_active",false)) or not actor.is_on_floor() or (final_seat_distance>=0.0 and final_seat_distance<.55):
		reset();_finish_slice(started);return direction
	if _preserve_goal and (actor.destination.distance_squared_to(_saved_goal)>.0001 or actor.state!=_saved_state):reset()
	if direction.length_squared()<.01 and not waiting:
		_finish_slice(started);return direction
	_prepare_query(actor)
	_probe_timer-=delta;_retry=maxf(0.0,_retry-delta)
	if _probe_timer<=0.0 and _reserve_queries(1):
		# Stagger actors without global navigation rebakes or per-frame scans.
		_probe_timer=.14+float(absi(actor.actor_id.hash())%7)*.009
		var target:Vector3=actor.route[0]-actor.global_position
		target.y=0.0
		var heading:=direction.normalized() if direction.length_squared()>.01 else target.normalized()
		var horizon:=minf(target.length(),maxf(.82,speed*.72+.25))
		var end:=actor.global_position+heading*horizon
		end.y=float(actor.ecosystem.ground(end.x,end.z))
		var clearance:=_cast_clear(actor,actor.global_position,end)
		if clearance<0:
			_probe_timer=0.0;_finish_slice(started);return Vector3.ZERO if waiting else direction
		var blocked:=clearance==0
		# A real low contact/edge may stop the body's full capsule before the
		# raised planning clearance sees it. Preserve that physical evidence.
		blocked=blocked or actor._blocked_seconds>.48
		if blocked:
			waiting=true
			if not _preserve_goal:
				_preserve_goal=true;_saved_goal=actor.destination;_saved_state=actor.state
		else:
			waiting=false;_blocked_age=0.0
			if not _phase.is_empty():cancellations+=1;_cancel()
	if waiting:
		waiting_seconds+=delta;_blocked_age+=delta
		if _phase.is_empty() and _blocked_age>.30 and _retry<=0.0 and _slot_available():_begin(actor)
		if not _phase.is_empty():_advance(actor)
	var result:=Vector3.ZERO if waiting else direction
	if not waiting and detours!=before_detours and not actor.route.is_empty():
		result=actor.route[0]-actor.global_position;result.y=0.0;result=result.normalized()
	_finish_slice(started)
	return result

func _refresh_budget()->void:
	var frame:=Engine.get_physics_frames()
	if frame!=_frame:
		_frame=frame;_frame_queries=0;_frame_work_usec=0

func _reserve_queries(count:int)->bool:
	if _frame_queries+count>MAX_QUERIES_PER_FRAME or _frame_work_usec+Time.get_ticks_usec()-_slice_start>=SOFT_WORK_USEC:return false
	_frame_queries+=count
	_peak_frame_queries=maxi(_peak_frame_queries,_frame_queries)
	return true

func _finish_slice(started:int)->void:
	var elapsed:=Time.get_ticks_usec()-started
	max_slice_usec=maxi(max_slice_usec,elapsed)
	_frame_work_usec+=elapsed

func _prepare_query(actor:CharacterBody3D)->void:
	if _shape==null:
		_shape=CapsuleShape3D.new();_shape.radius=.33;_shape.height=1.58
		_sweep_shape=CapsuleShape3D.new();_sweep_shape.radius=.30;_sweep_shape.height=1.58
		_query=PhysicsShapeQueryParameters3D.new();_query.shape=_shape
	_excluded.assign([actor.get_rid()])
	# These are the resident's actual requestable walking doors. Their physical
	# leaves still collide while opening; other vehicle panels remain obstacles.
	if actor.ecosystem.lodges!=null:
		for door in actor.ecosystem.lodges.doors:
			if is_instance_valid(door.leaf):_excluded.append(door.leaf.get_rid())
	_query.exclude=_excluded
	_query.collision_mask=actor.collision_mask
	# The same query-only exclusions apply to the unchanged real body shapes.
	# A walking door may be planned through, but move_and_slide still collides
	# with its leaf until the normal passage request physically opens it.
	_motion_parameters.exclude_bodies=_excluded
	_motion_parameters.margin=.001;_motion_parameters.max_collisions=6

func _cast_clear(actor:CharacterBody3D,from:Vector3,to:Vector3)->int:
	if not from.is_finite() or not to.is_finite() or absf(from.y-to.y)>maxf(.32,Vector2(to.x-from.x,to.z-from.z).length()*.68):return 0
	_query.shape=_sweep_shape;_query.margin=0.0
	_query.transform=Transform3D(Basis.IDENTITY,from+Vector3.UP*.90)
	_query.motion=to-from
	physics_queries+=1
	var fractions:=actor.get_world_3d().direct_space_state.cast_motion(_query)
	if fractions.size()!=2 or fractions[0]<.999:return 0
	# The raised planner clearance alone misses ankle-high props. Query the
	# actor's unchanged full body too, using its real shapes/masks/exceptions.
	# Simulate only bounded floor slides; these tests never move the body.
	# Test the same foot origin as movement. An artificial 8 mm lift changes
	# the rounded capsule contact at an 11 cm curb from a wall into a slope.
	var transform:=Transform3D(actor.global_basis,from)
	# Follow the measured support grade. Flattening this vector falsely treats
	# the curved, walkable lodge ramp as a wall during a metre-long lookahead.
	var motion:=to-from
	for slide in MAX_FLOOR_SLIDES:
		if motion.length_squared()<.000009:return 1
		if not _reserve_queries(1):return -1
		physics_queries+=1
		_motion_parameters.from=transform;_motion_parameters.motion=motion
		if not PhysicsServer3D.body_test_motion(actor.get_rid(),_motion_parameters,_motion_result):return 1
		var floor_normal:=Vector3.UP
		for index in _motion_result.get_collision_count():
			var normal:=_motion_result.get_collision_normal(index)
			if normal.y<cos(actor.floor_max_angle):return 0
			floor_normal=normal
		transform.origin+=_motion_result.get_travel()+floor_normal*.001
		motion=_motion_result.get_remainder().slide(floor_normal)
	return 0

func _slot_available()->bool:
	var current:Array[WeakRef]=[]
	for entry in _jobs:
		var job:RefCounted=entry.get_ref()
		if job==null or job._phase.is_empty():continue
		var actor:Node=job._actor_ref.get_ref() if job._actor_ref!=null else null
		if actor==null or not actor.is_inside_tree() or not actor.is_physics_processing() or bool(actor.get_meta("npc_driving",false)) or bool(actor.get_meta("npc_trip_active",false)):
			job.cancellations+=1;job.reset()
		else:current.append(entry)
	_jobs=current
	return _jobs.size()<MAX_ACTIVE

func _begin(actor:CharacterBody3D)->void:
	_origin=actor.global_position
	_actor_ref=weakref(actor)
	_job_world=actor.get_world_3d();_job_tree=actor.get_tree();_job_owner=actor.ecosystem;_job_rid=actor.get_rid()
	_original.assign(actor.route)
	_grid=AStarGrid2D.new();_grid.region=Rect2i(0,0,SIDE,SIDE)
	_grid.cell_size=Vector2.ONE
	_grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	_heights.resize(CELLS)
	_grid.fill_solid_region(_grid.region,true)
	_cursor=0;_phase="sample";_attempts=0;_goal_index=-1
	_jobs.append(weakref(self));searches+=1
	_peak_active_jobs=maxi(_peak_active_jobs,_jobs.size())

func _point(cell:Vector2i)->Vector3:
	return Vector3(_origin.x+(cell.x-HALF)*CELL,_heights[cell.y*SIDE+cell.x],_origin.z+(cell.y-HALF)*CELL)

func _cell(at:Vector3)->Vector2i:
	return Vector2i(roundi((at.x-_origin.x)/CELL)+HALF,roundi((at.z-_origin.z)/CELL)+HALF)

func _supported(actor:CharacterBody3D,cell:Vector2i)->bool:
	var at:=_point(cell)
	at.y=float(actor.ecosystem.ground(at.x,at.z))
	var navigation:AStarGrid2D=actor.ecosystem.nav
	var nav_cell:=Vector2i(roundi(at.x/navigation.cell_size.x),roundi(at.z/navigation.cell_size.y))
	if not at.is_finite() or not navigation.region.has_point(nav_cell):return false
	var level:float=actor.water_surface_at(at.x,at.z)
	if is_finite(level) and level-at.y>.72:return false
	var space:=actor.get_world_3d().direct_space_state
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.55,at-Vector3.UP*.55,1)
	ray.exclude=[actor.get_rid()]
	physics_queries+=1
	var hit:=space.intersect_ray(ray)
	if hit.is_empty() or (hit.normal as Vector3).y<.72:return false
	at.y=(hit.position as Vector3).y
	_heights[cell.y*SIDE+cell.x]=at.y
	_query.shape=_shape;_query.margin=.005
	_query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.90)
	_query.motion=Vector3.ZERO
	physics_queries+=1
	return space.intersect_shape(_query,1).is_empty()

func _job_current(actor:CharacterBody3D)->bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and actor.is_physics_processing() and _actor_ref.get_ref()==actor and actor.get_rid()==_job_rid and actor.get_tree()==_job_tree and actor.get_world_3d()==_job_world and actor.ecosystem==_job_owner and retains_goal(actor) and actor.route==_original

func _stale_job()->void:
	cancellations+=1;_cancel();_retry=.25

func _advance(actor:CharacterBody3D)->void:
	if not _job_current(actor) or actor.global_position.distance_to(_origin)>.55:
		_stale_job();return
	if _phase=="sample":
		var done:=0
		while _cursor<CELLS and done<CELLS_PER_TICK:
			if not _reserve_queries(2):return
			var cell:=Vector2i(_cursor%SIDE,_cursor/SIDE)
			_grid.set_point_solid(cell,not _supported(actor,cell))
			_cursor+=1;done+=1
		if _cursor<CELLS:return
		# The actor is already supported here. A neighbouring moving capsule can
		# approach during sampling; its real body remains in the movement solver.
		_grid.set_point_solid(Vector2i(HALF,HALF),false)
		_heights[HALF*SIDE+HALF]=_origin.y
		_phase="route"
	if _phase=="route":
		if _goal_index<0:
			for index in range(_original.size()-1,-1,-1):
				var cell:=_cell(_original[index])
				if cell.x<1 or cell.y<1 or cell.x>=SIDE-1 or cell.y>=SIDE-1:continue
				if Vector2(_original[index].x-_origin.x,_original[index].z-_origin.z).length()<1.4:continue
				if not _grid.is_point_solid(cell):_goal_index=index;_goal_cell=cell;break
		if _goal_index<0:_failed();return
		_path_cells.assign(_grid.get_id_path(Vector2i(HALF,HALF),_goal_cell,false))
		if _path_cells.is_empty() or _path_cells.size()>MAX_LOCAL_PATH:_failed();return
		_path.clear()
		for cell in _path_cells:_path.append(_point(cell))
		var exact:Vector3=_original[_goal_index]
		exact.y=float(actor.ecosystem.ground(exact.x,exact.z))
		_path.append(exact);_edge=0;_phase="validate"
	if _phase=="validate":
		var done:=0
		while _edge<_path.size()-1 and done<8:
			if not _reserve_queries(1):return
			var clearance:=_cast_clear(actor,_path[_edge],_path[_edge+1])
			if clearance<0:return
			if clearance==0:
				_attempts+=1
				if _attempts>=12:_failed();return
				if _edge+1<_path_cells.size():
					_grid.set_point_solid(_path_cells[_edge+1],true)
				else:
					_grid.set_point_solid(_goal_cell,true);_goal_index=-1
				_phase="route";return
			_edge+=1;done+=1
		if _edge<_path.size()-1:return
		var result:Array[Vector3]=[]
		for index in range(1,_path.size()):
			# Keep corners and all elevation changes. Collinear supported samples
			# can share one natural stride without zigzagging at every grid node.
			if index<_path.size()-1:
				var a:=_path[index]-_path[index-1]
				var b:=_path[index+1]-_path[index]
				if a.normalized().dot(b.normalized())>.999:continue
			result.append(_path[index])
		var local_count:=result.size()
		for index in range(_goal_index+1,_original.size()):result.append(_original[index])
		# Match the existing durable rural route limit. A bounded search must
		# never make a valid household/world checkpoint impossible to save.
		if result.size()>MAX_SAVED_ROUTE:_failed();return
		_candidate.assign(result);_candidate_local=local_count;_phase="commit"
	if _phase=="commit":_commit_current_prefix(actor)

func _commit_support(actor:CharacterBody3D,at:Vector3)->int:
	if not at.is_finite():return 0
	var navigation:AStarGrid2D=actor.ecosystem.nav
	var cell:=Vector2i(roundi(at.x/navigation.cell_size.x),roundi(at.z/navigation.cell_size.y))
	if not navigation.region.has_point(cell):return 0
	var water:float=actor.water_surface_at(at.x,at.z)
	if is_finite(water) and water-at.y>.72:return 0
	if not _reserve_queries(1):return -1
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.55,at-Vector3.UP*.55,1)
	ray.exclude=[actor.get_rid()]
	physics_queries+=1
	var hit:=actor.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():return 0
	var normal:Vector3=hit.normal
	var point:Vector3=hit.position
	return 1 if normal.y>=.72 and absf(point.y-at.y)<=MAX_COMMIT_FLOOR_DRIFT else 0

func _commit_current_prefix(actor:CharacterBody3D)->void:
	if not _job_current(actor) or actor.global_position.distance_to(_origin)>MAX_COMMIT_ORIGIN_DRIFT:
		_stale_job();return
	if _path.size()>MAX_COMMIT_SUPPORT_POINTS or _candidate_local<1 or _candidate_local>MAX_COMMIT_SEGMENTS:
		_failed();return
	# Do not retain any successful commit-time check across a physics tick or
	# budget shortfall. The ordinary walker remains braked for every HOLD.
	var frame:=Engine.get_physics_frames()
	var origin:Vector3=actor.global_position
	for index in _path.size():
		var at:Vector3=origin if index==0 else _path[index]
		var support:=_commit_support(actor,at)
		if support<0:return
		if support==0:_failed();return
	var start:=origin
	for index in _candidate_local:
		if not _reserve_queries(1):return
		var finish:Vector3=_candidate[index]
		var swept:=_cast_clear(actor,start,finish)
		if swept<0:return
		if swept==0:_failed();return
		start=finish
	if not _job_current(actor) or Engine.get_physics_frames()!=frame or actor.global_position!=origin:
		_stale_job();return
	actor.route=_candidate.duplicate();_local_waypoints=_candidate_local
	detours+=1;waiting=false;_blocked_age=0.0;_probe_timer=.12
	_cancel()

func _failed()->void:
	failed_searches+=1
	_cancel();_retry=minf(3.8,1.15+float(failed_searches)*.45)

func _cancel()->void:
	_phase="";_grid=null;_heights.clear();_original.clear();_path.clear();_path_cells.clear();_goal_index=-1
	_job_world=null;_job_tree=null;_job_owner=null;_job_rid=RID();_candidate.clear();_candidate_local=0

func diagnostics()->Dictionary:
	return {"waiting":waiting,"searching":not _phase.is_empty(),"phase":_phase,"sampled_cells":_cursor if not _phase.is_empty() else 0,"searches":searches,"detours":detours,"failed_searches":failed_searches,"cancellations":cancellations,"physics_queries":physics_queries,"max_slice_usec":max_slice_usec,"waiting_seconds":waiting_seconds,"peak_global_queries_per_physics_tick":_peak_frame_queries,"query_limit":MAX_QUERIES_PER_FRAME,"active_job_limit":MAX_ACTIVE,"local_grid_cells":CELLS,"soft_work_usec":SOFT_WORK_USEC}

static func global_diagnostics()->Dictionary:
	var active:=0
	for entry in _jobs:
		var job:RefCounted=entry.get_ref()
		if job!=null and not job._phase.is_empty():
			var actor:Node=job._actor_ref.get_ref() if job._actor_ref!=null else null
			if actor!=null and actor.is_inside_tree() and actor.is_physics_processing():active+=1
	return {"active_jobs":active,"peak_active_jobs":_peak_active_jobs,"active_limit":MAX_ACTIVE,"peak_reserved_queries_per_tick":_peak_frame_queries,"query_limit":MAX_QUERIES_PER_FRAME,"height_array_bytes_per_job":CELLS*4}
