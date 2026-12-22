extends Node3D
## Camera-dependent geometry only; resident bindings and collision stay unchanged.
const FAR_IN_SQ := 55.0 * 55.0
const FAR_OUT_SQ := 65.0 * 65.0
var near_meshes: Array[MeshInstance3D] = []
var far_mesh: MeshInstance3D
var using_far := false
var until_check := 0.0
func _ready() -> void:
	for child in $Art.find_children("*", "MeshInstance3D", true, false):
		var instance := child as MeshInstance3D
		if String(instance.name).begins_with("FarSilhouette"):
			far_mesh = instance
			far_mesh.visible = false
		else:
			near_meshes.append(instance)
func _process(dt: float) -> void:
	until_check -= dt
	if until_check > 0: return
	until_check = 0.35
	var cam := get_viewport().get_camera_3d()
	if cam: update_camera(cam.global_position)
func update_camera(pos: Vector3) -> void:
	if far_mesh == null: return
	var dist := (global_transform * Vector3(0,3.0,0)).distance_squared_to(pos)
	var next := dist >= (FAR_IN_SQ if using_far else FAR_OUT_SQ)
	if next == using_far: return
	using_far = next
	for instance in near_meshes: instance.visible = not next
	far_mesh.visible = next
