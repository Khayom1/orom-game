extends Node3D
## Surface-bound tread impressions: one finite instanced pool, actual player
## support transitions, and a tiny per-instance conformed-vertex texture.
const Shore = preload("res://game/shore.gd")
const CAPACITY := 60
const COLS := 3
const ROWS := 5
const TREAD_SIZE := Vector2(.142,.316)
const SURFACE_BIAS := .0015
var prints := MultiMesh.new()
var print_material := ShaderMaterial.new()
var cursor := 0
var total_stamps := 0
var last_tread := Transform3D.IDENTITY
var elapsed := 0.0
var patches: Array[MultiMeshInstance3D] = []
var records: Array[Dictionary] = []
var surface_vertices: Image
var surface_texture: ImageTexture
var tracked_player: CharacterBody3D
var _planted := {-1.0:false,1.0:false}
var _last_sole: Dictionary = {}
var _was_grounded := false
var _landing_time := 0.0

func _ready() -> void:
	prints.transform_format = MultiMesh.TRANSFORM_3D
	prints.use_custom_data = true
	prints.mesh = _tread_mesh()
	prints.instance_count = CAPACITY
	records.resize(CAPACITY)
	for i in CAPACITY:
		prints.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0,-30,0)))
		records[i] = {}
	surface_vertices = Image.create(COLS,ROWS*CAPACITY,false,Image.FORMAT_RGBF)
	surface_texture = ImageTexture.create_from_image(surface_vertices)
	var batch := MultiMeshInstance3D.new()
	batch.name = "GroundImpressions"
	batch.multimesh = prints
	print_material.shader = preload("res://shaders/footprints.gdshader")
	print_material.set_shader_parameter("surface_vertices",surface_texture)
	batch.material_override = print_material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.extra_cull_margin = .03
	add_child(batch)
	_shingle()

func _tread_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for z in ROWS:
		for x in COLS:
			var p:=Vector2(float(x)/(COLS-1),float(z)/(ROWS-1))
			vertices.append(Vector3((p.x-.5)*TREAD_SIZE.x,0,(p.y-.5)*TREAD_SIZE.y))
			normals.append(Vector3.UP);uv.append(p)
			if x<COLS-1 and z<ROWS-1:
				var a:=z*COLS+x
				indices.append_array(PackedInt32Array([a,a+1,a+COLS+1,a,a+COLS+1,a+COLS]))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func track_player(actor: CharacterBody3D) -> void:
	tracked_player=actor
	# Player evaluates its authored skeleton in physics. Observe that same pose,
	# including its landing, after that step instead of sampling the old frame.
	process_physics_priority=actor.process_physics_priority+10
	_planted={-1.0:false,1.0:false};_last_sole.clear()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(tracked_player):return
	var grounded:=tracked_player.is_on_floor()
	if grounded and not _was_grounded:_landing_time=.20
	_was_grounded=grounded
	_landing_time=maxf(0.0,_landing_time-delta)
	if not tracked_player.enabled or not grounded or tracked_player.sitting or tracked_player.in_water or tracked_player.swimming or (tracked_player.locomotion_speed<.12 and _landing_time<=0.0):
		_planted={-1.0:false,1.0:false}
		return
	var avatar:Node3D=tracked_player.avatar
	if avatar==null or not avatar.has_method("get_foot_contact"):return
	for side in [-1.0,1.0]:
		var contact:Dictionary=avatar.get_foot_contact(side)
		if contact.is_empty() or not contact.get("supported",false):
			# A 6cm release threshold prevents support/no-support noise at a sole
			# edge from stamping repeatedly while the planted foot remains there.
			if contact.is_empty() or absf(float(contact.get("clearance",INF)))>.06 or contact.get("sole_up",Vector3.ZERO).dot(contact.get("normal",Vector3.UP))<.65:
				_planted[side]=false
			continue
		if bool(_planted[side]):continue
		_planted[side]=true
		var sole:Vector3=contact.sole
		if _last_sole.has(side) and sole.distance_to(_last_sole[side])<.18:continue
		if stamp_contact(contact):_last_sole[side]=sole

func _sand_receiver(hit: Dictionary) -> bool:
	if hit.is_empty():return false
	var at:Vector3=hit.position
	if not at.is_finite() or at.y<=.008 or absf(at.x)>Shore.EXTENT_X or at.z<Shore.MIN_Z or at.z>Shore.MAX_Z:return false
	if Shore.surface(at)!=&"sand" or (hit.normal as Vector3).y<.72:return false
	var ancestor:=hit.get("collider") as Node
	while ancestor!=null:
		if ancestor.has_meta("orom_shore_terrain"):return true
		ancestor=ancestor.get_parent()
	return false

func _support(at: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.24,at-Vector3.UP*.28,1|16))

