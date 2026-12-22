extends Node3D
## Bounded asynchronous terrain outside the resident legacy rectangle.
## The first observer is the visible camera/player focus; all observers and
## explicit short-lived pins retain nearby physics. Numeric arrays are built
## by one worker. Scene, mesh and physics resources are finalized on main.
signal chunk_ready(cell: Vector2i, collision_ready: bool)
signal chunk_unloaded(cell: Vector2i)

const Rural=preload("res://game/rural_layout.gd")
const CELL_SIZE:=64.0
const PHYSICS_RADIUS:=80.0
const MIDDLE_RADIUS:=192.0
const VIEW_RADIUS:=384.0
const RETAIN_MARGIN:=16.0
const UNLOAD_DELAY_MS:=1800
const RECONCILE_MS:=220
const MAX_OBSERVERS:=8
const MAX_PINS:=4
const MAX_CELLS:=384
const MAX_PHYSICS_CELLS:=240
const MAIN_BUDGET_US:=2000
const GRID_STEPS:=[2.0,4.0,8.0,32.0]
const SKIRT_DEPTH:=64.0

var _material:Material
var _height:Callable
var _observers:Array[Vector3]=[]
var _pins:Array[Dictionary]=[]
var _desired:Dictionary={}
var _cells:Dictionary={}
var _queue:Array[Dictionary]=[]
var _unload_queue:Array[Vector2i]=[]
var _thread:Thread
var _job:Dictionary={}
var _final:Dictionary={}
var _last_reconcile:=-10000
var _configured:=false
var _closing:=false
var _serial:=0
var _backdrop:Node3D
var _backdrop_material:ShaderMaterial
var _coverage:Image
var _coverage_texture:ImageTexture
var _coverage_dirty:=false
var _backdrop_last_seen:=0
var _backdrop_info:Dictionary={}
var _metrics:={"jobs_started":0,"jobs_completed":0,"jobs_discarded":0,
	"worker_peak":0,"queue_peak":0,"resident_peak":0,"physics_peak":0,
	"generated_vertices":0,"generated_triangles":0,"loaded":0,"unloaded":0,
	"worker_max_ms":0.0,"main_finalize_max_ms":0.0,"main_over_budget":0,
	"finalize_batch_max_ms":0.0,"finalize_batch_stage_peak":0,"finalize_batch_over_budget":0,
	"mesh_stage_max_ms":0.0,"shape_stage_max_ms":0.0,"attach_stage_max_ms":0.0,
	"unload_stage_max_ms":0.0,"reconcile_max_ms":0.0,"worker_peak_array_bytes":0,
	"backdrops_created":0,
	"worker_was_main":false,"finalize_was_worker":false,"last_error":""}

static func create_material() -> ShaderMaterial:
	# These already licensed/imported textures are shared with the resident
	# shoreline; creating a district never allocates another texture copy.
	var result:=ShaderMaterial.new()
	result.shader=preload("res://shaders/rural_terrain.gdshader")
	for pair in [["soil_albedo","res://assets/visual/ground_diff.jpg"],["soil_normal","res://assets/visual/ground_normal.jpg"],["soil_roughness","res://assets/visual/ground_rough.jpg"],["gravel_albedo","res://assets/surfaces/coast_sand_02.jpg"],["rock_albedo","res://assets/surfaces/dry_river_pebbles.jpg"],["rock_normal","res://assets/surfaces/dry_river_pebbles_normal.jpg"],["field","res://assets/surfaces/cloud_field.png"]]:
		result.set_shader_parameter(pair[0],load(pair[1]))
	return result

func configure(material:Material,height_callable:Callable=Callable()) -> void:
	shutdown()
	_closing=false
	_material=material
	if _material==null:_material=create_material()
	_backdrop_material=(_material.duplicate() as ShaderMaterial) if _material is ShaderMaterial and _material.shader==preload("res://shaders/rural_terrain.gdshader") else create_material()
	_backdrop_material.set_shader_parameter("backdrop",true)
	_coverage=Image.create_empty(ceili(Rural.BOUNDS.size.x/CELL_SIZE),ceili(Rural.BOUNDS.size.y/CELL_SIZE),false,Image.FORMAT_R8)
	_coverage_texture=ImageTexture.create_from_image(_coverage)
	_backdrop_material.set_shader_parameter("detail_coverage",_coverage_texture)
	_backdrop_material.set_shader_parameter("coverage_bounds",Vector4(Rural.BOUNDS.position.x,Rural.BOUNDS.position.y,Rural.BOUNDS.size.x,Rural.BOUNDS.size.y))
	_height=height_callable if height_callable.is_valid() else Rural.height
	_configured=true
	set_process(true)

func update_climate(conditions:Dictionary) -> void:
	if _material is ShaderMaterial:
		var wetness:=float(conditions.get("wetness",0.0))
		if is_finite(wetness):_material.set_shader_parameter("rain_wetness",clampf(wetness,0.0,1.0))
	if _backdrop_material!=null:
		var wetness:=float(conditions.get("wetness",0.0))
		if is_finite(wetness):_backdrop_material.set_shader_parameter("rain_wetness",clampf(wetness,0.0,1.0))

func _cover(cell:Vector2i,covered:bool) -> void:
	if _coverage==null:return
	var value:=1.0 if covered else 0.0
	if _coverage.get_pixel(cell.x,cell.y).r!=value:
		_coverage.set_pixel(cell.x,cell.y,Color(value,0,0));_coverage_dirty=true

func _flush_coverage() -> void:
	if _coverage_dirty and _coverage_texture!=null:
		_coverage_texture.update(_coverage);_coverage_dirty=false

