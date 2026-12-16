extends RefCounted
## Read-only structural peer gate for the exact independent A1 fixture.
## Counts resource topology/range states, not API draws, GPU memory, or FPS.

const FIXTURE_KIND := "j3-123-rural-environment"
const BASE := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const TERRAIN := {"TerrainNorth":7104, "TerrainSouth":5328}
const HOUSE := {"HouseWest":372,"HouseEast":372}
const FARM := {"WestFenceAS":156,"WestFenceAN":156,"WestGateLeaf":96,"WestPallet":108,"WestStraw":48,
	"EastFenceAS":156,"EastFenceAN":156,"EastTrough":96,"EastPallet":108,"EastStraw":48}
const ROCKS := ["WestOutcrop","EastOutcrop","NearFieldStones","NorthRidgeOne","NorthRidgeTwo","NorthRidgeThree",
	"NorthRidgeFour","NorthRidgeFive","NorthRidgeSix"]
const DEFAULT := {"resident_surfaces":32,"visible_surfaces":23,"visible_triangles":15114,
	"material_texture_resources":0,"light_count":1,"shadow_light_count":1,"shadow_map_edge_px":1024,
	"shadow_caster_meshes":2,"shadow_caster_triangles":744}

static func _expected_policy(policy: Dictionary) -> bool:
	if policy.size()!=DEFAULT.size():
		return false
	for key in DEFAULT:
		if not policy.has(key):
			return false
		var n: Variant = policy[key]
		if not (n is int or n is float) or not is_finite(float(n)) or float(n)<0.0 or floorf(float(n))!=float(n) or float(n)>float(DEFAULT[key]):
			return false
	return true

static func _mesh_nodes(root: Node) -> Array:
	var matches: Array = []
	if root is MeshInstance3D:
		matches.append(root)
	for child in root.find_children("*","MeshInstance3D",true,false):
		matches.append(child)
	return matches

static func _slot(holder: Node, expected: int, reason: Array[String], allowed: Dictionary) -> MeshInstance3D:
	if holder==null:
		reason.append("SLOT_NOT_FOUND")
		return null
	var matches := _mesh_nodes(holder)
	if matches.size()!=1:
		reason.append("SLOT_MESH_CARDINALITY:"+str(holder.name))
		return null
	var item: MeshInstance3D = matches[0]
	allowed[item.get_instance_id()] = true
	if item.mesh==null or item.mesh.get_surface_count()!=1 or _triangles(item.mesh,0)!=expected:
		reason.append("SLOT_MESH_TRIANGLES:"+str(holder.name))
	return item

static func _triangles(mesh: Mesh, surface: int) -> int:
	if not mesh is ArrayMesh or mesh.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES:
		return -1
	var arrays: Array = mesh.surface_get_arrays(surface)
	if arrays.size()!=Mesh.ARRAY_MAX:
		return -1
	var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	if not vertices is PackedVector3Array or vertices.is_empty():
		return -1
	var count: int = idx.size() if idx is PackedInt32Array and not idx.is_empty() else vertices.size()
	if count<=0 or count%3!=0:
		return -1
	if idx is PackedInt32Array:
		for value in idx:
			if value<0 or value>=vertices.size():
				return -1
	@warning_ignore("integer_division")
	return count/3

static func _bound_camera_candidate(n: MeshInstance3D, camera: Camera3D, frustum: Array[Plane]) -> bool:
	# Conservative 8-corner bounding-box plane exclusion: not real renderer visibility.
	var test := camera.global_position - camera.global_basis.z * maxf(camera.near+5.0,6.0)
	var local := n.mesh.get_aabb()
	for plane in frustum:
		var sign_against_inside := 1.0 if plane.distance_to(test)<0.0 else -1.0
		var outside := true
		for corner in range(8):
			var world := n.global_transform * local.get_endpoint(corner)
			if sign_against_inside * plane.distance_to(world) <= 0.0001:
				outside=false
				break
		if outside:
			return false
	return true

