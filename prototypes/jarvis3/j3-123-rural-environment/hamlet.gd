extends Node3D
## Opt-in integration seam. Seam and proxy verification live in separate tests.
## Cannot place itself in a world, publish ownership, process gameplay or register globally.

const Terrain = preload("res://terrain.gd")
const SCOPE := "j3-123-rural-environment"
const BASELINE := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const LOD_NEAR_M: float = 25.0
const LOD_FAR_M: float = 31.0
const LAND := ["TerrainNorth","TerrainSouth"]

@export var fixture_id: String = "fixture:navdara"
@export var collision_proxies: bool = false
@export var preview_lighting: bool = true
@export var preview_shadows: bool = true
@export var preview_camera: bool = true

var _asset_cache: Dictionary = {}
var _rocks: Array[Dictionary] = []
var _poses: Array[Dictionary] = []
var _tiles: Array[MeshInstance3D] = []
var _solid_boxes: Array[StaticBody3D] = []
var _error: String = ""
var _build_finished: bool = false
var _scope_id: String = ""


func _valid_scope_id(text: String) -> bool:
	if not text.begins_with("fixture:") or text.length()<9 or text.length()>80:
		return false
	for k: int in range(8,text.length()):
		if not text[k] in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._:-":
			return false
	return true


func _ready() -> void:
	if not _valid_scope_id(fixture_id):
		_error="invalid_fixture_identity"
		return
	_scope_id=fixture_id
	set_meta("jarvis3_scope",SCOPE)
	set_meta("read_only_baseline",BASELINE)
	set_meta("fictional_local_origin",_scope_id)
	var top_mat := StandardMaterial3D.new()
	top_mat.vertex_color_use_as_albedo=true
	top_mat.vertex_color_is_srgb=true
	top_mat.roughness=.97
	top_mat.metallic=0.0
	_make_tile(LAND[0],0,Terrain.SPLIT_ROW,top_mat)
	_make_tile(LAND[1],Terrain.SPLIT_ROW,Terrain.GRID_ROWS,top_mat)
	_place_hamlet()
	if preview_lighting:
		_add_light()
	if preview_camera:
		_add_camera()
	_build_finished = _error.is_empty()


func _make_tile(id: String,first: int,last: int,material: Material) -> void:
	var arrays := Terrain.tile_arrays(first,last)
	var geo := ArrayMesh.new()
	geo.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	geo.surface_set_material(0,material)
	var tile := MeshInstance3D.new()
	tile.name=id
	tile.mesh=geo
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tile)
	_tiles.append(tile)
	if collision_proxies:
		var proxy := StaticBody3D.new()
		proxy.name=id+"Proxy"
		proxy.collision_layer=1
		proxy.collision_mask=0
		proxy.set_meta("fixture_geometry_only",true)
		var surface := CollisionShape3D.new()
		surface.shape=geo.create_trimesh_shape()
		proxy.add_child(surface)
		add_child(proxy)
		_solid_boxes.append(proxy)


func _asset(path: String) -> PackedScene:
	if not _asset_cache.has(path):
		if not ResourceLoader.exists(path,"PackedScene"):
			_error="missing_pinned_dependency:"+path
			return null
		_asset_cache[path]=load(path) as PackedScene
	var result: PackedScene = _asset_cache[path]
	if result==null:
		_error="invalid_pinned_dependency:"+path
	return result


func _set_cast(n: Node, allow: bool) -> void:
	if n is MeshInstance3D:
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in n.get_children():
		_set_cast(child,allow)


func _mount(id: String,path: String,at: Vector3,yaw: float,mul: float,shadow: bool,parent_node: Node3D) -> Node3D:
	var packed := _asset(path)
	if packed==null:
		return null
	var thing := packed.instantiate() as Node3D
	if thing==null:
		_error="non_3d_pinned_dependency:"+path
		return null
	thing.name=id
	thing.position=at
	thing.rotation_degrees.y=yaw
	thing.scale=Vector3.ONE*mul
	_set_cast(thing,shadow and preview_shadows)
	parent_node.add_child(thing)
	return thing


