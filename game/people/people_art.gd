extends RefCounted
## Small pressure-independent asset pool. Asset resolution never changes with
## frame pressure. Only the choice between real near/world meshes is spatial.
const ROOT:="res://game/people/rigs/"
var pool:={}
var pending:={}
var source:={}
var near_clock:={}
const Fabric:=preload("res://game/people/school_fabric.gdshader")
const Hair:=preload("res://game/people/school_hair.gdshader")
# Original color directions for existing Panj shifts; not a real hospital's
# official uniform. Profiles describe a garment, never replace a person.
const PANJ_CLINIC_FABRIC:={
	"shirin":["health_service",Color("#5897a8")],
	"p015_n02":["health_service",Color("#547c95")],
	"p039_n02":["health_service",Color("#42968a")],
	"p016_n02":["clinic_admin",Color("#bc9972")],
	"p037_n03":["clinic_admin",Color("#a88a70")],
}
const CLINIC_DYE_KEY:="_panj_clinic_fabric"
static func work_presentation(row:Dictionary,site:String,activity:String)->Dictionary:
	if site!="panj_hospital" or row.category!="adult" or row.own_art:return row
	var detail:Array=PANJ_CLINIC_FABRIC.get(row.id,[])
	if detail.is_empty() or row.role!=detail[0]:return row
	if activity!=row.role and not (row.id=="p015_n02" and activity=="night_round"):return row
	# Cosmetic copy consumed only by this native actor. The director still
	# owns the original ID and timetable. Keep work clothes as they leave.
	var presentation:=row.duplicate()
	presentation[CLINIC_DYE_KEY]=detail[1]
	return presentation
static func style(p:Dictionary)->Color:
	if p.own_art:return Color(0,0,0,0)
	var h:=String(p.id).hash()
	var cloth_seed:=h^(h>>11)^(h>>19)
	return Color(float(1+posmod(cloth_seed,9))/10.,float(posmod(h>>4,100))/99.,float(posmod(h>>10,100))/99.,float(posmod(h>>16,100))/99.)
static func authored_variant(mat:BaseMaterial3D,near_instance:bool,traits:Color,waist:float,head_top:float,work_dye:Color=Color.TRANSPARENT)->Material:
	if not mat or not mat.albedo_texture:return mat
	var hair:bool="hairstyle" in mat.resource_name.to_lower()
	# Only the opaque cloth and alpha-cut hairstyle are replaced. Keep true
	# metal, eye wetness, face micro-normal, skin roughness and shoe surfaces.
	if not hair and not _clothes(mat):return mat
	var v:=ShaderMaterial.new();v.shader=Hair if hair else Fabric
	v.set_shader_parameter(&"individual",near_instance)
	v.set_shader_parameter(&"actor_style",Vector4(traits.r,traits.g,traits.b,traits.a))
	v.set_shader_parameter(&"fibres" if hair else &"cloth",mat.albedo_texture)
	v.set_shader_parameter(&"surface_color",mat.albedo_color)
	v.set_shader_parameter(&"roughness_value",mat.roughness)
	if hair:v.set_shader_parameter(&"alpha_cut",mat.alpha_scissor_threshold);v.set_shader_parameter(&"crown_y",head_top)
	else:
		v.set_shader_parameter(&"waist",waist);v.set_shader_parameter(&"shirt_band",.14)
		if work_dye.a>.99:
			v.set_shader_parameter(&"work_dye",work_dye)
		var channel:=[Vector4(1,0,0,0),Vector4(0,1,0,0),Vector4(0,0,1,0),Vector4(0,0,0,1),Vector4(.333,.333,.333,0)]
		if mat.normal_enabled and mat.normal_texture:
			v.set_shader_parameter(&"has_normal",true);v.set_shader_parameter(&"normals",mat.normal_texture);v.set_shader_parameter(&"normal_strength",mat.normal_scale)
		if mat.ao_enabled and mat.ao_texture:
			v.set_shader_parameter(&"has_ao",true);v.set_shader_parameter(&"occlusion",mat.ao_texture);v.set_shader_parameter(&"occlusion_channel",channel[mat.ao_texture_channel])
		if mat.roughness_texture:
			v.set_shader_parameter(&"has_rough",true);v.set_shader_parameter(&"roughmap",mat.roughness_texture);v.set_shader_parameter(&"rough_channel",channel[mat.roughness_texture_channel])
	return v
