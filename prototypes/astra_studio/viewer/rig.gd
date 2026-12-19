extends RefCounted

# Input adapter only. All poses are absolute offsets from the authored pivots.
const PARTS := [
	"DoorFL","DoorFR","DoorRL","DoorRR","Bonnet","Hatch",
	"WheelFL","WheelFR","WheelRL","WheelRR","WiperL","WiperR",
	"Steering","NeedleSpeed","NeedleRPM","NeedleFuel","NeedleTemp","GearLever","BrakeFL","BrakeFR"
]
# Matches the three Astra entries in LR-127 integration_public/public-registry.json.
const PAINT := {"gray": Color("747c7e"), "dark_blue": Color("344763"), "muted_green": Color("536850")}
var chassis: Node3D
var parts := {}
var rest := {}
var finishes := {}

func bind(car: Node3D, detail: int = 0) -> bool:
	chassis = car
	var complete := true
	var expected := PARTS if detail == 0 else (PARTS.slice(0,18) if detail == 1 else [])
	for id in expected:
		var pivot := car.find_child(id, true, false) as Node3D
		if pivot == null:
			push_error("Missing pivot " + id)
			complete = false
			continue
		parts[id] = pivot
		rest[id] = pivot.transform
	for mesh in car.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as StandardMaterial3D
			if not source:
				continue
			var label := source.resource_name
			if label in ["Enamel","Window","Dipped","Stop"]:
				if not finishes.has(label):
					finishes[label] = source.duplicate()
				mesh.set_surface_override_material(surface, finishes[label])
	if finishes.has("Window"):
		finishes.Window.cull_mode = BaseMaterial3D.CULL_DISABLED
	for key in ["Enamel","Window","Dipped","Stop"]:
		if not finishes.has(key):
			push_warning("No surface " + key)
	return complete

func paint(color: String) -> void:
	if finishes.has("Enamel"):
		finishes.Enamel.albedo_color = PAINT[color]

func lamps(dipped: bool, brake: bool) -> void:
	for id in ["Dipped","Stop"]:
		if finishes.has(id):
			var mat: StandardMaterial3D = finishes[id]
			mat.emission_enabled = dipped if id == "Dipped" else brake
			mat.emission = Color("ffeed5") if id == "Dipped" else Color("f70400")
			mat.emission_energy_multiplier = 3.0

func _rotate(id: String, axis: Vector3, angle: float) -> void:
	if parts.has(id):
		parts[id].transform = rest[id] * Transform3D(Basis(axis, deg_to_rad(angle)), Vector3.ZERO)

func panel(id: String, fraction: float) -> void:
	var stop: float = {"DoorFL":-58, "DoorFR":58, "DoorRL":-53, "DoorRR":53, "Bonnet":-54, "Hatch":73}[id]
	_rotate(id, Vector3.RIGHT if id in ["Hatch","Bonnet"] else Vector3.UP, stop * clampf(fraction, 0, 1))

func wheel(id: String, travel: float, steer_rad: float, roll_rad: float) -> void:
	# Brakes follow steering and travel but remain stationary on the carrier.
	# Apply suspension in vehicle space, preserving the exporter's local frames.
	var front := id.begins_with("WheelF")
	var turn := Basis(Vector3.UP, steer_rad if front else 0.0)
	var targets := [id, id.replace("Wheel","Brake")] if front else [id]
	for part in targets:
		if not parts.has(part):
			continue
		var pivot: Node3D = parts[part]
		var parent_to_car := chassis.global_transform.affine_inverse() * pivot.get_parent_node_3d().global_transform
		var pose: Transform3D = parent_to_car * rest[part]
		pose.origin.y += travel
		pose.basis = turn * Basis(Vector3.RIGHT, roll_rad if part == id else 0.0) * pose.basis
		pivot.transform = parent_to_car.affine_inverse() * pose

func wipers(raining: bool, seconds: float) -> void:
	var sweep := 0.5 - 0.5 * cos(seconds * TAU / 1.2) if raining else 0.0
	for id in ["WiperL", "WiperR"]:
		_rotate(id, Vector3.UP, -66 * sweep)

func cockpit(clockwise: float, kmh: float, rpm: float, fuel: float, temperature: float, stick: Vector2) -> void:
	_rotate("Steering", Vector3.BACK, clockwise)
	_rotate("NeedleSpeed", Vector3.BACK, 240 * clampf(kmh / 220.0, 0, 1))
	_rotate("NeedleRPM", Vector3.BACK, 240 * clampf(rpm/7000, 0, 1))
	_rotate("NeedleFuel", Vector3.BACK, 100 * clampf(fuel, 0, 1))
	_rotate("NeedleTemp", Vector3.BACK, 100 * clampf(temperature, 0, 1))
	_rotate("GearLever", Vector3.BACK, 9 * clampf(stick.x, -1, 1))
	if parts.has("GearLever"):
		parts.GearLever.rotate_object_local(Vector3.RIGHT, deg_to_rad(11 * clampf(stick.y, -1, 1)))