func _remove_backdrop(removing_scene:=false) -> void:
	if is_instance_valid(_backdrop) and not removing_scene:
		remove_child(_backdrop);_backdrop.queue_free()
	_backdrop=null;_backdrop_info.clear()

func set_observers(values:Array) -> void:
	var accepted:Array[Vector3]=[]
	for value in values:
		if not value is Vector3 or not value.is_finite():continue
		if not Rural.BOUNDS.has_point(Vector2(value.x,value.z)):continue
		var duplicate:=false
		for old in accepted:
			if Vector2(old.x-value.x,old.z-value.z).length_squared()<64.0:duplicate=true;break
		if not duplicate:accepted.append(value)
		if accepted.size()==MAX_OBSERVERS:break
	var moved:=accepted.size()!=_observers.size()
	if not moved:
		for i in accepted.size():
			if accepted[i].distance_squared_to(_observers[i])>16.0:moved=true;break
	_observers=accepted
	if moved:_last_reconcile=-10000

func pin_ground(at:Vector3,radius:=24.0,seconds:=3.0) -> bool:
	if not at.is_finite() or not is_finite(radius) or not is_finite(seconds) or not Rural.BOUNDS.has_point(Vector2(at.x,at.z)):return false
	var now:=Time.get_ticks_msec()
	var key:=cell_for(at)
	var entry:={"cell":key,"at":at,"radius":clampf(radius,0.0,64.0),"expires":now+int(clampf(seconds,0.25,5.0)*1000)}
	var replaced:=false
	for i in _pins.size():
		if _pins[i].cell==key:_pins[i]=entry;replaced=true;break
	if not replaced:
		if _pins.size()>=MAX_PINS:_pins.pop_front()
		_pins.append(entry)
	_last_reconcile=-10000
	return is_area_ready(at,radius)

func cell_for(at:Vector3) -> Vector2i:
	return Vector2i(floori((at.x-Rural.BOUNDS.position.x)/CELL_SIZE),floori((at.z-Rural.BOUNDS.position.y)/CELL_SIZE))

func _cell_rect(cell:Vector2i) -> Rect2:
	return Rect2(Rural.BOUNDS.position+Vector2(cell)*CELL_SIZE,Vector2.ONE*CELL_SIZE).intersection(Rural.BOUNDS)

func _legacy(at:Vector2) -> bool:
	return at.x>=Rural.LEGACY_BOUNDS.position.x and at.x<=Rural.LEGACY_BOUNDS.end.x and at.y>=Rural.LEGACY_BOUNDS.position.y and at.y<=Rural.LEGACY_BOUNDS.end.y

func is_ground_ready(at:Vector3) -> bool:
	if not _configured or not at.is_finite() or not Rural.BOUNDS.has_point(Vector2(at.x,at.z)):return false
	if _legacy(Vector2(at.x,at.z)):return true
	var cell:=cell_for(at)
	if not _cells.has(cell):return false
	var record:Dictionary=_cells[cell]
	return bool(record.physics) and is_instance_valid(record.body) and Engine.get_physics_frames()>int(record.ready_frame)

func is_area_ready(at:Vector3,radius:=3.0) -> bool:
	if not is_finite(radius) or not is_ground_ready(at):return false
	var reach:=clampf(radius,0.0,64.0)
	if reach<=0.001:return true
	for offset in [Vector3(-reach,0,-reach),Vector3(reach,0,-reach),Vector3(-reach,0,reach),Vector3(reach,0,reach)]:
		if not is_ground_ready(at+offset):return false
	var a:=cell_for(at-Vector3(reach,0,reach))
	var b:=cell_for(at+Vector3(reach,0,reach))
	for x in range(a.x,b.x+1):
		for z in range(a.y,b.y+1):
			var rect:=_cell_rect(Vector2i(x,z)).intersection(Rect2(Vector2(at.x-reach,at.z-reach),Vector2.ONE*reach*2.0))
			if rect.has_area() and not MeshBuilder.parts(rect).is_empty():
				# Its centre may be inside the legacy area although its edge is
				# streamed. Test every actual outside rectangle, not the centre.
				for part in MeshBuilder.parts(rect):
					var center:=part.get_center()
					if not is_ground_ready(Vector3(center.x,at.y,center.y)):return false
	return true

func _distance(rect:Rect2,point:Vector3) -> float:
	var nearest:=Vector2(clampf(point.x,rect.position.x,rect.end.x),clampf(point.z,rect.position.y,rect.end.y))
	return nearest.distance_to(Vector2(point.x,point.z))

func _request_region(wanted:Dictionary,at:Vector3,radius:float,physical:bool,visible:bool) -> void:
	var a:=cell_for(at-Vector3(radius,0,radius))
	var b:=cell_for(at+Vector3(radius,0,radius))
	for x in range(maxi(a.x,0),mini(b.x,ceili(Rural.BOUNDS.size.x/CELL_SIZE)-1)+1):
		for z in range(maxi(a.y,0),mini(b.y,ceili(Rural.BOUNDS.size.y/CELL_SIZE)-1)+1):
			var cell:=Vector2i(x,z)
			var rect:=_cell_rect(cell)
			var distance:=_distance(rect,at)
			if distance>radius or MeshBuilder.parts(rect).is_empty():continue
			var lod:=0 if physical else (1 if distance<MIDDLE_RADIUS else 2)
			var priority:=distance+(0.0 if physical else (10000.0 if lod==1 else 20000.0))
			if wanted.has(cell):
				var old:Dictionary=wanted[cell]
				old.lod=mini(int(old.lod),lod)
				old.physics=bool(old.physics) or physical
				old.visible=bool(old.visible) or visible
				old.priority=minf(float(old.priority),priority)
			else:wanted[cell]={"cell":cell,"rect":rect,"lod":lod,"physics":physical,"visible":visible,"priority":priority}