func _model(id: String,asset_path: String,x: float,z: float,yaw: float=0.0,mul: float=1.0,shadow: bool=false,embed: float=0.0) -> Node3D:
	var y := Terrain.height_at(x,z)+embed
	var xyz := Vector3(x,y,z)
	var rec := {"id":id,"path":asset_path,"p":[x,y,z],"yaw":yaw,"scale":mul,"shadow":shadow and preview_shadows}
	_poses.append(rec)
	return _mount(id,asset_path,xyz,yaw,mul,shadow,self)


func _house(id: String,p: Vector2,yaw: float) -> void:
	var path := "res://dependencies/house/courtyard_facade.gltf"
	var house := _model(id,path,p.x,p.y,yaw,1.0,true)
	if house==null or not collision_proxies:
		return
	# Source has a solid decorative wall and overlaid door visual, not an interior.
	var frame := StaticBody3D.new()
	frame.name=id+"ExteriorOnlyProxy"
	frame.position=house.position
	frame.rotation_degrees.y=yaw
	frame.collision_layer=1
	frame.collision_mask=0
	frame.set_meta("visual_exterior_not_enterable",true)
	var block := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=Vector3(4.65,2.43,3.2)
	block.shape=shape
	block.position=Vector3(0,1.555,-.18)
	frame.add_child(block)
	add_child(frame)
	_solid_boxes.append(frame)


func _ridge(id: String,species: String,x: float,z: float,yaw: float,mul: float,far_at_start: bool=false,embed: float=-.12) -> void:
	var region := Node3D.new()
	region.name=id
	region.position=Vector3(x,Terrain.height_at(x,z)+embed,z)
	add_child(region)
	var base := "res://dependencies/rocks/"+species
	var near_path := base+"_near.gltf"
	var far_path := base+"_far.gltf"
	var near_node := _mount("Near",near_path,Vector3.ZERO,yaw,mul,false,region)
	var far_node := _mount("Far",far_path,Vector3.ZERO,yaw,mul,false,region)
	if near_node==null or far_node==null:
		return
	near_node.visible=not far_at_start
	far_node.visible=far_at_start
	_rocks.append({"anchor":region,"near":near_node,"far":far_node,"far_enabled":far_at_start})
	var selected := far_path if far_at_start else near_path
	_poses.append({"id":id,"path":selected,"p":[region.position.x,region.position.y,region.position.z],
		"yaw":yaw,"scale":mul,"shadow":false})


func _place_hamlet() -> void:
	_house("HouseWest",Terrain.PLOTS[0],90.0)
	_house("HouseEast",Terrain.PLOTS[1],-90.0)
	var farm := "res://dependencies/farm/"
	# Yard thresholds leave physically open approach lanes, not a forced gate.
	_model("WestFenceAS",farm+"split_rail_fence.gltf",-8.8,2.0,90)
	_model("WestFenceAN",farm+"split_rail_fence.gltf",-8.8,9.0,90)
	_model("WestGateLeaf",farm+"hinged_leaf.gltf",-8.8,3.2,-47)
	_model("WestPallet",farm+"slat_pallet.gltf",-11.15,2.4,28)
	_model("WestStraw",farm+"straw_stack.gltf",-10.5,8.8,23)
	_model("EastFenceAS",farm+"split_rail_fence.gltf",8.4,-11.65,90)
	_model("EastFenceAN",farm+"split_rail_fence.gltf",8.4,-4.45,90)
	_model("EastTrough",farm+"stone_trough.gltf",10.4,-10.7,19)
	_model("EastPallet",farm+"slat_pallet.gltf",11.0,-4.7,-12)
	_model("EastStraw",farm+"straw_stack.gltf",12.2,-4.7,55)
	# Disjoint inherited near/far meshes. Outcrops remain noncolliding displays.
	_ridge("WestOutcrop","eroded_spur",-22.2,2.6,38,1.26)
	_ridge("EastOutcrop","talus_outcrop",24.6,5.8,-21,1.23)
	_ridge("NearFieldStones","talus_outcrop",-16.7,15.5,41,.58)
	_ridge("NorthRidgeOne","ridgeline",-27,-31,31,2.55,true,-1.30)
	_ridge("NorthRidgeTwo","eroded_spur",-16.5,-30,-18,2.77,true,-1.14)
	_ridge("NorthRidgeThree","ridgeline",-13.3,-30,10,1.67,true,-.64)
	_ridge("NorthRidgeFour","ridgeline",11.6,-34.3,8,2.19,true,-1.3)
	_ridge("NorthRidgeFive","talus_outcrop",21.8,-34,-31,3.06,true,-1.1)
	_ridge("NorthRidgeSix","ridgeline",27.6,-32,23,2.69,true,-1.3)


