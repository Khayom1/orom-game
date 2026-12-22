extends Node3D
## Use grouped visibility with shared origin for reliable exterior/far transitions.
var near_nodes: Array[GeometryInstance3D] = []
var far_nodes: Array[GeometryInstance3D] = []
var rooms: Array[GeometryInstance3D] = []
var distant := false
var far_interiors := false
func _ready() -> void:
	for element in $Visual.find_children("*", "MeshInstance3D", true, false):
		if "distant" in String(element.name).to_lower():
			far_nodes.append(element)
		elif "interior" in String(element.name).to_lower():
			rooms.append(element)
		else:
			near_nodes.append(element)
	_apply()
func _process(_delta:float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera: update_distance(global_position.distance_to(camera.global_position))
func update_distance(meters:float) -> void:
	var far_now := meters > (60.0 if distant else 68.0)
	var no_rooms := meters > (27.0 if far_interiors else 32.0)
	if distant != far_now or no_rooms != far_interiors:
		distant=far_now
		far_interiors=no_rooms
		_apply()
func _apply() -> void:
	for m in near_nodes: m.visible=not distant
	for m in far_nodes: m.visible=distant
	for m in rooms: m.visible=not distant and not far_interiors
