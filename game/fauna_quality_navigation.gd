extends RefCounted
## Local physical detours for the four existing goats. The manager keeps the
## durable destination; this helper owns only disposable, bounded waypoints.
## tick() runs with the manager's 5 Hz decisions, not once per render frame.
const Layout=preload("res://game/rural_layout.gd")
const CELL:=.8
const HALF:=6
const SIDE:=HALF*2+1
const CELLS:=SIDE*SIDE
const MAX_PATH:=48
const CELLS_PER_TICK:=12
const MAX_QUERIES_PER_TICK:=40
const SOFT_WORK_USEC:=2200
# Conservative horizontal torso outline measured from frozen mesh02d076d4f2:
# all2444 rest torso/shoulder/rump vertices require radius<=.269366m about
# this segment. This is a planning outline, not a replacement floor collider
# or a claim that ears, grazing head, posed legs and all slopes are enclosed.
const HERD_TORSO_RADIUS:=.28
const HERD_TORSO_FRONT:=.40
const HERD_TORSO_REAR:=.43

static func horizontal(value:Vector3) -> Vector2:
	return Vector2(value.x,value.z)

static func torso_segment(at:Vector3,yaw:float) -> PackedVector2Array:
	var forward:=Vector2(-sin(yaw),-cos(yaw))
	var center:=horizontal(at)
	return PackedVector2Array([center+forward*HERD_TORSO_FRONT,center-forward*HERD_TORSO_REAR])

static func nearest_segment_point(at:Vector2,start:Vector2,end:Vector2) -> Vector2:
	var direction:=end-start
	var squared:=direction.length_squared()
	return start if squared<.00000001 else start+direction*clampf((at-start).dot(direction)/squared,0.0,1.0)

static func segment_separation(a:PackedVector2Array,b:PackedVector2Array) -> Vector2:
	# Difference of the closest points, directed from b to a. For a fixed pair
	# of convex segments this is also the distance gradient under translation.
	var ab:=a[1]-a[0];var cd:=b[1]-b[0]
	var cross:=ab.cross(cd)
	if absf(cross)>.00000001:
		var offset:=b[0]-a[0]
		var u:=offset.cross(cd)/cross;var v:=offset.cross(ab)/cross
		if u>=0.0 and u<=1.0 and v>=0.0 and v<=1.0:return Vector2.ZERO
	var nearest:=a[0]-nearest_segment_point(a[0],b[0],b[1])
	for candidate:Vector2 in [a[1]-nearest_segment_point(a[1],b[0],b[1]),
			nearest_segment_point(b[0],a[0],a[1])-b[0],nearest_segment_point(b[1],a[0],a[1])-b[1]]:
		if candidate.length_squared()<nearest.length_squared():nearest=candidate
	return nearest

static func segment_clearance(a:PackedVector2Array,b:PackedVector2Array) -> float:
	return segment_separation(a,b).length()-HERD_TORSO_RADIUS*2.0

static func torso_clearance(a:Vector3,a_yaw:float,b:Vector3,b_yaw:float) -> float:
	return segment_clearance(torso_segment(a,a_yaw),torso_segment(b,b_yaw))

static func swept_box_time(center:Vector2,half:Vector2,right:Vector2,forward:Vector2,velocity:Vector2,
		other_center:Vector2,other_half:Vector2,other_right:Vector2,other_forward:Vector2,
		other_velocity:Vector2,horizon:float) -> float:
	# Exact continuous SAT for the two fixed-orientation projected rectangles.
	# Callers inflate rotating vehicle bounds separately; no physics query.
	var offset:=other_center-center;var relative:=other_velocity-velocity
	var enter:=0.0;var leave:=horizon
	for axis:Vector2 in [right,forward,other_right,other_forward]:
		var extent:=absf(right.dot(axis))*half.x+absf(forward.dot(axis))*half.y
		extent+=absf(other_right.dot(axis))*other_half.x+absf(other_forward.dot(axis))*other_half.y
		var separation:=offset.dot(axis);var rate:=relative.dot(axis)
		if absf(rate)<.00001:
			if absf(separation)>extent:return INF
			continue
		var first:=(-extent-separation)/rate;var last:=(extent-separation)/rate
		if first>last:
			var swap:=first;first=last;last=swap
		enter=maxf(enter,first);leave=minf(leave,last)
		if enter>leave:return INF
	return enter if leave>=0.0 and enter<=horizon else INF
