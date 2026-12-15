extends Node3D
## Thirty original orchard trees partitioned into fixed-capacity visual buckets.
## Physics and the two existing cheap shadow batches remain with the landmark.
## This is local render detail, independent of the LAN observer residency union.
const NEAR_DISTANCE:=25.0
const MID_DISTANCE:=75.0
const FAR_DISTANCE:=190.0
const ENTRY_GUARD:=0.5
const EXIT_GUARD:=2.5
const CAMERA_STEP:=0.25
const CHECK_INTERVAL:=0.25
const WIND_MARGIN:=0.25 # Authored leaf excursion at maximum wind is below0.18m.
var buckets:Array[MultiMeshInstance3D]=[]
var transforms:Array[Transform3D]=[]
var membership:=PackedInt32Array()
var _members:Array[PackedInt32Array]=[]
var _tree_bounds:Array[AABB]=[]
var _world_bounds:Array[AABB]=[]
var _camera_source:Callable
var _last_cameras:=PackedInt64Array()
var _last_positions:=PackedVector3Array()
var _last_transform:=Transform3D.IDENTITY
var _clock:=0.0
var _checks:=0
var _uploads:=0
var _transform_writes:=0
var _triangle_counts:=PackedInt32Array()
var _classification_peak_usec:=0
var _upload_peak_usec:=0

func configure(lods:Array,bark:Material,leaves:Material,positions:Array[Transform3D],camera_source:Callable)->void:
	assert(buckets.is_empty() and lods.size()==3 and positions.size()<=30)
	transforms.assign(positions)
	_camera_source=camera_source
	membership.resize(transforms.size());membership.fill(-1)
	var source_bounds:=AABB()
	var first:=true
	for lod in lods:
		var triangles:=0
		for mesh:ArrayMesh in lod:
			source_bounds=mesh.get_aabb() if first else source_bounds.merge(mesh.get_aabb());first=false
			for surface in mesh.get_surface_count():triangles+=mesh.surface_get_array_index_len(surface)/3
		_triangle_counts.append(triangles)
	var all_bounds:=AABB()
	first=true
	for pose in transforms:
		var bound:AABB=(pose*source_bounds).grow(WIND_MARGIN)
		_tree_bounds.append(bound)
		all_bounds=bound if first else all_bounds.merge(bound);first=false
	for lod in 3:
		_members.append(PackedInt32Array())
		for layer in 2:
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=lods[lod][layer];mm.instance_count=transforms.size()
			mm.visible_instance_count=0;mm.custom_aabb=all_bounds
			var visual:=MultiMeshInstance3D.new();visual.name="TreeLOD%d_%d"%[lod,layer]
			visual.multimesh=mm;visual.material_override=bark if layer==0 else leaves
			visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Manual selection owns distance; whole-batch range_begin would hide
			# correct mid/far members near the shared AABB centre.
			visual.visibility_range_begin=0;visual.visibility_range_end=0
			visual.visible=false;add_child(visual);buckets.append(visual)
	_rebuild_world_bounds()
	process_priority=200 # After ordinary player/car/phone camera pose updates.
	update_from_cameras(0.0,true)

func _rebuild_world_bounds()->void:
	_last_transform=global_transform
	_world_bounds.clear()
	for bound in _tree_bounds:_world_bounds.append(global_transform*bound)

func _process(delta:float)->void:update_from_cameras(delta)

func update_from_cameras(delta:float=0.0,force:=false)->void:
	if buckets.is_empty():return
	_clock+=delta
	var cameras:Array=_camera_source.call() if _camera_source.is_valid() else []
	var ids:=PackedInt64Array()
	var positions:=PackedVector3Array()
	for camera in cameras:
		if camera is Camera3D and is_instance_valid(camera) and camera.is_inside_tree() and ids.size()<2:
			ids.append(camera.get_instance_id());positions.append(camera.global_position)
	var moved:=ids!=_last_cameras or positions.size()!=_last_positions.size()
	if not moved:
		for i in positions.size():
			if positions[i].distance_squared_to(_last_positions[i])>CAMERA_STEP*CAMERA_STEP:moved=true;break
	if global_transform!=_last_transform:
		_rebuild_world_bounds();moved=true
	if not force and not moved and _clock<CHECK_INTERVAL:return
	_clock=0;_last_cameras=ids;_last_positions=positions
	var started:=Time.get_ticks_usec()
	var next:Array[PackedInt32Array]=[PackedInt32Array(),PackedInt32Array(),PackedInt32Array()]
	for id in transforms.size():
		var distance:=INF
		var bound:=_world_bounds[id]
		for eye in positions:
			# Conservative canopy distance preserves close branches as well as
			# trunks; world-space bounds include the wind excursion.
			var nearest:=eye.clamp(bound.position,bound.end)
			distance=minf(distance,eye.distance_to(nearest))
		var lod:=_choose_lod(distance,membership[id])
		membership[id]=lod
		if lod<3:next[lod].append(id)
	_checks+=1
	_classification_peak_usec=maxi(_classification_peak_usec,Time.get_ticks_usec()-started)
	for lod in 3:
		if next[lod]!=_members[lod]:_members[lod]=next[lod];_publish(lod)

static func _choose_lod(distance:float,previous:int)->int:
	var selected:=0 if distance<=NEAR_DISTANCE+ENTRY_GUARD else (1 if distance<=MID_DISTANCE+ENTRY_GUARD else (2 if distance<=FAR_DISTANCE+ENTRY_GUARD else 3))
	# Hysteresis only retains greater detail. Entry guard0.5m exceeds the
	# camera movement check threshold0.25m, protecting all close canopies.
	if previous==0 and distance<=NEAR_DISTANCE+EXIT_GUARD:return 0
	if previous==1 and selected>=1 and distance<=MID_DISTANCE+EXIT_GUARD:return 1
	if previous==2 and selected>=2 and distance<=FAR_DISTANCE+EXIT_GUARD:return 2
	return selected

func _publish(lod:int)->void:
	var started:=Time.get_ticks_usec()
	var ids:=_members[lod]
	for layer in 2:
		var visual:=buckets[lod*2+layer]
		var mm:=visual.multimesh
		for slot in ids.size():
			mm.set_instance_transform(slot,transforms[ids[slot]]);_transform_writes+=1
		mm.visible_instance_count=ids.size()
		# A compacted slot can contain a different stable tree; never interpolate
		# that static transform from the previous slot occupant.
		mm.reset_instances_physics_interpolation()
		visual.visible=not ids.is_empty()
	_uploads+=1
	_upload_peak_usec=maxi(_upload_peak_usec,Time.get_ticks_usec()-started)

func diagnostics()->Dictionary:
	var triangles:=0
	var counts:Array[int]=[]
	var draw_calls:=0
	for lod in 3:
		var count:=_members[lod].size();counts.append(count)
		triangles+=count*_triangle_counts[lod]
		if count>0:draw_calls+=2
	return {"trees":transforms.size(),"lod_counts":counts,"ids_by_lod":_members.duplicate(true),"membership":membership,"triangle_counts":_triangle_counts,"color_resource_triangles":triangles,"color_batches":draw_calls,"checks":_checks,"bucket_uploads":_uploads,"transform_writes":_transform_writes,"classification_peak_ms":_classification_peak_usec/1000.0,"upload_peak_ms":_upload_peak_usec/1000.0,"camera_count":_last_cameras.size(),"capacity_per_bucket":transforms.size(),"wind_margin":WIND_MARGIN,"scope":"Local visual membership only; resource counts are not whole-frame or hardware FPS."}
