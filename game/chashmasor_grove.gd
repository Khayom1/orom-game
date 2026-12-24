extends Node3D
## Chashmasor's 45 surveyed trees. Each pole stays fixed; only rendering
## membership changes. One surface/material per nonempty bin, and one cheap
## shadow-only batch close to the two actual render cameras.
const TreeMaker = preload("res://game/chashmasor_tree_mesh.gd")
const ART=preload("res://assets/yozgand_real/anatomical_trees/tree_bank.gd")
const RADII := [13.5,29.0,185.0]
const SHADOW_DISTANCE := 17.0
const HYSTERESIS := 1.28
const POSITION_STEP := .37
const ANGLE_DOT := .999955
const FRUSTUM_PAD := 1.4
const MAX_REFRESH := .24
const NONE := 3
const SHADE := 3
const WIND_BOUND := .36
static var _geometry:Dictionary={}
var _poses:Array[Transform3D]=[]
var _bounds:Array[AABB]=[]
var _world_bounds:Array[AABB]=[]
var _buckets:Array[MultiMeshInstance3D]=[]
var _members:Array[PackedInt32Array]=[]
var _family:PackedColorArray=PackedColorArray()
var _assignment:PackedInt32Array=PackedInt32Array()
var _shade_assignment:PackedByteArray=PackedByteArray()
var _tris:PackedInt32Array=PackedInt32Array()
var _photos:Array[Camera3D]=[]
var _old_camera:PackedInt64Array=PackedInt64Array()
var _old_pose:Array[Transform3D]=[]
var _old_optics:Array[Vector4]=[]
var _camera_source:Callable
var _old_global:Transform3D
var _mat:ShaderMaterial
var _far_mat:ShaderMaterial
var _shade_tris:=0
var _clock:=0.0
var _checks:=0
var _uploads:=0
var _writes:=0
var _peak_usec:=0

func configure(poses:Array[Transform3D],camera_source:Callable)->void:
	assert(_buckets.is_empty() and not poses.is_empty())
	_poses.assign(poses)
	_camera_source=camera_source
	if _geometry.is_empty():_geometry=TreeMaker.resources()
	var meshes:Array=_geometry.meshes
	_mat=_geometry.material
	_far_mat=_geometry.far_material
	_shade_tris=_geometry.shade.surface_get_array_index_len(0)/3
	_assignment.resize(_poses.size());_assignment.fill(NONE)
	_shade_assignment.resize(_poses.size())
	var envelope:AABB=meshes[0].get_aabb()
	for mesh:ArrayMesh in meshes:
		envelope=envelope.merge(mesh.get_aabb())
		var index_count:=mesh.surface_get_array_index_len(0)
		_tris.append((index_count if index_count>0 else mesh.surface_get_array_len(0))/3)
	var union:=AABB()
	for i in _poses.size():
		var bounds:AABB=(_poses[i]*envelope).grow(WIND_BOUND)
		_bounds.append(bounds)
		union=bounds if i==0 else union.merge(bounds)
		var hue:=sin(float(i)*2.41+.32)
		var vigor:=cos(float(i)*4.39+.21)
		_family.append(Color(1.0+hue*.11,1.0+vigor*.083,.98-hue*.12,fposmod(i*.6180339887,1.0)))
	for i in 4:
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.use_colors=true
		mm.mesh=_geometry.shade if i==SHADE else meshes[i]
		mm.instance_count=_poses.size()
		mm.visible_instance_count=0
		mm.custom_aabb=union
		var batch:=MultiMeshInstance3D.new()
		batch.name=["CrownNear","CrownMid","CrownFar","CrownShade"][i]
		batch.multimesh=mm
		batch.material_override=_far_mat if i==2 else _mat
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if i==SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visible=false
		add_child(batch)
		_buckets.append(batch)
		_members.append(PackedInt32Array())
	_rebuild_world_bounds()
	process_priority=200
	update_from_cameras(0.0,true)

func set_weather(state:Dictionary)->void:
	var amount:=clampf(float(state.get("wind",.2))*1.7,0.0,1.85)
	_mat.set_shader_parameter("wind",amount);_far_mat.set_shader_parameter("wind",amount)

func _rebuild_world_bounds()->void:
	_old_global=global_transform
	_world_bounds.clear()
	for bound in _bounds:_world_bounds.append(global_transform*bound)

func _process(delta:float)->void:
	update_from_cameras(delta)

