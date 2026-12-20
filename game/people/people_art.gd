extends RefCounted
## Small pressure-independent asset pool. Asset resolution never changes with
## frame pressure. Only the choice between real near/world meshes is spatial.
const ROOT:="res://game/people/rigs/"
var pool:={}
var pending:={}
var source:={}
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
func get_scene(key:String, near:bool)->PackedScene:
	var path:=ROOT+key+("_LOD0.scn" if near else "_LOD1.scn")
	if pool.has(path):return pool[path]
	if not pending.has(path):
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
		if mat and _clothes(mat):
			mat=mat.duplicate(false) as BaseMaterial3D;mat.vertex_color_use_as_albedo=true;mat.vertex_color_is_srgb=true
		output.surface_set_material(j,mat)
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
	var color:=palette(person)
	if color==Color.WHITE:return
	for j in mesh.mesh.get_surface_count():
		var mat:=mesh.mesh.surface_get_material(j) as BaseMaterial3D
		if mat and _clothes(mat):
			var copy:=mat.duplicate(false) as BaseMaterial3D
			copy.albedo_color*=color;mesh.set_surface_override_material(j,copy)
static func adult_scale(person:Dictionary)->float:
	if person.own_art:return 1.
	if person.category=="student":
		var h:=1.25 if person.art=="F01M04" else 1.405 if person.art=="F01M03" else 1.56
		return clampf((1.22+float(int(person.age)-7)*.045)/h,.87,1.14)
	return .975+float(posmod(String(person.id).hash(),8))*.006
