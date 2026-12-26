extends RefCounted
## Source-measured optical regions in original traffic-shell local metres.
## only candidate triangles are copied once per family/tier; original body,
## atlas, paint and normal response remain untouched. Each instance owns only
## light-state shader uniforms; no rear OmniLight, per-frame mesh work or shadows.
const REGIONS:Dictionary={
	"vaz_2107":{"front":[Vector3(.367,.61,-2.016),Vector3(.729,.80,-1.924)],"rear":[Vector3(.313,.589,1.960),Vector3(.675,.745,2.017)],"optic":Vector3(.505,.73,-1.950),"materials":["Details_Transparent"],"front_uv":Vector4(.151,.417,.281,.523),"rear_uv":Vector4(.625,.3125,.875,.375)},
	"lada_niva_4x4":{"front":[Vector3(.537,.701,-1.758),Vector3(.664,.848,-1.700)],"rear":[Vector3(.256,.677,1.720),Vector3(.365,.785,1.772)],"optic":Vector3(.60,.775,-1.740),"materials":["Niva_Artist_Atlas"]},
	"daewoo_nexia":{"front":[Vector3(.335,.555,-2.080),Vector3(.655,.667,-1.965)],"rear":[Vector3(.582,.650,1.950),Vector3(.776,.785,2.112)],"optic":Vector3(.50,.61,-2.036),"materials":["TrafficExterior"]},
	"mercedes_c_class_w202":{"front":[Vector3(.337,.541,-2.270),Vector3(.643,.741,-2.197)],"rear":[Vector3(.355,.620,1.987),Vector3(.824,.851,2.246)],"optic":Vector3(.493,.639,-2.241),"materials":["Trim"],"front_uv":Vector4(74./512.,.06,241./512.,.47)},
	"mercedes_sprinter":{"front":[Vector3(.521,.796,-2.831),Vector3(.914,1.123,-2.463)],"rear":[Vector3(.824,.749,2.657),Vector3(.987,1.049,2.879)],"optic":Vector3(.715,.95,-2.74),"materials":["TrafficExterior"],"front_uv":Vector4(.8125,.50,1.,.5625),"rear_uv":Vector4(.375,.5625,.4375,.625)},
	"uaz_452":{"front":[Vector3(.314,.888,-2.095),Vector3(.474,1.072,-2.052)],"rear":[Vector3(.642,.804,1.973),Vector3(.720,.937,1.994)],"optic":Vector3(.394,.980,-2.067),"materials":["Lens","DistanceTint"]},
	"izh_2715":{"front":[Vector3(.395,.525,-1.938),Vector3(.597,.725,-1.837)],"rear":[Vector3(.535,.435,1.830),Vector3(.735,.605,1.895)],"optic":Vector3(.50,.625,-1.897),"materials":["IZH_Coachwork_PBR","IZH_DistanceTint"],"far_spatial":true},
}
const SHADER:=preload("res://game/yozgand/district_traffic_lamps.gdshader")
static func optic(model:String)->Vector3:
	if not REGIONS.has(model):return Vector3.INF
	var shift:float=0.
	if model=="daewoo_nexia":shift=preload("res://game/yozgand/district_nexia_player.gd").MID_Z
	else:shift=preload("res://game/yozgand/district_rural_player.gd").PROFILES[model].mid_z
	var p:Vector3=REGIONS[model].optic
	return p-Vector3(0.,0.,shift)

static func _overlaps(triangle:Array,box:Array)->bool:
	var lo:Vector3=Vector3.INF
	var hi:Vector3=-Vector3.INF
	for v:Vector3 in triangle:
		var at:=Vector3(absf(v.x),v.y,v.z)
		lo=lo.min(at);hi=hi.max(at)
	var a:Vector3=box[0];var b:Vector3=box[1]
	return hi.x>=a.x and lo.x<=b.x and hi.y>=a.y and lo.y<=b.y and hi.z>=a.z and lo.z<=b.z

static func _subset(mesh:Mesh,slot:int,profile:Dictionary)->ArrayMesh:
	var a:Array=mesh.surface_get_arrays(slot)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL]!=null else PackedVector3Array()
	var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
	var colors:PackedColorArray=a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	var out:=PackedVector3Array();var normals:=PackedVector3Array();var tex:=PackedVector2Array();var tint:=PackedColorArray()
	var count:=indices.size() if not indices.is_empty() else v.size()
	for at in range(0,count-2,3):
		var ids:Array=[indices[at],indices[at+1],indices[at+2]] if not indices.is_empty() else [at,at+1,at+2]
		var tri:Array=[v[ids[0]],v[ids[1]],v[ids[2]]]
		if not _overlaps(tri,profile.front) and not _overlaps(tri,profile.rear):continue
		var face:Vector3=(v[ids[1]]-v[ids[0]]).cross(v[ids[2]]-v[ids[0]]).normalized()
		for id:int in ids:
			out.append(v[id]);normals.append(n[id] if n.size()==v.size() else face)
			tex.append(uv[id] if uv.size()==v.size() else Vector2.ZERO)
			tint.append(colors[id] if colors.size()==v.size() else Color.WHITE)
	if out.is_empty():return null
	var data:Array=[];data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=out;data[Mesh.ARRAY_NORMAL]=normals;data[Mesh.ARRAY_TEX_UV]=tex;data[Mesh.ARRAY_COLOR]=tint
	var subset:=ArrayMesh.new();subset.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return subset