static var _frame:=-1
static var _reserved:=0
static var _spent_usec:=0
static var _peak_reserved:=0
static var _active:WeakRef

var waiting:=false
var searches:=0
var detours:=0
var failed_searches:=0
var cleared_routes:=0
var physics_queries:=0
var max_slice_usec:=0
var _goal:=Vector3.INF
var _path:Array[Vector3]=[]
var _phase:=""
var _origin:=Vector3.ZERO
var _grid:AStarGrid2D
var _heights:=PackedFloat32Array()
var _cursor:=0
var _validation:Array[Vector3]=[]
var _edge:=0
var _retry:=0.0
var _slice_started:=0
var _actor:WeakRef
var _suitable:Callable
var _shape:CapsuleShape3D
var _query:PhysicsShapeQueryParameters3D
var _motion:=PhysicsTestMotionParameters3D.new()
var _result:=PhysicsTestMotionResult3D.new()

func reset() -> void:
	_cancel_search()
	_goal=Vector3.INF;_path.clear();waiting=false;_retry=0.0
	_suitable=Callable();_actor=null

func tick(actor:CharacterBody3D,target:Vector3,delta:float,suitable:Callable) -> void:
	var frame:=Engine.get_physics_frames()
	if frame!=_frame:_frame=frame;_reserved=0;_spent_usec=0
	_slice_started=Time.get_ticks_usec()
	_update(actor,target,delta,suitable)
	var elapsed:=Time.get_ticks_usec()-_slice_started
	_spent_usec+=elapsed;max_slice_usec=maxi(max_slice_usec,elapsed)

func _update(actor:CharacterBody3D,target:Vector3,delta:float,suitable:Callable) -> void:
	if not _goal.is_finite() or _goal.distance_squared_to(target)>.0001:
		reset();_goal=target
	_suitable=suitable;_actor=weakref(actor)
	_retry=maxf(0.0,_retry-delta)
	_prepare(actor)
	_advance_waypoints(actor.global_position)
	var offset:=_horizontal(_goal-actor.global_position)
	if offset.length()<.16:
		waiting=false;_path.clear();_cancel_search();return
	if not actor.is_on_floor():return
	if not _phase.is_empty():
		if actor.global_position.distance_to(_origin)>.35:
			_cancel_search();_retry=.4
		else:
			# Another goat or a moving prop may have left the route while the
			# bounded grid job was sampling. Revalidate the ordinary direct
			# horizon before spending more slices on a now-unneeded detour.
			# Both casts still reserve from the same shared query/time budget.
			var direct_end:=actor.global_position+offset.normalized()*minf(offset.length(),1.15 if actor.record.state=="flee" else .9)
			direct_end.y=Layout.walk_height(direct_end.x,direct_end.z)+.018
			var direct_clearance:=_cast_clear(actor,actor.global_position,direct_end)
			if direct_clearance>0:
				waiting=false;_path.clear();_cancel_search();cleared_routes+=1
			elif direct_clearance==0:
				_advance(actor)
		return
	var next:Vector3=_path[0] if not _path.is_empty() else _goal
	var delta_to:=_horizontal(next-actor.global_position)
	var horizon:=minf(delta_to.length(),1.15 if actor.record.state=="flee" else .9)
	var end:=actor.global_position+delta_to.normalized()*horizon
	end.y=Layout.walk_height(end.x,end.z)+.018
	var clearance:=_cast_clear(actor,actor.global_position,end)
	if clearance<0:return
	if clearance>0:
		waiting=false;return
	waiting=true
	if _retry<=0.0 and _slot_available():_begin(actor)