static func _claim_inventory(root: Node3D,reason: Array[String]) -> Dictionary:
	var allowed: Dictionary={}
	for group in [TERRAIN,HOUSE,FARM]:
		for name in group:
			var node := _slot(root.get_node_or_null(NodePath(name)),int(group[name]),reason,allowed)
			if node!=null and not node.is_visible_in_tree():
				reason.append("REQUIRED_VISIBLE_SLOT_HIDDEN:"+name)
	var near_count := 0
	var far_count := 0
	var lod_signature := ""
	for name in ROCKS:
		var anchor := root.get_node_or_null(NodePath(name))
		if anchor==null or anchor.get_child_count()!=2:
			reason.append("LOD_PAIR_INCOMPLETE:"+name)
			continue
		var near := _slot(anchor.get_node_or_null("Near"),90,reason,allowed)
		var far := _slot(anchor.get_node_or_null("Far"),28,reason,allowed)
		if near==null or far==null:
			reason.append("LOD_PAIR_INCOMPLETE:"+name)
			continue
		var a := near.is_visible_in_tree()
		var b := far.is_visible_in_tree()
		if a==b:
			reason.append("LOD_VISIBILITY_NOT_EXCLUSIVE:"+name)
		lod_signature+="N" if a and not b else ("F" if b and not a else "X")
		near_count+=int(a)
		far_count+=int(b)
	return {"allowed":allowed,"near":near_count,"far":far_count,"mask":lod_signature}