static func _lens(parent:Node3D,subset:ArrayMesh,original:BaseMaterial3D,profile:Dictionary,slot:int,far_spatial:bool)->MeshInstance3D:
	var lens:=MeshInstance3D.new();lens.name="SourceOpticLight"+str(slot)
	lens.mesh=subset;lens.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=ShaderMaterial.new();mat.shader=SHADER
	mat.set_shader_parameter("front_min",profile.front[0]);mat.set_shader_parameter("front_max",profile.front[1])
	mat.set_shader_parameter("rear_min",profile.rear[0]);mat.set_shader_parameter("rear_max",profile.rear[1])
	mat.set_shader_parameter("front_uv",profile.get("front_uv",Vector4(0.,0.,1.,1.)))
	mat.set_shader_parameter("rear_uv",profile.get("rear_uv",Vector4(0.,0.,1.,1.)))
	mat.set_shader_parameter("base_tint",original.albedo_color)
	mat.set_shader_parameter("use_vertex_color",original.vertex_color_use_as_albedo)
	mat.set_shader_parameter("has_texture",original.albedo_texture!=null)
	if original.albedo_texture!=null:mat.set_shader_parameter("albedo_map",original.albedo_texture)
	mat.set_shader_parameter("far_spatial_only",far_spatial)
	lens.material_override=mat;lens.visible=false
	parent.add_child(lens)
	return lens

static func _attach_optics(shell:Node3D,source:Node3D,profile:Dictionary,key_base:String,cache:Dictionary,entries:Array[MeshInstance3D],far_spatial:bool=false)->void:
	var retained:Array=[]
	for node:MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
		if node.mesh==null:continue
		for slot:int in node.mesh.get_surface_count():
			if node.mesh is ArrayMesh and node.mesh.surface_get_primitive_type(slot)!=Mesh.PRIMITIVE_TRIANGLES:continue
			var original:=node.mesh.surface_get_material(slot) as BaseMaterial3D
			if original==null or original.resource_name not in profile.materials:continue
			var key:="%s:%s:%s"%[key_base,node.name,slot]
			if not cache.has(key):cache[key]=_subset(node.mesh,slot,profile)
			var subset:=cache[key] as ArrayMesh
			if subset==null:continue
			if shell==source:entries.append(_lens(node,subset,original,profile,slot,far_spatial))
			else:
				var local:=node.transform;var parent:=node.get_parent_node_3d()
				while parent!=null and parent!=source:
					local=parent.transform*local;parent=parent.get_parent_node_3d()
				var lens:=_lens(shell,subset,original,profile,slot,far_spatial)
				lens.transform=local;entries.append(lens)
				retained.append({"mesh":subset,"material":original,"slot":slot,"transform":local})
	if shell!=source:cache["retained:"+key_base]=retained

static func bind(parts:Dictionary,shell:Node3D,far:bool,cache:Dictionary)->void:
	var model:String=parts.model
	if not REGIONS.has(model):return
	var profile:Dictionary=REGIONS[model].duplicate(true)
	var entries:Array[MeshInstance3D]=[]
	if model=="izh_2715" and far:
		var rear:Dictionary=profile.duplicate(true)
		profile.front=[Vector3(.404,.519,-1.947),Vector3(.606,.686,-1.908)]
		profile.rear=[Vector3(99.,99.,99.),Vector3(100.,100.,100.)]
		profile.materials=["IZH_DistanceTint"]
		_attach_optics(shell,shell,profile,model+":far-front",cache,entries,true)
		# Far mesh has discarded the red atlas, and the rear surface has moved.
		# Keep only small source-derived rear lamp triangles, never a fake
		# emissive panel or entire detailed vehicle in the distance.
		rear.front=[Vector3(99.,99.,99.),Vector3(100.,100.,100.)]
		rear.materials=["IZH_Coachwork_PBR"]
		var cache_key:=model+":retained-rear"
		if cache.has("retained:"+cache_key):
			for rec:Dictionary in cache["retained:"+cache_key]:
				var item:=_lens(shell,rec.mesh,rec.material,rear,rec.slot,false)
				item.transform=rec.transform;entries.append(item)
		else:
			var packed:=load(preload("res://game/yozgand/district_rural_player.gd").asset(model,false)) as PackedScene
			if packed!=null:
				var src:=packed.instantiate() as Node3D
				if src!=null:
					_attach_optics(shell,src,rear,cache_key,cache,entries,false)
					src.free()
	else:_attach_optics(shell,shell,profile,model+":"+str(far),cache,entries,false)
	parts["traffic_far_lamps" if far else "traffic_near_lamps"]=entries
	apply_state(parts,int(parts.get("beam_level",0)),bool(parts.get("service_braking",false)))

static func apply_state(parts:Dictionary,mode:int,braking:bool)->void:
	for key:String in ["traffic_far_lamps","traffic_near_lamps"]:
		for lens:MeshInstance3D in parts.get(key,[]):
			if not is_instance_valid(lens):continue
			var mat:=lens.material_override as ShaderMaterial
			mat.set_shader_parameter("beam_strength",0. if mode==0 else (1.65 if mode==2 else .88))
			mat.set_shader_parameter("rear_strength",1.75 if braking else (.22 if mode>0 else 0.))
			lens.visible=mode>0 or braking
