extends Node3D
## X east, Z south, origin the public mosque pin. Y zero = BASE_EGM2008_M.
## A finite patch, not the legal village boundary. Never use as a survey.
const SOURCE = preload("grid.gd")
const MICRO = preload("micro.webp")
const MACRO = preload("fields.webp")
const COVER = preload("garden_cover.webp")
const LANE_CONTACT = preload("lane_contact.png")
const GROUND_SHADER = preload("earth.gdshader")
const HALF := 960.0
const STEP := 30.0
const COUNT := 65
const SUBDIV := 10
const CHUNK_CELLS := 16
var _bytes := Marshalls.base64_to_raw(SOURCE.OFFSETS_B64)
# The historical 65×65 source never changes. Preserve the original double
# multiply exactly; avoid decoding the same little-endian samples per actor.
var _source_metres := _decode_source(_bytes)
var _grade_slot := PackedInt32Array()
var _grade_samples := PackedFloat64Array()
const GRADE_STRIDE := SUBDIV+1
var _local_pads: Array[Dictionary] = []
var _bins: Dictionary = {}
var _terrain_root: Node3D
var chunk_count := 0
var tri_count := 0
var fine_cell_count := 0
@export var make_collision: bool = true

func _ready() -> void:
	_rebuild()

func contains_xz(x: float, z: float) -> bool:
	return absf(x) <= HALF and absf(z) <= HALF

static func _decode_source(data:PackedByteArray)->PackedFloat64Array:
	var h:=PackedFloat64Array()
	h.resize(COUNT*COUNT)
	for i in h.size(): h[i]=float(data.decode_s16(2*i))*.01
	return h

func _grid_point(ix: int, iz: int) -> float:
	return _source_metres[iz*COUNT+ix]

func _cell(v: float) -> int:
	return clampi(floori((v+HALF)/STEP),0,COUNT-2)

func ungraded_height_local(x: float, z: float) -> float:
	if not contains_xz(x,z):
		return NAN
	return _base_of_cell(x,z,_cell(x),_cell(z))

func _base_of_cell(x:float,z:float,ix:int,iz:int)->float:
	var fx := (x+HALF)/STEP-float(ix)
	var fz := (z+HALF)/STEP-float(iz)
	# Mesh and collision share the NW/SE diagonal. The fourth corner has zero
	# weight: don't decode it. Preserve the original accumulation order exactly.
	var a := _grid_point(ix,iz)
	var d := _grid_point(ix+1,iz+1)
	if fx >= fz:
		return a*(1.0-fx)+_grid_point(ix+1,iz)*(fx-fz)+d*fz
	return a*(1.0-fz)+_grid_point(ix,iz+1)*(fz-fx)+d*fx

func _v2(v: Variant) -> Vector2:
	if v is Vector2: return v
	if v is Array and v.size()==2: return Vector2(float(v[0]),float(v[1]))
	return Vector2(INF,INF)

func configure_pads(recipes: Array) -> void:
	# Sizes are full spans. World offsets under Godot yaw: (c*x+s*z,-s*x+c*z).
	_local_pads.clear()
	_bins.clear()
	for raw in recipes:
		if not raw is Dictionary: continue
		var center := _v2(raw.get("center",null))
		var size_m := _v2(raw.get("size",null))
		if not center.is_finite() or not size_m.is_finite() or minf(size_m.x,size_m.y)<=0.0: continue
		if not contains_xz(center.x,center.y): continue
		var yaw := float(raw.get("yaw",0))
		var feather := clampf(float(raw.get("feather",4.0)),1.0,16.0)
		var base_y := float(raw.get("y",ungraded_height_local(center.x,center.y)))
		if not is_finite(base_y) or not is_finite(yaw): continue
		var cs := cos(yaw)
		var sn := sin(yaw)
		var half := size_m*0.5
		var rec := {"c":center,"h":half,"cos":cs,"sin":sn,"f":feather,"y":base_y}
		var k := _local_pads.size()
		_local_pads.append(rec)
		var bx := absf(cs)*half.x+absf(sn)*half.y+feather+0.01
		var bz := absf(sn)*half.x+absf(cs)*half.y+feather+0.01
		for j in range(_cell(center.y-bz),_cell(center.y+bz)+1):
			for i in range(_cell(center.x-bx),_cell(center.x+bx)+1):
				var key := j*(COUNT-1)+i
				if not _bins.has(key): _bins[key]=[]
				_bins[key].append(k)
	# Every configure (including an empty replacement) invalidates old grades.
	# Slots are per coarse cell, so neighboring pad recipes never alias edges.
	_grade_slot.resize((COUNT-1)*(COUNT-1))
	_grade_slot.fill(-1)
	var cursor:=0
	for key:int in _bins:
		_grade_slot[key]=cursor
		cursor+=GRADE_STRIDE*GRADE_STRIDE
	_grade_samples.resize(cursor)
	_grade_samples.fill(NAN)
	fine_cell_count=_bins.size()
	if is_node_ready(): _rebuild()