func _reconcile() -> void:
	var began:=Time.get_ticks_usec()
	var now:=Time.get_ticks_msec()
	_last_reconcile=now
	_pins=_pins.filter(func(pin):return int(pin.expires)>now)
	var wanted:Dictionary={}
	if not _observers.is_empty():_backdrop_last_seen=now
	elif now-_backdrop_last_seen>UNLOAD_DELAY_MS:_remove_backdrop()
	if not _observers.is_empty():_request_region(wanted,_observers[0],VIEW_RADIUS,false,true)
	for at in _observers:_request_region(wanted,at,PHYSICS_RADIUS,true,false)
	for pin in _pins:_request_region(wanted,pin.at,float(pin.radius),true,false)
	# Spatial and temporal hysteresis are both bounded. Only resident cells
	# qualify for the outer strip; it never queues new speculative geometry.
	for cell in _cells:
		if wanted.has(cell):continue
		var rect:=_cell_rect(cell)
		var retain:=false
		var visible:=not _observers.is_empty() and _distance(rect,_observers[0])<VIEW_RADIUS+RETAIN_MARGIN
		for at in _observers:
			if _distance(rect,at)<PHYSICS_RADIUS+RETAIN_MARGIN:retain=true;break
		if retain or visible:
			var old:Dictionary=_cells[cell]
			wanted[cell]={"cell":cell,"rect":rect,"lod":int(old.lod),"physics":bool(old.physics) and retain,"visible":visible,"priority":30000.0}
	# Near physics has priority over distant display, across every observer.
	var ordered:Array=wanted.values()
	ordered.sort_custom(func(a,b):return a.priority<b.priority if not is_equal_approx(a.priority,b.priority) else (a.cell.x<b.cell.x if a.cell.x!=b.cell.x else a.cell.y<b.cell.y))
	_desired.clear()
	var physics_count:=0
	for request:Dictionary in ordered:
		if _desired.size()>=MAX_CELLS:break
		if request.physics:
			if physics_count>=MAX_PHYSICS_CELLS:continue
			physics_count+=1
		_desired[request.cell]=request
	for cell in _cells.keys():
		var record:Dictionary=_cells[cell]
		if _desired.has(cell):
			record.last_wanted=now
			if _desired[cell].physics:record.last_physical=now
			record.visual.visible=bool(_desired[cell].visible)
			_cover(cell,bool(_desired[cell].visible))
		elif now-int(record.last_wanted)>UNLOAD_DELAY_MS and cell not in _unload_queue:_unload_queue.append(cell)
	_queue.clear()
	for request:Dictionary in ordered:
		var cell:Vector2i=request.cell
		if not _desired.has(cell):continue
		if not _job.is_empty() and _job.cell==cell:continue
		if not _final.is_empty() and _final.cell==cell:continue
		if _cells.has(cell):
			var record:Dictionary=_cells[cell]
			if int(record.lod)==int(request.lod) and bool(record.physics)==bool(request.physics):continue
			# Keep a ready near collider briefly across a ring boundary. Returning
			# to it does not cause repeated mesh/physics replacement every frame.
			if record.physics and not request.physics and now-int(record.last_physical)<UNLOAD_DELAY_MS:continue
		_queue.append(request.duplicate())
	_metrics.queue_peak=maxi(_metrics.queue_peak,_queue.size())
	_metrics.reconcile_max_ms=maxf(_metrics.reconcile_max_ms,(Time.get_ticks_usec()-began)/1000.0)

func _process(_delta:float) -> void:
	if not _configured or _closing:return
	if Time.get_ticks_msec()-_last_reconcile>=RECONCILE_MS:_reconcile()
	_flush_coverage()
	if _thread!=null and not _thread.is_alive():
		var output:Variant=_thread.wait_to_finish()
		_thread=null
		_job.clear()
		_metrics.jobs_completed+=1
		var accepted:=false
		if output is Dictionary:
			if bool(output.get("backdrop",false)):accepted=not _observers.is_empty() and not is_instance_valid(_backdrop)
			else:accepted=_desired.has(output.cell) and int(_desired[output.cell].lod)==int(output.lod) and bool(_desired[output.cell].physics)==bool(output.physics)
		if accepted:
			_final=output
			_final.stage=0
			_metrics.worker_max_ms=maxf(_metrics.worker_max_ms,float(output.worker_ms))
			_metrics.worker_peak_array_bytes=maxi(_metrics.worker_peak_array_bytes,int(output.bytes))
			_metrics.worker_was_main=bool(_metrics.worker_was_main) or bool(output.worker_main)
		else:_metrics.jobs_discarded+=1
	if not _final.is_empty():
		# A cell has only three main-thread stages. Spend the existing soft
		# budget on ready work instead of imposing three extra display frames
		# on every cell when the device is rendering slowly. Heavy native
		# resource operations still yield before starting another stage.
		var batch_started:=Time.get_ticks_usec()
		var stages:=0
		while not _final.is_empty() and stages<3:
			_finalize_one_stage()
			stages+=1
			if Time.get_ticks_usec()-batch_started>=MAIN_BUDGET_US:break
		_flush_coverage()
		var elapsed:=Time.get_ticks_usec()-batch_started
		_metrics.finalize_batch_max_ms=maxf(_metrics.finalize_batch_max_ms,elapsed/1000.0)
		_metrics.finalize_batch_stage_peak=maxi(_metrics.finalize_batch_stage_peak,stages)
		if elapsed>MAIN_BUDGET_US:_metrics.finalize_batch_over_budget+=1
		if not _final.is_empty() or elapsed>=MAIN_BUDGET_US:return
		# With time remaining, the completed cell can hand off to the same
		# single numeric worker now. No second job or worker is introduced.
	if _thread==null:
		# Near collision always wins. The one coarse full-world visual job runs
		# before medium/far detail, on the same worker rather than another CPU.
		if not _observers.is_empty() and not is_instance_valid(_backdrop) and (_queue.is_empty() or not _queue[0].physics):
			_queue.push_front({"cell":Vector2i(-1,-1),"rect":Rural.BOUNDS,"lod":3,"physics":false,"visible":true,"priority":9999.0,"backdrop":true})
		while not _queue.is_empty():
			var request:Dictionary=_queue.pop_front()
			if not bool(request.get("backdrop",false)):
				if not _desired.has(request.cell):continue
				if int(request.lod)!=int(_desired[request.cell].lod) or bool(request.physics)!=bool(_desired[request.cell].physics):continue
			_serial+=1
			request.height=_height
			request.serial=_serial
			_job=request
			_thread=Thread.new()
			var error:=_thread.start(MeshBuilder.build.bind(request),Thread.PRIORITY_LOW)
			if error!=OK:
				_metrics.last_error="Worker start failed: "+str(error)
				_thread=null;_job.clear()
			else:
				_metrics.jobs_started+=1
				_metrics.worker_peak=1
			break
	# One expired cell is detached per ordinary frame, while numeric work can
	# continue. Teleporting does not unload an entire ring in one SceneTree call.
	while not _unload_queue.is_empty():
		var cell:Vector2i=_unload_queue.pop_front()
		if not _cells.has(cell) or _desired.has(cell):continue
		if Time.get_ticks_msec()-int(_cells[cell].last_wanted)<=UNLOAD_DELAY_MS:continue
		var began:=Time.get_ticks_usec()
		_remove_cell(cell)
		_metrics.unload_stage_max_ms=maxf(_metrics.unload_stage_max_ms,(Time.get_ticks_usec()-began)/1000.0)
		break
	_flush_coverage()

