extends SceneTree
## Close-model streaming must keep its authored atlases and leave the source scene untouched.
const PAD=preload("res://game/yozgand/panj_civic_arrival.gd")
const SURFACE=preload("res://game/yozgand/panj_arrival_surface.gdshader")
const AGGREGATE=preload("res://assets/yozgand_real/materials/packed_ground.webp")
var checks:=0
var failures:=0

func _initialize()->void: run.call_deferred()
func require(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("PANJ_FILTER_FAIL ",label)

func run()->void:
	var pad:=PAD.new()
	var end:=Vector3(2910.,8.,5540.)
	require(pad.prepare(end,end-Vector3(1,0,3)),"prepare")
	root.add_child(pad)
	require(pad.build_now() and pad.art.size()==6,"six openable civic buildings")
	var seen:=0
	var stages:={}
	for b: Node3D in pad.art.values():
		b.update_for_observer(b.global_position)
	for _i in 240:
		await create_timer(.018, true, false, true).timeout
		await physics_frame
		if pad.art.values().all(func(b:Node3D):return is_instance_valid(b.get("_near"))):break
	for b:Node3D in pad.art.values():
		var close:=b.get("_near") as Node3D
		var far:=b.get("_far") as Node3D
		require(is_instance_valid(close) and is_instance_valid(far) and not far.visible, String(b.name)+" nearby model")
		if close==null:continue
		var meshes:=close.find_children("*","MeshInstance3D",true,false)
		if close is MeshInstance3D:meshes.push_front(close)
		var bound:=0
		for ns:Node in meshes:
			var mesh:=ns as MeshInstance3D
			if mesh.mesh==null:continue
			for k in mesh.mesh.get_surface_count():
				var original:=mesh.mesh.surface_get_material(k) as StandardMaterial3D
				var active:=mesh.get_active_material(k) as StandardMaterial3D
				if original==null or active==null or original==active:continue
				if original.albedo_texture==null:continue
				if active.texture_filter!=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:continue
				bound+=1
				require(original.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,"main scene unchanged")
				require(active.albedo_texture==original.albedo_texture and active.normal_texture==original.normal_texture and active.roughness_texture==original.roughness_texture, "preserve authored atlases")
				require(active.emission_enabled==original.emission_enabled and active.emission_texture==original.emission_texture,"no new night emitters")
		require(bound>0, String(b.name)+" filtered visible atlas")
		stages[String(b.name)]=bound
		seen+=bound
	var floors:=0
	for n:Node in pad.find_children("*","MeshInstance3D",true,false):
		if n.material_override is ShaderMaterial and n.material_override.shader==SURFACE:
			floors+=1
			require(n.material_override.get_shader_parameter("actual_aggregate")==AGGREGATE,"shared mineral study")
	require(floors==2,"painted lanes and promenade ground")
	var plaza:=pad.get_node("PanjPublicRealm/CourtAndCrossings") as MeshInstance3D
	var plaza_mat:=plaza.get_active_material(0) as ShaderMaterial
	require(plaza_mat.get_shader_parameter("panj_stone_detail")==true and plaza_mat.get_shader_parameter("actual_aggregate")==AGGREGATE,"visit-only stone promenade")
	var ordinary:=load("res://game/chashmasor_town.gd").new() as Node3D
	require(not ordinary.use_panj_stone_detail,"stock town remains opt-out")
	ordinary.free()
	print("PANJ_MATERIAL_QUALITY ",checks-failures,"/",checks," streamed=",stages," surfaces=",seen)
	quit(1 if failures else 0)