func direction(at:Vector3,speed:float) -> Vector3:
	if waiting or not _goal.is_finite():return Vector3.ZERO
	_advance_waypoints(at)
	var target:Vector3=_path[0] if not _path.is_empty() else _goal
	var offset:=_horizontal(target-at)
	# Slow into a validated corner instead of overshooting it between 5 Hz
	# probes. This cheap calculation does not issue a physics query.
	return offset.normalized()*minf(speed,offset.length()*5.0)

func _horizontal(value:Vector3) -> Vector3:
	return Vector3(value.x,0,value.z)

func _advance_waypoints(at:Vector3) -> void:
	while not _path.is_empty() and _horizontal(_path[0]-at).length()<.09:_path.pop_front()

func _reserve(count:int) -> bool:
	if _reserved+count>MAX_QUERIES_PER_TICK or _spent_usec+Time.get_ticks_usec()-_slice_started>=SOFT_WORK_USEC:return false
	_reserved+=count;_peak_reserved=maxi(_peak_reserved,_reserved)
	return true

func _prepare(actor:CharacterBody3D) -> void:
	if _shape==null:
		_shape=CapsuleShape3D.new();_shape.radius=.26;_shape.height=.78
		_query=PhysicsShapeQueryParameters3D.new();_query.shape=_shape
	_query.exclude=[actor.get_rid()];_query.collision_mask=actor.collision_mask
	_motion.exclude_bodies=[actor.get_rid()]
	_motion.margin=.001;_motion.max_collisions=4

func _cast_clear(actor:CharacterBody3D,from:Vector3,to:Vector3) -> int:
	if not bool(_suitable.call(from,to)):return 0
	if not _reserve(1):return -1
	_query.transform=Transform3D(Basis.IDENTITY,from+Vector3.UP*.53)
	_query.motion=to-from;_query.margin=0.0
	physics_queries+=1
	var fractions:=actor.get_world_3d().direct_space_state.cast_motion(_query)
	if fractions.size()!=2 or fractions[0]<.999:return 0
	# The raised planning capsule avoids classifying the ground as a wall.
	# The unchanged full body then checks low props and actual floor slides.
	var transform:=Transform3D(actor.global_basis,from)
	var remaining:=to-from
	for slide in 4:
		if remaining.length_squared()<.000009:return 1
		if not _reserve(1):return -1
		_motion.from=transform;_motion.motion=remaining;physics_queries+=1
		if not PhysicsServer3D.body_test_motion(actor.get_rid(),_motion,_result):return 1
		var floor_normal:=Vector3.UP
		for index in _result.get_collision_count():
			var normal:=_result.get_collision_normal(index)
			if normal.y<cos(actor.floor_max_angle):return 0
			floor_normal=normal
		transform.origin+=_result.get_travel()+floor_normal*.001
		remaining=_result.get_remainder().slide(floor_normal)
	return 0

func _slot_available() -> bool:
	var active:RefCounted=_active.get_ref() if _active!=null else null
	if active==null or active==self or active._phase.is_empty():return true
	var actor:Node=active._actor.get_ref() if active._actor!=null else null
	if actor==null or not actor.is_inside_tree() or not actor.is_physics_processing():
		active.reset();return true
	return false

func _begin(actor:CharacterBody3D) -> void:
	_origin=actor.global_position;_path.clear()
	_grid=AStarGrid2D.new();_grid.region=Rect2i(0,0,SIDE,SIDE)
	_grid.cell_size=Vector2.ONE
	_grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_grid.update();_grid.fill_solid_region(_grid.region,true)
	_heights.resize(CELLS);_cursor=0;_phase="sample";searches+=1
	_active=weakref(self)

func _point(cell:Vector2i) -> Vector3:
	return Vector3(_origin.x+(cell.x-HALF)*CELL,_heights[cell.y*SIDE+cell.x],_origin.z+(cell.y-HALF)*CELL)

