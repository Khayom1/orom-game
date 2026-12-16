extends "res://runtime/stage/stage_visual.gd"
## Test-only suffix adapter. Never installed on stock/prototypes or an authoritative yard.
func _mesh(model: String, role: String) -> Mesh:
	var key := model+"/"+role
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	if role not in ROLES or not models.has(model):
		return null
	var path := "res://generated/"+model+"/"+role+".glb"
	if models[model].files[role].get("path") != path:
		return null
	var scene := ResourceLoader.load(path,"PackedScene") as PackedScene
	if scene==null:
		return null
	var n := scene.instantiate()
	var out: Mesh = null
	if n is MeshInstance3D:
		out = (n as MeshInstance3D).mesh
	else:
		var matches := n.find_children("*","MeshInstance3D",true,false)
		if matches.size()==1:
			out = (matches[0] as MeshInstance3D).mesh
	n.free()
	if out != null:
		_mesh_cache[key]=out
	return out