func _finalize_one_stage() -> void:
	var began:=Time.get_ticks_usec()
	_metrics.finalize_was_worker=bool(_metrics.finalize_was_worker) or not Thread.is_main_thread()
	var cell:Vector2i=_final.cell
	var backdrop:=bool(_final.get("backdrop",false))
	var obsolete:=_observers.is_empty() if backdrop else (not _desired.has(cell) or int(_desired[cell].lod)!=int(_final.lod) or bool(_desired[cell].physics)!=bool(_final.physics))
	if obsolete:
		_discard_final()
		_metrics.jobs_discarded+=1
		return
	var stage:=int(_final.stage)
	match stage:
		0:
			var mesh:=ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_final.arrays)
			var node:=Node3D.new()
			node.name="RuralHorizon" if backdrop else "Terrain_%d_%d"%[cell.x,cell.y]
			node.position=_final.origin
			var visual:=MeshInstance3D.new()
			visual.mesh=mesh
			visual.material_override=_backdrop_material if backdrop else _material
			visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(visual)
			_final.node=node;_final.visual=visual;_final.body=null
			_final.stage=1
		1:
			if _final.physics:
				var body:=StaticBody3D.new()
				body.collision_layer=1;body.collision_mask=0
				var collision:=CollisionShape3D.new()
				if not _final.heightmap.is_empty():
					var shape:=HeightMapShape3D.new()
					shape.map_width=int(_final.heightmap.width)
					shape.map_depth=int(_final.heightmap.depth)
					shape.map_data=_final.heightmap.data
					collision.shape=shape
					# GodotPhysics requires uniform scaling. Worker data already
					# divides Y by this scale, preserving real metre dimensions.
					collision.scale=Vector3.ONE*float(_final.heightmap.step)
				else:
					var shape:=ConcavePolygonShape3D.new()
					shape.set_faces(_final.faces)
					collision.shape=shape
				body.add_child(collision)
				_final.node.add_child(body)
				_final.body=body
			_final.stage=2
		2:
			if backdrop:
				add_child(_final.node);_backdrop=_final.node
				_backdrop_info={"vertices":_final.vertices,"triangles":_final.triangles,"bytes":_final.bytes,"coverage_skirt_quads":int(_final.get("coverage_skirt_quads",0))}
				_metrics.backdrops_created+=1;_final.clear()
				_record_stage_time(stage,began)
				return
			if not _make_capacity(cell,bool(_final.physics)):
				_discard_final();_metrics.jobs_discarded+=1;return
			if _cells.has(cell):_remove_cell(cell)
			add_child(_final.node)
			_final.visual.visible=bool(_desired[cell].visible)
			_cover(cell,bool(_desired[cell].visible))
			var now:=Time.get_ticks_msec()
			_cells[cell]={"node":_final.node,"visual":_final.visual,"body":_final.body,"lod":_final.lod,"physics":_final.physics,"heightmap":not _final.heightmap.is_empty(),"ready_frame":Engine.get_physics_frames(),"last_wanted":now,"last_physical":now,"vertices":_final.vertices,"triangles":_final.triangles,"faces":int(_final.faces.size()),"bytes":_final.bytes}
			_metrics.loaded+=1
			_metrics.generated_vertices+=int(_final.vertices)
			_metrics.generated_triangles+=int(_final.triangles)
			_metrics.resident_peak=maxi(_metrics.resident_peak,_cells.size())
			_metrics.physics_peak=maxi(_metrics.physics_peak,_physics_count())
			chunk_ready.emit(cell,bool(_final.physics))
			_final.clear()
	_record_stage_time(stage,began)