func _supported(actor:CharacterBody3D,cell:Vector2i) -> bool:
	var at:=_point(cell);at.y=Layout.walk_height(at.x,at.z)+.018
	if not bool(_suitable.call(at,at)):return false
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.5,at-Vector3.UP*.6,1)
	ray.exclude=[actor.get_rid()];physics_queries+=1
	var space:=actor.get_world_3d().direct_space_state
	var hit:=space.intersect_ray(ray)
	if hit.is_empty() or (hit.normal as Vector3).y<.72:return false
	at.y=(hit.position as Vector3).y+.018
	_heights[cell.y*SIDE+cell.x]=at.y
	_query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.53)
	_query.motion=Vector3.ZERO;_query.margin=.015;physics_queries+=1
	return space.intersect_shape(_query,1).is_empty()

func _advance(actor:CharacterBody3D) -> void:
	if _phase=="sample":
		var sampled:=0
		while _cursor<CELLS and sampled<CELLS_PER_TICK:
			if not _reserve(2):return
			var cell:=Vector2i(_cursor%SIDE,_cursor/SIDE)
			_grid.set_point_solid(cell,not _supported(actor,cell))
			_cursor+=1;sampled+=1
		if _cursor<CELLS:return
		_grid.set_point_solid(Vector2i(HALF,HALF),false)
		_heights[HALF*SIDE+HALF]=_origin.y
		if not _route():_failed();return
		_phase="validate";_edge=0
	if _phase=="validate":
		var edges:=0
		while _edge<_validation.size()-1 and edges<4:
			var clearance:=_cast_clear(actor,_validation[_edge],_validation[_edge+1])
			if clearance<0:return
			if clearance==0:_failed();return
			_edge+=1;edges+=1
		if _edge<_validation.size()-1:return
		_path.clear()
		for index in range(1,_validation.size()):
			if index<_validation.size()-1:
				var before:=_validation[index]-_validation[index-1]
				var after:=_validation[index+1]-_validation[index]
				if before.normalized().dot(after.normalized())>.999:continue
			_path.append(_validation[index])
		detours+=1;waiting=false;_cancel_search()

func _route() -> bool:
	var candidates:Array[Vector2i]=[]
	for z in range(1,SIDE-1):
		for x in range(1,SIDE-1):
			var cell:=Vector2i(x,z)
			if not _grid.is_point_solid(cell) and _horizontal(_point(cell)-_origin).length()>.9:candidates.append(cell)
	candidates.sort_custom(func(a:Vector2i,b:Vector2i):return _point(a).distance_squared_to(_goal)<_point(b).distance_squared_to(_goal))
	for index in mini(8,candidates.size()):
		var cells:=_grid.get_id_path(Vector2i(HALF,HALF),candidates[index],false)
		if cells.size()<2 or cells.size()>MAX_PATH:continue
		_validation.clear()
		for cell in cells:_validation.append(_point(cell))
		var end:Vector3=_validation[-1]
		if _horizontal(end-_goal).length()<CELL*.8:_validation.append(_goal)
		return true
	return false

func _failed() -> void:
	failed_searches+=1;_cancel_search();waiting=true
	_retry=minf(3.0,.8+float(failed_searches)*.25)

func _cancel_search() -> void:
	_phase="";_grid=null;_heights.clear();_validation.clear();_cursor=0

func diagnostics() -> Dictionary:
	return {"waiting":waiting,"searching":not _phase.is_empty(),"waypoints":_path.size(),"searches":searches,"detours":detours,"failed_searches":failed_searches,"cleared_routes":cleared_routes,"physics_queries":physics_queries,"max_slice_usec":max_slice_usec,"grid_cells":CELLS,"query_limit":MAX_QUERIES_PER_TICK,"peak_reserved_queries":_peak_reserved,"active_job_limit":1,"soft_work_usec":SOFT_WORK_USEC}