func _add_light() -> void:
	var world := WorldEnvironment.new()
	world.name="FixtureEnvironment"
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#9cb4bf")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#a2b6c7")
	env.ambient_light_energy=.73
	env.glow_enabled=false
	env.volumetric_fog_enabled=false
	world.environment=env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name="FixtureKey"
	sun.rotation_degrees=Vector3(-46,-35,0)
	sun.light_color=Color("#fff0d9")
	sun.light_energy=1.12
	sun.shadow_enabled=preview_shadows
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=55.0
	add_child(sun)


func _add_camera() -> void:
	var camera := Camera3D.new()
	camera.name="FixtureSurvey"
	camera.position=Vector3(22,21,37)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=51.0
	add_child(camera)
	camera.look_at(to_global(Vector3(0,1.1,-6)))
	camera.current=true


func update_visual_lod(observer_local: Vector3) -> Dictionary:
	## No _process hook. A future separate host can call this without touching collision.
	var valid := (observer_local.is_finite() and _build_finished and absf(observer_local.x)<10000.0
		and absf(observer_local.y)<10000.0 and absf(observer_local.z)<10000.0)
	if not valid:
		return {"accepted":false,"reason":"non_finite_or_unavailable_input"}
	var near_count := 0
	for binding: Dictionary in _rocks:
		var d: float = observer_local.distance_to(binding.anchor.position)
		var show_far: bool = binding.far_enabled
		if show_far and d < LOD_NEAR_M:
			show_far=false
		elif not show_far and d > LOD_FAR_M:
			show_far=true
		binding.near.visible=not show_far
		binding.far.visible=show_far
		binding.far_enabled=show_far
		if not show_far:
			near_count+=1
	return {"accepted":true,"near":near_count,"far":_rocks.size()-near_count,"no_collision_changed":true}


func describe_local(location: Vector2) -> Dictionary:
	if not location.is_finite():
		return {"status":"outside"}
	var d := absf(location.x-Terrain.road_center(location.y))
	if d>Terrain.GRID_EDGE or location.y<Terrain.Z_MIN or location.y>Terrain.Z_MAX:
		return {"status":"outside"}
	var band := "lane" if d<=Terrain.HALF_LANE else ("shoulder" if d<=Terrain.HALF_SHOULDER else ("right_of_way" if d<=Terrain.HALF_ROW else "land"))
	return {"status":"fixture_source_only","fixture":_scope_id,"band":band,
		"analytic_y_m":Terrain.height_at(location.x,location.y),"not_collision_or_drive_authority":true}


func interface_status() -> Dictionary:
	return {"ready":_build_finished,"error":_error,"scope":SCOPE,"fixture":_scope_id,"tile_count":_tiles.size(),
		"rock_pair_count":_rocks.size(),"placement_count":_poses.size(),"proxy_count":_solid_boxes.size(),
		"owner_world_placement":false,"vehicle_or_npc_enrollment":false}


func export_visual_fixture() -> Dictionary:
	var tiled: Array[Dictionary]=[]
	for tile: MeshInstance3D in _tiles:
		var a := tile.mesh.surface_get_arrays(0)
		var pos: Array=[]
		var col: Array=[]
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			pos.append([v.x,v.y,v.z])
		for c: Color in a[Mesh.ARRAY_COLOR]:
			col.append([c.r,c.g,c.b,c.a])
		tiled.append({"verts":pos,"colors":col,"indices":Array(a[Mesh.ARRAY_INDEX])})
	return {"tiles":tiled,"placements":_poses.duplicate(true)}
