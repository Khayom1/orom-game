extends RefCounted
## One-pass PBR on real transit artwork. Only known material/model pairs are
## eligible. Read the effective surface AFTER the regional fleet's paint tint;
## never replace player damage/lighting shaders, split meshes or copy textures.
const MAPS := {
	"daewoo_nexia":"res://assets/traffic_fleet/daewoo_nexia_rough.res",
	"mercedes_sprinter":"res://assets/traffic_fleet/mercedes_sprinter_rough.res",
}
const PAINT := {
	"opel_astra_g":"Enamel", "toyota_corolla_s_2012":"EXT | Magnetic gray metallic clearcoat",
	"mercedes_c_class_w202":"Enamel", "vaz_2107":"CarBody",
}
const GLASS := {
	"opel_astra_g":["Window"], "toyota_corolla_s_2012":["EXT | Laminated pale blue glass"],
	"mercedes_c_class_w202":["Glazing"], "vaz_2107":["Windows"], "daewoo_nexia":["WindowTint"],
	"mercedes_sprinter":["Cab glazing","Passenger glazing"],
}
# Non-owning: changing location cannot pin a retired model or its textures.
static var _weak_finishes:Dictionary={}
static var _writes:=0

static func apply(mesh:MeshInstance3D,model:String)->void:
	if mesh.mesh==null or not GLASS.has(model):return
	for i in mesh.mesh.get_surface_count():
		var src:=mesh.get_active_material(i) as StandardMaterial3D
		if src==null or src.emission_enabled or src.next_pass!=null:continue
		# Some personalised paint overrides don't retain the source resource
		# name; classify by the actual mesh, then preserve the *active* colour.
		var base:=mesh.mesh.surface_get_material(i)
		if base==null:continue
		var name_in_art:=String(base.resource_name)
		var finish:=""
		if name_in_art==PAINT.get(model,"__none"):finish="paint"
		elif name_in_art in GLASS[model]:finish="glass"
		elif name_in_art=="TrafficExterior" and MAPS.has(model):finish="atlas"
		if finish=="" or src.has_meta(&"road_surface_finish"):continue
		var mat:=_surface(src,model,finish)
		if mat!=src:mesh.set_surface_override_material(i,mat)

static func _surface(src:StandardMaterial3D,model:String,finish:String)->StandardMaterial3D:
	var key:=str(src.get_instance_id())+"/"+model+"/"+finish
	var weak:WeakRef=_weak_finishes.get(key)
	if weak!=null:
		var reused:=weak.get_ref() as StandardMaterial3D
		if reused!=null:return reused
	# Respect authored packing. In particular the Niva uses two metallic/
	# roughness atlases already; it is deliberately excluded.
	if src.roughness_texture!=null or src.clearcoat_enabled:return src
	var mat:=src.duplicate(false) as StandardMaterial3D
	if finish=="atlas":
		var map:=load(String(MAPS[model])) as Texture2D
		if map==null:return src
		mat.roughness_texture=map
		mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.roughness=1.
	elif finish=="paint":
		# Native roughness describes the original paint layer. A thin second
		# specular lobe, not a fake emission or cubemap baked to the vehicle,
		# catches grazing reflections without turning worn paint into chrome.
		mat.clearcoat_enabled=true
		mat.clearcoat=.20 if model=="vaz_2107" else .45
		mat.clearcoat_roughness=.32 if model=="vaz_2107" else .22
	else:
		# Dielectric glazing, not metal. Keep source tint, alpha, transparency
		# mode and occlusion so driver visibility remains authored at each LOD.
		mat.metallic=0.
		mat.roughness=clampf(src.roughness,.12,.22)
	mat.set_meta(&"road_surface_finish",true)
	_weak_finishes[key]=weakref(mat)
	_writes+=1
	if _writes%64==0:
		for k:String in _weak_finishes.keys():
			if _weak_finishes[k].get_ref()==null:_weak_finishes.erase(k)
	return mat