func _record_stage_time(stage:int,began:int) -> void:
	var elapsed:=float(Time.get_ticks_usec()-began)/1000.0
	var metric:String=["mesh_stage_max_ms","shape_stage_max_ms","attach_stage_max_ms"][stage]
	_metrics[metric]=maxf(float(_metrics[metric]),elapsed)
	_metrics.main_finalize_max_ms=maxf(_metrics.main_finalize_max_ms,elapsed)
	if Time.get_ticks_usec()-began>MAIN_BUDGET_US:_metrics.main_over_budget+=1

func _physics_count() -> int:
	var count:=0
	for record in _cells.values():
		if record.physics:count+=1
	return count

func _has_capacity(incoming:Vector2i,physical:bool) -> bool:
	var replaces:=_cells.has(incoming)
	var previous_physics:=replaces and bool(_cells[incoming].physics)
	return _cells.size()+(0 if replaces else 1)<=MAX_CELLS and _physics_count()+(1 if physical else 0)-(1 if previous_physics else 0)<=MAX_PHYSICS_CELLS

func _make_capacity(incoming:Vector2i,physical:bool) -> bool:
	# Evict old non-required cells first if a teleport temporarily exceeds the
	# hysteresis budget. Current observer/pin requests remain protected.
	var stale:Array=[]
	for cell in _cells:
		if cell==incoming:continue
		if not _desired.has(cell):stale.append(cell)
	stale.sort_custom(func(a,b):return _cells[a].last_wanted<_cells[b].last_wanted)
	for cell in stale:
		if _has_capacity(incoming,physical):break
		_remove_cell(cell)
	# A retained collider may outlive its near ring. Release only those no
	# observer/pin requests before denying readiness to a new near cell.
	if not _has_capacity(incoming,physical):
		for cell in _cells:
			if cell==incoming or not _cells[cell].physics:continue
			if _desired.has(cell) and _desired[cell].physics:continue
			var record:Dictionary=_cells[cell]
			if is_instance_valid(record.body):
				record.node.remove_child(record.body);record.body.queue_free()
			record.body=null;record.physics=false
			if _has_capacity(incoming,physical):break
	return _has_capacity(incoming,physical)

func _remove_cell(cell:Vector2i) -> void:
	if not _cells.has(cell):return
	var node:Node3D=_cells[cell].node
	_cells.erase(cell)
	_cover(cell,false)
	remove_child(node)
	node.queue_free()
	_metrics.unloaded+=1
	chunk_unloaded.emit(cell)

func _discard_final() -> void:
	if _final.get("node") is Node and is_instance_valid(_final.node):_final.node.free()
	_final.clear()

func shutdown(removing_scene:=false) -> void:
	_closing=true
	_configured=false
	set_process(false)
	# The only outstanding task owns numeric arrays and its immutable callable.
	# Join before releasing the scene/height owner; no worker can outlive us.
	if _thread!=null and _thread.is_started():_thread.wait_to_finish()
	_thread=null
	_job.clear();_queue.clear();_unload_queue.clear();_desired.clear();_pins.clear();_observers.clear()
	_discard_final()
	_remove_backdrop(removing_scene)
	if removing_scene:
		# During EXIT_TREE propagation children are already exiting. Mutating
		# the parent's child list here is unsafe; the SceneTree owns their free.
		_cells.clear()
	else:
		for cell in _cells.keys():_remove_cell(cell)
	_last_reconcile=-10000
	_coverage=null;_coverage_texture=null;_coverage_dirty=false;_backdrop_material=null

func _exit_tree() -> void:shutdown(true)

func diagnostics() -> Dictionary:
	var vertices:=0
	var triangles:=0
	var bytes:=0
	var visible:=0
	var heightmaps:=0
	var levels:=[0,0,0]
	for record in _cells.values():
		vertices+=int(record.vertices);triangles+=int(record.triangles);bytes+=int(record.bytes)
		levels[int(record.lod)]+=1
		if record.visual.visible:visible+=1
		if record.physics and record.heightmap:heightmaps+=1
	var result:Dictionary=_metrics.duplicate()
	result.merge({"backdrop_ready":is_instance_valid(_backdrop),"backdrop_pending":not _observers.is_empty() and not is_instance_valid(_backdrop),"backdrop_vertices":int(_backdrop_info.get("vertices",0)),"backdrop_triangles":int(_backdrop_info.get("triangles",0)),"backdrop_array_bytes":int(_backdrop_info.get("bytes",0)),"backdrop_coverage_skirt_quads":int(_backdrop_info.get("coverage_skirt_quads",0)),"coverage_texture_bytes":_coverage.get_data().size() if _coverage!=null else 0})
	result.merge({"observers":_observers.size(),"pins":_pins.size(),"resident_cells":_cells.size(),"physics_cells":_physics_count(),"heightmap_cells":heightmaps,"visible_cells":visible,"queued_cells":_queue.size(),"queued_unloads":_unload_queue.size(),"worker_active":_thread!=null,"finalizing":not _final.is_empty(),"lod_counts":levels,"vertices":vertices,"triangles":triangles,"detail_array_bytes":bytes,"estimated_array_bytes":bytes+int(_backdrop_info.get("bytes",0))+(_coverage.get_width()*_coverage.get_height() if _coverage!=null else 0),"bounds":str(Rural.BOUNDS),"legacy_owned":false,"cell_size":CELL_SIZE,"main_stage_budget_us":MAIN_BUDGET_US,"main_stage_budget_is_soft":true,"world_physics_loaded":false,"max_cells":MAX_CELLS,"max_physics_cells":MAX_PHYSICS_CELLS},true)
	return result