static func detach_rig_mesh(old:Node3D)->void:
	# Drop the renderer instance's base while the source mesh and its override
	# materials are *still alive*. Releasing Node + shader overrides together
	# on one frame leaves stale renderer dependencies on GLES and headless.
	for n:MeshInstance3D in old.find_children("*","MeshInstance3D",true,false):
		if not n.mesh:continue
		var previous:Mesh=n.mesh
		var pins:Array[Material]=[]
		for i in n.get_surface_override_material_count():
			var m:=n.get_surface_override_material(i)
			if m:pins.append(m)
		n.mesh=null
		# Godot 4.6 lazily flushes changed geometry dependencies before
		# render. Retain old mesh/material resources through queued deletion.
		n.set_meta(&"_retiring_mesh",previous)
		n.set_meta(&"_retiring_materials",pins)
func discard_stale(wanted:Dictionary,now:float)->void:
	for path:String in pool.keys():
		if not path.ends_with("_LOD0.scn"):continue
		if wanted.has(path.get_file().get_basename().trim_suffix("_LOD0")):near_clock[path]=now
		elif not near_clock.has(path):near_clock[path]=now
		elif now-float(near_clock[path])>8.:pool.erase(path);near_clock.erase(path)
func get_scene(key:String, near:bool)->PackedScene:
	var path:=ROOT+key+("_LOD0.scn" if near else "_LOD1.scn")
	# Completing and retaining a previously requested small batch is decoupled
	# from whether its original candidate is still visible. Never fire six
	# near/eye/hair texture transcodes together on first opening a view.
	for loading:String in pending.keys():
		var status:=ResourceLoader.load_threaded_get_status(loading)
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			var ready:=ResourceLoader.load_threaded_get(loading) as PackedScene
			if ready:pool[loading]=ready
			pending.erase(loading)
		elif status==ResourceLoader.THREAD_LOAD_FAILED or status==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:pending.erase(loading)
	if pool.has(path):return pool[path]
	if not pending.has(path):
		if not pending.is_empty():return null
		if DisplayServer.get_name()=="headless":
			var s:=load(path) as PackedScene;if s:pool[path]=s
			return s
		var err:=ResourceLoader.load_threaded_request(path,"PackedScene",false)
		if err!=OK and err!=ERR_BUSY:return null
		pending[path]=true
	if ResourceLoader.load_threaded_get_status(path)!=ResourceLoader.THREAD_LOAD_LOADED:return null
	var sc:=ResourceLoader.load_threaded_get(path) as PackedScene
	pending.erase(path);if sc:pool[path]=sc
	return sc
func seated_mesh(key:String,note:bool)->ArrayMesh:
	var id:=key+("_write" if note else "_listen")
	if source.has(id):return source[id]
	var sc:=get_scene(key,false);if not sc:return null
	var p:=sc.instantiate()
	var original:MeshInstance3D=p.find_children("*","MeshInstance3D",true,false)[0]
	var baked:=load(ROOT+id+".res") as ArrayMesh
	var output:=baked.duplicate(false) as ArrayMesh
	for j in output.get_surface_count():
		var mat:=original.mesh.surface_get_material(j) as BaseMaterial3D
		output.surface_set_material(j,authored_variant(mat,false,Color(0,0,0,0),.085,output.get_aabb().end.y))
	source[id]=output;p.free()
	return output
static func palette(person:Dictionary)->Color:
	if person.own_art:return Color.WHITE
	var choices:=[Color("#e4d8c9"),Color("#c1d4dd"),Color("#bccbb5"),Color("#d4cadf"),Color("#d9c4c0"),Color("#ccdcca"),Color("#e4e0d5"),Color("#c1c3ce")]
	return choices[posmod(String(person.id).hash(),choices.size())]
static func _clothes(mat:BaseMaterial3D)->bool:
	var n:=mat.resource_name.to_lower()
	return ["tailoring","denim","coat","garment","knit","fabric","dress","shirt","workwear","outfit"].any(func(v:String)->bool:return v in n)
static func tint(mesh:MeshInstance3D,person:Dictionary)->void:
	if bool(person.own_art):return
	var tr:=style(person);var height:=mesh.get_aabb().size.y
	var work_dye:Color=person.get(CLINIC_DYE_KEY,Color.TRANSPARENT)
	for j in mesh.mesh.get_surface_count():
		var mat:=mesh.mesh.surface_get_material(j) as BaseMaterial3D
		if mat:
			var rendered:=authored_variant(mat,true,tr,height*.48,mesh.get_aabb().end.y,work_dye)
			if rendered!=mat:mesh.set_surface_override_material(j,rendered)
static func adult_scale(person:Dictionary)->float:
	if person.own_art:return 1.
	if person.category=="student":
		var h:=1.25 if person.art=="F01M04" else 1.405 if person.art=="F01M03" else 1.56
		return clampf((1.22+float(int(person.age)-7)*.045)/h,.87,1.14)
	return .975+float(posmod(String(person.id).hash(),8))*.006