func update_from_cameras(delta:=0.0,force:=false)->void:
	if _buckets.is_empty():return
	_clock+=delta
	_photos.clear()
	if _camera_source.is_valid():
		for camera in _camera_source.call():
			if camera is Camera3D and is_instance_valid(camera) and camera.is_inside_tree() and _photos.size()<2:
				_photos.append(camera)
	var moved:=_photos.size()!=_old_camera.size()
	if not moved:
		for i in _photos.size():
			var camera:=_photos[i]
			var pose:=camera.get_camera_transform()
			if camera.get_instance_id()!=_old_camera[i] or pose.origin.distance_squared_to(_old_pose[i].origin)>POSITION_STEP*POSITION_STEP \
					or pose.basis.z.dot(_old_pose[i].basis.z)<ANGLE_DOT or pose.basis.y.dot(_old_pose[i].basis.y)<ANGLE_DOT \
					or not _optics(camera).is_equal_approx(_old_optics[i]):
				moved=true;break
	if global_transform!=_old_global:
		_rebuild_world_bounds();moved=true
	if not force and not moved and _clock<MAX_REFRESH:return
	var started:=Time.get_ticks_usec()
	_clock=0.0
	_old_camera.clear();_old_pose.clear();_old_optics.clear()
	var frusta:Array=[]
	for camera in _photos:
		_old_camera.append(camera.get_instance_id())
		_old_pose.append(camera.get_camera_transform())
		_old_optics.append(_optics(camera))
		frusta.append(camera.get_frustum())
	var next:Array[PackedInt32Array]=[PackedInt32Array(),PackedInt32Array(),PackedInt32Array(),PackedInt32Array()]
	for i in _poses.size():
		var visible_distance_sq:=INF
		var shadow_distance_sq:=INF
		var bounds:=_world_bounds[i]
		for j in _photos.size():
			var eye:=_old_pose[j].origin
			var nearest:=eye.clamp(bounds.position,bounds.end)
			var d:=eye.distance_squared_to(nearest)
			shadow_distance_sq=minf(shadow_distance_sq,d)
			if d<visible_distance_sq and d<pow(RADII[2]+HYSTERESIS,2.) and _overlaps_frustum(bounds,frusta[j]):
				visible_distance_sq=d
		var lod:=_tier(visible_distance_sq,_assignment[i])
		_assignment[i]=lod
		if lod<NONE:next[lod].append(i)
		var shadow_range:=SHADOW_DISTANCE+(HYSTERESIS if _shade_assignment[i] else 0.0)
		_shade_assignment[i]=1 if shadow_distance_sq<=shadow_range*shadow_range else 0
		if _shade_assignment[i]:next[SHADE].append(i)
	for i in 4:
		if next[i]!=_members[i]:
			_members[i]=next[i]
			_publish(i)
	_checks+=1
	_peak_usec=maxi(_peak_usec,Time.get_ticks_usec()-started)

static func _optics(camera:Camera3D)->Vector4:
	var viewport:=camera.get_viewport().get_visible_rect().size
	return Vector4(camera.fov,camera.size,viewport.x/maxf(viewport.y,1.),float(camera.projection))

static func _overlaps_frustum(bounds:AABB,planes:Array)->bool:
	# Reject only when the camera plane's closest box corner is outside.
	# This preserves off-axis foliage and a near camera inside the canopy.
	for plane:Plane in planes:
		var n:=plane.normal
		var corner:=Vector3(bounds.position.x if n.x>=0 else bounds.end.x,
			bounds.position.y if n.y>=0 else bounds.end.y,
			bounds.position.z if n.z>=0 else bounds.end.z)
		if plane.distance_to(corner)>FRUSTUM_PAD:return false
	return true

static func _tier(distance_squared:float,previous:int)->int:
	var guard:=POSITION_STEP*1.6
	for i in 3:
		var boundary:float=RADII[i]+(HYSTERESIS if previous==i else guard)
		if distance_squared<=boundary*boundary:return i
	return NONE

func _publish(i:int)->void:
	var visual:=_buckets[i]
	var mm:=visual.multimesh
	var members:=_members[i]
	var poses:Array[Transform3D]=[];var colors:=PackedColorArray()
	for slot in members.size():
		var tree:=members[slot]
		mm.set_instance_transform(slot,_poses[tree])
		var hue:=Color(_family[tree].r,_family[tree].g,_family[tree].b,1.)
		mm.set_instance_color(slot,hue)
		if i==0:poses.append(_poses[tree]);colors.append(hue)
		mm.set_instance_custom_data(slot,_family[tree])
		_writes+=1
	mm.visible_instance_count=members.size()
	mm.reset_instances_physics_interpolation()
	visual.visible=not members.is_empty()
	if i==0:ART.refresh_close(visual,2,poses,colors,_geometry.high)
	_uploads+=1

func diagnostics()->Dictionary:
	var counts:=[_members[0].size(),_members[1].size(),_members[2].size()]
	var color_tris:=0
	var color_batches:=0
	for i in 3:
		color_tris+=counts[i]*_tris[i]
		if counts[i]>0:color_batches+=1
	return {"trees":_poses.size(),"lod_counts":counts,"total_culled":_poses.size()-counts[0]-counts[1]-counts[2],
		"lod_triangle_count":Array(_tris),"color_resource_triangles":color_tris,"color_batches":color_batches,
		"shadow_count":_members[SHADE].size(),"shadow_resource_triangles":_members[SHADE].size()*_shade_tris,
		"membership":Array(_assignment),"camera_count":_photos.size(),"checks":_checks,"uploads":_uploads,
		"instance_writes":_writes,"process_peak_ms":float(_peak_usec)/1000.0}