class MeshBuilder:
	extends RefCounted
	## This class touches no Nodes, RenderingServer, PhysicsServer or Resources.
	static func parts(rect:Rect2) -> Array[Rect2]:
		var result:Array[Rect2]=[]
		if not rect.has_area():return result
		var overlap:=rect.intersection(Rural.LEGACY_BOUNDS)
		if not overlap.has_area():result.append(rect);return result
		if overlap.position.x>rect.position.x:result.append(Rect2(rect.position,Vector2(overlap.position.x-rect.position.x,rect.size.y)))
		if overlap.end.x<rect.end.x:result.append(Rect2(Vector2(overlap.end.x,rect.position.y),Vector2(rect.end.x-overlap.end.x,rect.size.y)))
		if overlap.position.y>rect.position.y:result.append(Rect2(Vector2(overlap.position.x,rect.position.y),Vector2(overlap.size.x,overlap.position.y-rect.position.y)))
		if overlap.end.y<rect.end.y:result.append(Rect2(Vector2(overlap.position.x,overlap.end.y),Vector2(overlap.size.x,rect.end.y-overlap.end.y)))
		return result

	static func axis(start:float,end:float,step:float,origin:float) -> PackedFloat32Array:
		var result:=PackedFloat32Array([start])
		var value:=origin+(floorf((start-origin)/step)+1.0)*step
		while value<end-0.001:result.append(value);value+=step
		result.append(end)
		return result

	static func legacy_axis(start:float,end:float,horizontal:bool) -> PackedFloat32Array:
		var values:=PackedFloat32Array()
		if horizontal:
			for col in range(-5,5):
				var count:=60 if absf(col*24.0+12.0)<25.0 else 20
				for i in count+1:
					var value:=col*24.0+float(i)*24.0/count
					if value>start+0.001 and value<end-0.001:values.append(value)
		else:
			for row in range(-1,9):
				var count:=60 if row==0 else (24 if row==-1 else (16 if row<5 else 10))
				for i in count+1:
					var value:=row*24.0+float(i)*24.0/count
					if value>start+0.001 and value<end-0.001:values.append(value)
		return values

	static func merge_axis(values:PackedFloat32Array,extra:PackedFloat32Array) -> PackedFloat32Array:
		var merged:=values.duplicate()
		merged.append_array(extra);merged.sort()
		var result:=PackedFloat32Array()
		for value in merged:
			if result.is_empty() or value-result[-1]>0.001:result.append(value)
		return result

	static func height_at(height:Callable,x:float,z:float) -> float:
		# The neighbouring legacy mesh is piecewise linear along its real outer
		# vertices. Sample that edge, not a different analytic curve between them.
		var vertical:=(absf(x+120.0)<0.001 or absf(x-120.0)<0.001) and z>=-24.0 and z<=216.0
		var horizontal:=(absf(z+24.0)<0.001 or absf(z-216.0)<0.001) and x>=-120.0 and x<=120.0
		if vertical or horizontal:
			var along:=z if vertical else x
			var band:=floori(along/24.0)
			var count:=(60 if band==0 else (24 if band==-1 else (16 if band<5 else 10))) if vertical else (60 if absf(band*24.0+12)<25 else 20)
			var step:=24.0/count
			var low:=band*24.0+floorf((along-band*24.0)/step)*step
			var high:=low+step
			var a:=float(height.call(x,low)) if vertical else float(height.call(low,z))
			var b:=float(height.call(x,high)) if vertical else float(height.call(high,z))
			return lerpf(a,b,clampf((along-low)/step,0,1))
		return float(height.call(x,z))

	static func build(job:Dictionary) -> Dictionary:
		var began:=Time.get_ticks_usec()
		var verts:=PackedVector3Array()
		var normals:=PackedVector3Array()
		var tangents:=PackedFloat32Array()
		var colors:=PackedColorArray()
		var uvs:=PackedVector2Array()
		var coverage_edges:=PackedVector2Array()
		var coverage_quads:=0
		var indices:=PackedInt32Array()
		var faces:=PackedVector3Array()
		var heightmap:Dictionary={}
		var center:Vector2=job.rect.get_center()
		var origin:=Vector3(center.x,0,center.y)
		var step:float=GRID_STEPS[int(job.lod)]
		var height:Callable=job.height
		var regions:=parts(job.rect)
		for rect in regions:
			var xs:=axis(rect.position.x,rect.end.x,step,Rural.BOUNDS.position.x)
			var zs:=axis(rect.position.y,rect.end.y,step,Rural.BOUNDS.position.y)
			if not bool(job.get("backdrop",false)) and (absf(rect.position.x+120.0)<0.001 or absf(rect.end.x-120.0)<0.001 or absf(rect.end.x+120.0)<0.001 or absf(rect.position.x-120.0)<0.001):
				zs=merge_axis(zs,legacy_axis(rect.position.y,rect.end.y,false))
			if not bool(job.get("backdrop",false)) and (absf(rect.position.y-216.0)<0.001 or absf(rect.end.y+24.0)<0.001):
				xs=merge_axis(xs,legacy_axis(rect.position.x,rect.end.x,true))
			var base:=verts.size()
			var boundary_quads:Array[Dictionary]=[]
			var plain_top_indices:=PackedInt32Array()
			var refine_west:=bool(job.get("backdrop",false)) and absf(rect.end.x+120.0)<.001
			var refine_east:=bool(job.get("backdrop",false)) and absf(rect.position.x-120.0)<.001
			var refine_north:=bool(job.get("backdrop",false)) and absf(rect.position.y-216.0)<.001
			var refined_edges:Dictionary={}
			var heights:=PackedFloat64Array()
			heights.resize(xs.size()*zs.size())
			for iz in zs.size():
				for ix in xs.size():heights[iz*xs.size()+ix]=height_at(height,xs[ix],zs[iz])
			# Regular whole cells use the engine's specialized terrain shape.
			# Irregular exact legacy seams retain their real triangle topology.
			var regular:bool=regions.size()==1 and rect==job.rect and xs.size()==roundi(rect.size.x/step)+1 and zs.size()==roundi(rect.size.y/step)+1
			if job.physics and regular:
				var values:=PackedFloat32Array()
				values.resize(heights.size())
				for index in heights.size():values[index]=heights[index]/step
				heightmap={"width":xs.size(),"depth":zs.size(),"step":step,"data":values}
			for iz in zs.size():
				for ix in xs.size():
					var x:float=xs[ix];var z:float=zs[iz]
					var y:float=heights[iz*xs.size()+ix]
					var n:Vector3
					if ix==0 or iz==0 or ix==xs.size()-1 or iz==zs.size()-1:
						# Shared edge normals use the same spacing at every LOD.
						n=Vector3(float(height.call(x-.3,z))-float(height.call(x+.3,z)),.6,float(height.call(x,z-.3))-float(height.call(x,z+.3))).normalized()
					else:
						n=Vector3((heights[iz*xs.size()+ix-1]-heights[iz*xs.size()+ix+1])/(xs[ix+1]-xs[ix-1]),1.0,(heights[(iz-1)*xs.size()+ix]-heights[(iz+1)*xs.size()+ix])/(zs[iz+1]-zs[iz-1])).normalized()
					verts.append(Vector3(x,y,z)-origin);normals.append(n)
					var tangent:=Vector3.RIGHT.slide(n).normalized()
					tangents.append_array(PackedFloat32Array([tangent.x,tangent.y,tangent.z,-1.0]))
					var road:=Rural.street_sample(x,z)
					var road_weight:=1.0-smoothstep(road.z-0.2,road.z+1.2,road.x)
					var biome:float={&"shore":0.0,&"meadow":0.2,&"orchard":0.4,&"riparian":0.6,&"pasture":0.8,&"mountain":1.0}.get(Rural.biome(x,z),0.2)
					colors.append(Color(road_weight,smoothstep(0.12,0.38,1.0-n.y),biome,1.0))
					uvs.append(Vector2(x,z)*0.25)
					if ix>0 and iz>0:
						var a:=base+iz*xs.size()+ix-xs.size()-1
						var top:=PackedInt32Array([a,a+1,a+xs.size()+1,a,a+xs.size()+1,a+xs.size()])
						# The native Godot heightmap uses the other diagonal.
						# Match its real triangles, not just its corner heights.
						if regular:top=PackedInt32Array([a,a+1,a+xs.size(),a+1,a+xs.size()+1,a+xs.size()])
						if bool(job.get("backdrop",false)):
							var touches_edge:=(((refine_west and ix==xs.size()-1) or (refine_east and ix==1)) and zs[iz-1]<216.0 and zs[iz]>-24.0) or (refine_north and iz==1 and xs[ix-1]>=-120.0 and xs[ix]<=120.0)
							if touches_edge:boundary_quads.append({"quad":PackedInt32Array([a,a+1,a+xs.size()+1,a+xs.size()]),"offset":plain_top_indices.size()})
							plain_top_indices.append_array(PackedInt32Array([a,a+1,a+xs.size()+1,a,a+xs.size()+1,a+xs.size()]))
						else:indices.append_array(top)
						if job.physics and heightmap.is_empty():
							for index in top:faces.append(verts[index])
			# Only the coarse horizon's legacy-facing triangles need refinement.
			# A32m chord across the resident1.0/1.2m edge can rise above its
			# valley and expose a false vertical wall. Fan those edge triangles
			# through the existing legacy vertices; keep the rest of the world
			# coarse. This changes no height callable, detail mesh or collision.
			var read_offset:=0
			for boundary:Dictionary in boundary_quads:
				var quad:PackedInt32Array=boundary.quad
				indices.append_array(plain_top_indices.slice(read_offset,int(boundary.offset)))
				read_offset=int(boundary.offset)+6
				var split_side:=-1
				var values:=PackedFloat32Array()
				for side in 4:
					var va:Vector3=verts[quad[side]]+origin
					var vb:Vector3=verts[quad[(side+1)%4]]+origin
					var vertical:=absf(va.x-vb.x)<.001 and (absf(va.x+120.0)<.001 or absf(va.x-120.0)<.001)
					var horizontal:=absf(va.z-vb.z)<.001 and absf(va.z-216.0)<.001 and minf(va.x,vb.x)>=-120.001 and maxf(va.x,vb.x)<=120.001
					if vertical:values=merge_axis(PackedFloat32Array(),legacy_axis(minf(va.z,vb.z),maxf(va.z,vb.z),false))
					elif horizontal:values=merge_axis(PackedFloat32Array(),legacy_axis(minf(va.x,vb.x),maxf(va.x,vb.x),true))
					else:continue
					if values.is_empty():continue
					split_side=side
					if (vertical and va.z>vb.z) or (horizontal and va.x>vb.x):values.reverse()
					break
				if split_side<0:
					indices.append_array(PackedInt32Array([quad[0],quad[1],quad[2],quad[0],quad[2],quad[3]]))
					continue
				var a:int=quad[split_side];var b:int=quad[(split_side+1)%4]
				var va:Vector3=verts[a]+origin;var vb:Vector3=verts[b]+origin
				var side_vertices:=PackedInt32Array([a])
				for value in values:
					var x:float=va.x if absf(va.x-vb.x)<.001 else value
					var z:float=value if absf(va.x-vb.x)<.001 else va.z
					var y:=height_at(height,x,z)
					var n:=Vector3(float(height.call(x-.3,z))-float(height.call(x+.3,z)),.6,float(height.call(x,z-.3))-float(height.call(x,z+.3))).normalized()
					side_vertices.append(verts.size());verts.append(Vector3(x,y,z)-origin);normals.append(n)
					var tangent:=Vector3.RIGHT.slide(n).normalized()
					tangents.append_array(PackedFloat32Array([tangent.x,tangent.y,tangent.z,-1.0]))
					var road:=Rural.street_sample(x,z)
					var road_weight:=1.0-smoothstep(road.z-.2,road.z+1.2,road.x)
					var biome:float={&"shore":0.0,&"meadow":.2,&"orchard":.4,&"riparian":.6,&"pasture":.8,&"mountain":1.0}.get(Rural.biome(x,z),.2)
					colors.append(Color(road_weight,smoothstep(.12,.38,1.0-n.y),biome,1.0));uvs.append(Vector2(x,z)*.25)
				side_vertices.append(b)
				refined_edges[Vector2i(a,b)]=side_vertices
				# Fan from the opposite corner; the unchanged other triangle
				# keeps the original diagonal and winding of this boundary quad.
				var anchor:int=quad[2] if split_side in [0,3] else quad[0]
				for i in side_vertices.size()-1:
					indices.append_array(PackedInt32Array([side_vertices[i],side_vertices[i+1],anchor]))
				if split_side in [0,1]:indices.append_array(PackedInt32Array([quad[0],quad[2],quad[3]]))
				else:indices.append_array(PackedInt32Array([quad[0],quad[1],quad[2]]))
			indices.append_array(plain_top_indices.slice(read_offset))
			# Skirts are render-only. They cover coarse/fine T-junctions without
			# becoming invisible walls in the player's or suspension's physics.
			var edge:=PackedInt32Array()
			for ix in xs.size():edge.append(base+ix)
			for iz in range(1,zs.size()):edge.append(base+iz*xs.size()+xs.size()-1)
			for ix in range(xs.size()-2,-1,-1):edge.append(base+(zs.size()-1)*xs.size()+ix)
			for iz in range(zs.size()-2,0,-1):edge.append(base+iz*xs.size())
			if not refined_edges.is_empty():
				var exact_edge:=PackedInt32Array()
				for i in edge.size():
					var a:=edge[i];var b:=edge[(i+1)%edge.size()]
					var points:PackedInt32Array=refined_edges.get(Vector2i(a,b),PackedInt32Array())
					if points.is_empty() and refined_edges.has(Vector2i(b,a)):
						points=refined_edges[Vector2i(b,a)].duplicate();points.reverse()
					if points.is_empty():exact_edge.append(a)
					else:
						for k in points.size()-1:exact_edge.append(points[k])
				edge=exact_edge
			for i in edge.size():
				var a:=edge[i];var b:=edge[(i+1)%edge.size()]
				var lower:=verts.size()
				for source in [a,b]:
					verts.append(verts[source]-Vector3.UP*SKIRT_DEPTH)
					normals.append(normals[source]);colors.append(colors[source]);uvs.append(uvs[source])
					tangents.append_array(PackedFloat32Array([1.0,0.0,0.0,-1.0]))
				indices.append_array(PackedInt32Array([a,lower,b,b,lower,lower+1]))
			if bool(job.get("backdrop",false)):
				# A covered64m cell can expose a coarse edge ABOVE fine terrain.
				# Fine downward skirts cannot close that opening. Internal walls
				# share the existing top vertices and are never collision faces.
				# Only lower wall vertices carry UV2; its interpolated axis lets
				# the shader reject walls between equal coverage states.
				var lines:Array=[]
				for ix in range(1,xs.size()-1):
					var grid:float=(xs[ix]-Rural.BOUNDS.position.x)/CELL_SIZE
					if absf(grid-roundf(grid))>.0001:continue
					var line:=PackedInt32Array()
					for iz in zs.size():line.append(base+iz*xs.size()+ix)
					lines.append({"vertices":line,"axis":Vector2.RIGHT})
				for iz in range(1,zs.size()-1):
					var grid:float=(zs[iz]-Rural.BOUNDS.position.y)/CELL_SIZE
					if absf(grid-roundf(grid))>.0001:continue
					var line:=PackedInt32Array()
					for ix in xs.size():line.append(base+iz*xs.size()+ix)
					lines.append({"vertices":line,"axis":Vector2.DOWN})
				coverage_edges.resize(verts.size())
				for line:Dictionary in lines:
					var lower:=verts.size()
					for source:int in line.vertices:
						verts.append(verts[source]-Vector3.UP*SKIRT_DEPTH)
						normals.append(normals[source]);colors.append(colors[source]);uvs.append(uvs[source])
						tangents.append_array(PackedFloat32Array([1.0,0.0,0.0,-1.0]))
						coverage_edges.append(line.axis)
					for i in line.vertices.size()-1:
						var a:int=line.vertices[i];var b:int=line.vertices[i+1]
						var low:int=lower+i
						# Either neighbour can be the visible loaded cell.
						indices.append_array(PackedInt32Array([a,low,b,b,low,low+1,a,b,low,b,low+1,low]))
						coverage_quads+=1
		var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_TANGENT]=tangents;arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_TEX_UV]=uvs;arrays[Mesh.ARRAY_INDEX]=indices
		if not coverage_edges.is_empty():arrays[Mesh.ARRAY_TEX_UV2]=coverage_edges
		return {"cell":job.cell,"lod":job.lod,"physics":job.physics,"backdrop":bool(job.get("backdrop",false)),"coverage_skirt_quads":coverage_quads,"serial":job.serial,"origin":origin,"arrays":arrays,"faces":faces,"heightmap":heightmap,"vertices":verts.size(),"triangles":indices.size()/3,"bytes":verts.size()*64+indices.size()*4+faces.size()*12+coverage_edges.size()*8+(heightmap.data.size()*4 if not heightmap.is_empty() else 0),"worker_ms":float(Time.get_ticks_usec()-began)/1000.0,"worker_main":Thread.is_main_thread()}