func _graded(x: float, z: float, ids: Array) -> float:
	var base := ungraded_height_local(x,z)
	var strength := 0.0
	var target := base
	for k: int in ids:
		var p: Dictionary = _local_pads[k]
		var dx: float=x-p.c.x
		var dz: float=z-p.c.y
		var u: float=absf(p.cos*dx-p.sin*dz)-p.h.x
		var v: float=absf(p.sin*dx+p.cos*dz)-p.h.y
		var dist := Vector2(maxf(0.0,u),maxf(0.0,v)).length()
		var w: float=1.0-smoothstep(0.0,p.f,dist)
		if w>strength:
			strength=w
			target=p.y
	return lerpf(base,target,strength)

func _cached_grade(slot:int,x:float,z:float,ids:Array)->float:
	var h:=_grade_samples[slot]
	if is_nan(h):
		h=_graded(x,z,ids)
		_grade_samples[slot]=h
	return h

func height_local(x: float, z: float) -> float:
	if not contains_xz(x,z): return NAN
	var ix:=_cell(x)
	var iz:=_cell(z)
	var key:=iz*(COUNT-1)+ix
	var slot:=-1 if _grade_slot.is_empty() else _grade_slot[key]
	if slot<0: return _base_of_cell(x,z,ix,iz)
	var ids:Array=_bins[key]
	var fine := STEP/float(SUBDIV)
	var xo := ix*STEP-HALF
	var zo := iz*STEP-HALF
	var i:=clampi(floori((x-xo)/fine),0,SUBDIV-1)
	var j:=clampi(floori((z-zo)/fine),0,SUBDIV-1)
	var px:=xo+i*fine
	var pz:=zo+j*fine
	# Three exact Float64 values, invalidated whenever pad recipes change.
	slot+=j*GRADE_STRIDE+i
	var fx := (x-px)/fine
	var fz := (z-pz)/fine
	var a := _cached_grade(slot,px,pz,ids)
	var d := _cached_grade(slot+GRADE_STRIDE+1,px+fine,pz+fine,ids)
	if fx >= fz:
		return a*(1.0-fx)+_cached_grade(slot+1,px+fine,pz,ids)*(fx-fz)+d*fz
	return a*(1.0-fz)+_cached_grade(slot+GRADE_STRIDE,px,pz+fine,ids)*(fz-fx)+d*fx

func absolute_height_m(x: float, z: float) -> float:
	# Historical DSM, unaffected by gameplay pads.
	return SOURCE.BASE_EGM2008_M+ungraded_height_local(x,z)

func _normal_sample(x:float,z:float) -> float:
	var ids:Array=_bins.get(_cell(z)*(COUNT-1)+_cell(x),[])
	if ids.is_empty(): return ungraded_height_local(x,z)
	return _graded(x,z,ids)

func _normal_at(x:float,z:float) -> Vector3:
	# Shading normals use the smooth analytic grading, not four complete fine-grid queries.
	# Render positions and the collision/placement API still use the same precise triangles.
	var dd:=1.0
	var left:=_normal_sample(maxf(-HALF,x-dd),z)
	var right:=_normal_sample(minf(HALF,x+dd),z)
	var top:=_normal_sample(x,maxf(-HALF,z-dd))
	var bottom:=_normal_sample(x,minf(HALF,z+dd))
	return Vector3(left-right,2.0*dd,top-bottom).normalized()