func stamp_contact(contact: Dictionary) -> bool:
	if not contact.get("supported",false) or not _sand_receiver(contact):return false
	var ok:=_place(contact.position,contact.forward,float(contact.side),.93)
	if ok:
		var slot:=(cursor+CAPACITY-1)%CAPACITY
		records[slot].source="evaluated_player_sole"
		records[slot].sole=contact.sole
		records[slot].sole_clearance=contact.clearance
	return ok

func stamp(at: Vector3, yaw: float, foot: float) -> bool:
	# Existing distant guest cadence remains an approximation; its marks still
	# require actual sand collision and conform to exactly that visible surface.
	if not at.is_finite() or not is_finite(yaw) or not is_finite(foot) or is_zero_approx(foot):return false
	var side:=signf(foot)
	var orientation:=Basis(Vector3.UP,yaw)
	return _place(at+orientation.x*(.108*side),orientation*Vector3.FORWARD,side,.86)

func _place(at: Vector3, forward: Vector3, side: float, strength: float) -> bool:
	var hit:=_support(at)
	if not _sand_receiver(hit):return false
	var normal:Vector3=hit.normal
	forward=forward.slide(normal).normalized()
	if forward.length_squared()<.9:return false
	var pose:=Transform3D(Basis.looking_at(forward,normal),hit.position+normal*SURFACE_BIAS)
	var inverse:=pose.affine_inverse()
	var local_vertices:=PackedVector3Array()
	var world_vertices:=PackedVector3Array()
	# Validate every sample before mutating the pool. A rock, raised prop, wood,
	# gravel, water edge or unsupported lip cannot receive a floating quad.
	for z in ROWS:
		for x in COLS:
			var local:=Vector3((float(x)/(COLS-1)-.5)*TREAD_SIZE.x,0,(float(z)/(ROWS-1)-.5)*TREAD_SIZE.y)
			var ground:=_support(pose*local)
			if not _sand_receiver(ground):return false
			var world:Vector3=ground.position+(ground.normal as Vector3)*SURFACE_BIAS
			world_vertices.append(world);local_vertices.append(inverse*world)
	for z in ROWS:
		for x in COLS:
			var value:=local_vertices[z*COLS+x]
			surface_vertices.set_pixel(x,cursor*ROWS+z,Color(value.x,value.y,value.z,1))
	surface_texture.update(surface_vertices)
	last_tread=pose
	prints.set_instance_transform(cursor,pose)
	var lifetime:=lerpf(2.8,32.0,smoothstep(.02,.34,(hit.position as Vector3).y))
	prints.set_instance_custom_data(cursor,Color(elapsed,lifetime,strength,side))
	records[cursor]={"sequence":total_stamps+1,"transform":pose,"normal":normal,"vertices":world_vertices,"born":elapsed,"lifetime":lifetime,"strength":strength,"side":side,"source":"guest_support_projection"}
	cursor=(cursor+1)%CAPACITY;total_stamps+=1
	return true

func advance(delta: float, rain: float) -> void:
	if not is_finite(delta) or not is_finite(rain):return
	elapsed += maxf(delta,0.0)*(1.0+2.7*clampf(rain,0.0,1.0))
	print_material.set_shader_parameter("elapsed",elapsed)
	print_material.set_shader_parameter("rain",clampf(rain,0.0,1.0))

func _shingle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 74551
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.rings = 3
	mesh.radial_segments = 6
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.roughness = 0.67
	stone.metallic_specular = 0.14
	mesh.material = stone
	var palette := [Color("695a48"), Color("9d866b"), Color("463c35"), Color("585353"), Color("bbb09a"), Color("796051")]
	for cell in range(-10, 10):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = mesh
		batch.instance_count = 140 if absi(cell) < 3 else 60
		var bar := rng.randf_range(0.04, 2.1)
		for i in batch.instance_count:
			var x := cell * 12.0 + rng.randf_range(0.0, 12.0)
			var z := Shore.waterline(x) + bar + rng.randfn(0.0, 0.40) + 0.29 * sin(x * 1.85)
			if i % 6 == 0: z += rng.randf_range(0.07, 3.8)
			var radius := rng.randf_range(0.024, 0.099)
			var shape := Vector3(radius * rng.randf_range(0.84,1.45),radius * 0.44,radius * 0.78)
			var orientation := Basis(Vector3.UP, rng.randf_range(-PI, PI)) * Basis.from_scale(shape)
			batch.set_instance_transform(i, Transform3D(orientation, Vector3(x, Shore.height(x,z)+radius*0.059, z)))
			batch.set_instance_color(i, palette[rng.randi_range(0,palette.size()-1)])
		var rocks := MultiMeshInstance3D.new()
		rocks.multimesh = batch
		rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rocks.visibility_range_end = 21.0
		add_child(rocks)
		patches.append(rocks)

func set_quality(q: int) -> void:
	for patch in patches:
		var batch := patch.multimesh
		batch.visible_instance_count = int(batch.instance_count * [0.52,0.82,1.0][q])
		patch.visibility_range_end = [13.0, 20.0, 29.0][q]