static func measure(root: Node3D, policy: Dictionary = DEFAULT, lights_expected := true, shadows_expected := true, camera_expected := true) -> Dictionary:
	if root==null or not root.is_inside_tree():
		return {"accepted":false,"errors":["FIXTURE_NOT_IN_TREE"]}
	if not _expected_policy(policy):
		return {"accepted":false,"errors":["POLICY_INVALID_OR_LOOSENED"]}
	var reason: Array[String]=[]
	if not root.has_method("interface_status") or root.get_meta("jarvis3_scope","")!=FIXTURE_KIND or root.get_meta("read_only_baseline","")!=BASE:
		return {"accepted":false,"errors":["WRONG_FIXTURE_OR_UNREADY_IDENTITY"]}
	var state: Dictionary = root.interface_status()
	if state.get("ready")!=true or state.get("error")!="":
		reason.append("FIXTURE_BUILD_INCOMPLETE")
	if state.get("tile_count")!=2 or state.get("rock_pair_count")!=9 or state.get("placement_count")!=21:
		reason.append("FIXTURE_INVENTORY_INCOMPLETE")
	if state.get("owner_world_placement")!=false or state.get("vehicle_or_npc_enrollment")!=false:
		reason.append("UNEXPECTED_WORLD_AUTHORITY")
	var inventory := _claim_inventory(root,reason)
	var exact: Dictionary=inventory.allowed
	var nodes := _mesh_nodes(root)
	var cams := root.find_children("*","Camera3D",true,false)
	var camera: Camera3D = cams[0] if cams.size()==1 else null
	var planes: Array[Plane] = []
	if camera!=null:
		planes=camera.get_frustum()
	var counts := {"resident_meshes":nodes.size(),"resident_surfaces":0,"resident_triangles":0,"visible_meshes":0,
		"visible_surfaces":0,"visible_triangles":0,"terrain_triangles":0,"material_texture_resources":0,
		"material_texture_slots_all_meshes":0,"unique_material_resources":0,"unique_mesh_resources":0,
		"opaque_surfaces":0,"visible_opaque_surfaces":0,"shadow_caster_meshes":0,
		"shadow_caster_triangles":0,"shadow_light_count":0,"shadow_map_edge_px":0,"light_count":0,
		"camera_count":cams.size(),"candidate_meshes_in_camera_bounds":0,"candidate_triangles_in_camera_bounds":0,
		"lod_near":inventory.near,"lod_far":inventory.far,"visibility_mask":inventory.mask}
	var tx := {}
	var unique_materials := {}
	var unique_meshes := {}
	for value in nodes:
		var n: MeshInstance3D=value
		if not exact.has(n.get_instance_id()):
			reason.append("UNEXPECTED_MESH_NODE:"+str(n.name))
		if n.material_overlay != null:
			reason.append("UNBUDGETED_MATERIAL_OVERLAY")
		var mesh := n.mesh
		if mesh==null:
			reason.append("EMPTY_MESH_NODE:"+str(n.name))
			continue
		unique_meshes[mesh.get_instance_id()]=true
		var alive := n.is_visible_in_tree()
		counts.visible_meshes+=int(alive)
		var cast := n.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if cast:
			if not HOUSE.has(String(n.name)) and not (n.get_parent()!=null and HOUSE.has(String(n.get_parent().name))):
				reason.append("UNEXPECTED_NON_HOUSE_SHADOW_CASTER")
			if n.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				reason.append("UNSUPPORTED_SHADOW_MODE")
			counts.shadow_caster_meshes+=1
		var candidate := alive and camera!=null and _bound_camera_candidate(n,camera,planes)
		counts.candidate_meshes_in_camera_bounds+=int(candidate)
		for s in mesh.get_surface_count():
			var triangles := _triangles(mesh,s)
			if triangles<0:
				reason.append("INVALID_TRIANGLE_ARRAY")
				continue
			counts.resident_surfaces+=1
			counts.resident_triangles+=triangles
			if TERRAIN.has(String(n.name)):
				counts.terrain_triangles+=triangles
			if alive:
				counts.visible_surfaces+=1
				counts.visible_triangles+=triangles
				if cast:
					counts.shadow_caster_triangles+=triangles
			if candidate:
				counts.candidate_triangles_in_camera_bounds+=triangles
			var mat: Material=n.get_active_material(s)
			if not mat is BaseMaterial3D:
				reason.append("NON_BASE_OR_MISSING_MATERIAL")
				continue
			unique_materials[mat.get_instance_id()]=true
			if mat.next_pass!=null:
				reason.append("UNBUDGETED_MATERIAL_NEXT_PASS")
			for property in mat.get_property_list():
				if int(property.type)!=TYPE_OBJECT or "texture" not in str(property.name):
					continue
				var item: Variant=mat.get(property.name)
				if item is Texture:
					tx[item.get_instance_id()]=true
					counts.material_texture_slots_all_meshes+=1
			if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
				reason.append("NONOPAQUE_MATERIAL")
			else:
				counts.opaque_surfaces+=1
				counts.visible_opaque_surfaces+=int(alive)
	counts.material_texture_resources=tx.size()
	counts.unique_material_resources=unique_materials.size()
	counts.unique_mesh_resources=unique_meshes.size()
	for item in root.find_children("*","VisualInstance3D",true,false):
		if not (item is MeshInstance3D or item is DirectionalLight3D):
			reason.append("UNBUDGETED_VISUAL_INSTANCE_TYPE:"+item.get_class())
	var lights := root.find_children("*","Light3D",true,false)
	counts.light_count=lights.size()
	var envs := root.find_children("*","WorldEnvironment",true,false)
	if envs.size()!=int(lights_expected):
		reason.append("ENVIRONMENT_POLICY_MISMATCH")
	for env_node in envs:
		var e: Environment = env_node.environment
		if e==null or e.fog_enabled or e.volumetric_fog_enabled or e.glow_enabled or e.ssr_enabled or e.ssao_enabled or e.ssil_enabled or e.sdfgi_enabled:
			reason.append("UNEXPECTED_ENVIRONMENT_PASS")
		if e!=null and (e.background_mode!=Environment.BG_COLOR or e.sky!=null or e.ambient_light_source!=Environment.AMBIENT_SOURCE_COLOR):
			reason.append("UNBUDGETED_SKY_OR_ENVIRONMENT_TEXTURE")
		if e!=null and e.adjustment_enabled:
			reason.append("UNEXPECTED_ENVIRONMENT_PASS")
	for l in lights:
		if not l is DirectionalLight3D:
			reason.append("NON_DIRECTIONAL_LIGHT")
		if l.light_projector!=null:
			reason.append("UNBUDGETED_LIGHT_PROJECTOR_TEXTURE")
		if l.shadow_enabled:
			counts.shadow_light_count+=1
			counts.shadow_map_edge_px=int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size",0))
			if counts.shadow_map_edge_px!=1024:
				reason.append("SHADOW_MAP_SETTING_MISMATCH")
			if not l is DirectionalLight3D or l.directional_shadow_mode!=DirectionalLight3D.SHADOW_ORTHOGONAL:
				reason.append("UNEXPECTED_SHADOW_CASCADE_MODE")
	if counts.light_count!=int(lights_expected) or counts.camera_count!=int(camera_expected) or counts.shadow_light_count!=int(shadows_expected and lights_expected):
		reason.append("LIGHT_CAMERA_OR_SHADOW_EXACT_POLICY")
	if counts.shadow_caster_meshes!=2*int(shadows_expected):
		reason.append("SHADOW_CASTER_COUNT_MISMATCH")
	if counts.resident_meshes!=32 or counts.resident_surfaces!=32 or counts.visible_meshes!=23 or counts.visible_surfaces!=23:
		reason.append("RESIDENT_OR_VISIBLE_COUNTS_NOT_EXACT")
	if counts.terrain_triangles!=12432 or counts.resident_triangles!=15366 or counts.visible_triangles!=14556+62*int(counts.lod_near) or int(counts.lod_near)+int(counts.lod_far)!=9:
		reason.append("TRIANGLE_OR_LOD_TOTALS_NOT_EXACT")
	for cap in policy:
		if int(counts[cap])>int(policy[cap]):
			reason.append("BUDGET_EXCEEDED:"+cap)
	reason.sort()
	return {"accepted":reason.is_empty(),"errors":reason,"counts":counts,
		"frustum_is_only_conservative_camera_aabb_test":camera!=null,
		"renderer_draw_or_fps_readback":false}