func _rebuild() -> void:
	if is_instance_valid(_terrain_root):
		remove_child(_terrain_root)
		_terrain_root.queue_free()
	_terrain_root=Node3D.new()
	_terrain_root.name="SurfaceTiles"
	add_child(_terrain_root)
	var mat:=ShaderMaterial.new()
	mat.shader=GROUND_SHADER
	if is_inside_tree() and bool(get_viewport().get_meta(&"orom_ultra",false)):
		var path:="res://assets/panj_yozgand_real/terrain/ultra_beds.res"
		var plant_path:="res://assets/panj_yozgand_real/terrain/ultra_crop.res"
		if ResourceLoader.exists(path) and ResourceLoader.exists(plant_path):
			var atlas:=load(path) as Texture2D
			var crop:=load(plant_path) as Texture2D
			if atlas!=null and crop!=null:
				mat.set_shader_parameter("plant_relief",crop)
				mat.set_shader_parameter("planted_beds",atlas)
				mat.set_shader_parameter("ultra_planted",true)
	mat.set_shader_parameter("settlement_cover",preload("res://game/yozgand/settlement_cover.res"))
	mat.set_shader_parameter("frontage_walks",preload("res://game/yozgand/frontage_walks.png"))
	mat.set_shader_parameter("macro_image", MACRO)
	mat.set_shader_parameter("detail_image", MICRO)
	mat.set_shader_parameter("dirt_study",preload("res://assets/yozgand_real/materials/packed_ground.webp"))
	mat.set_shader_parameter("soil_gravel_scan",preload("res://assets/yozgand_real/materials/road_gravel_2k.webp"))
	mat.set_shader_parameter("soil_gravel_ready",true)
	mat.set_shader_parameter("ground_contacts",preload("res://assets/yozgand_real/materials/ground_contacts.webp"))
	mat.set_shader_parameter("garden_cover", COVER)
	mat.set_shader_parameter("lane_contact", LANE_CONTACT)
	var no_garden:=mat.duplicate() as ShaderMaterial
	no_garden.set_shader_parameter("garden_enabled",false)
	mat.set_shader_parameter("garden_enabled",true)
	chunk_count=0
	tri_count=0
	for rz in range(0,COUNT-1,CHUNK_CELLS):
		for rx in range(0,COUNT-1,CHUNK_CELLS):
			var origin:=Vector2(rx*STEP-HALF,rz*STEP-HALF)
			var end:=origin+Vector2.ONE*(CHUNK_CELLS*STEP)
			# Strictly outside the original inclusive authored garden mask;
			# same mesh, source textures and shader arithmetic elsewhere.
			var outside:=end.x< -360. or origin.x>560. or end.y< -505. or origin.y>415.
			_make_chunk(rx,rz,no_garden if outside else mat)

func _make_chunk(rx:int,rz:int,mat:Material) -> void:
	var verts:=PackedVector3Array()
	var norms:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var registry:Dictionary={}
	var fine:=STEP/float(SUBDIV)
	for j in range(rz,rz+CHUNK_CELLS):
		for i in range(rx,rx+CHUNK_CELLS):
			var ids:Array=_bins.get(j*(COUNT-1)+i,[])
			var sub:int=1 if ids.is_empty() else SUBDIV
			var stride:int=SUBDIV if sub==1 else 1
			var first_row:=PackedInt32Array()
			for sj in range(sub+1):
				var row:=PackedInt32Array()
				for si in range(sub+1):
					var gx:=i*SUBDIV+si*stride
					var gz:=j*SUBDIV+sj*stride
					var key:int=gz*((COUNT-1)*SUBDIV+1)+gx
					var idx:int=registry.get(key,-1)
					if idx<0:
						idx=verts.size()
						registry[key]=idx
						var x:=float(gx)*fine-HALF
						var z:=float(gz)*fine-HALF
						var h:=_base_of_cell(x,z,_cell(x),_cell(z)) if ids.is_empty() else _cached_grade(_grade_slot[j*(COUNT-1)+i]+sj*GRADE_STRIDE+si,x,z,ids)
						verts.append(Vector3(x,h,z))
						norms.append(_normal_at(x,z))
						uvs.append(Vector2((x+HALF)/(2.0*HALF),(z+HALF)/(2.0*HALF)))
					row.append(idx)
					if sj>0 and si>0:
						var a:=first_row[si-1]
						var b:=first_row[si]
						var c:=row[si-1]
						var d:=row[si]
						indices.append(a);indices.append(b);indices.append(d)
						indices.append(a);indices.append(d);indices.append(c)
				first_row=row
	var arr: Array=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_NORMAL]=norms
	arr[Mesh.ARRAY_TEX_UV]=uvs
	arr[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	mesh.surface_set_material(0,mat)
	var vis:=MeshInstance3D.new()
	vis.name="Soil_%02d_%02d" % [rx,rz]
	vis.mesh=mesh
	vis.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terrain_root.add_child(vis)
	if make_collision:
		var col:=CollisionShape3D.new()
		col.shape=mesh.create_trimesh_shape()
		var body:=StaticBody3D.new()
		body.name="SoilBody"
		body.collision_layer=1
		body.collision_mask=0
		vis.add_child(body)
		body.add_child(col)
	tri_count+=indices.size()/3
	chunk_count+=1
