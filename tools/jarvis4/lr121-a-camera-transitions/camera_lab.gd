extends Node3D
## Projects intent into this isolated scene's own camera and nowhere else.

const State := preload("res://camera_state.gd")
const Clearance := preload("res://clearance_fixture.gd")
const ANCHOR := Vector3(0.0, 0.35, 0.0)
const MODE_LABELS := ["Назари аввал", "Назари сеюм", "Телефон"]
const SCENARIO_LABELS := ["Кушода", "Девор", "Танг", "Шифти паст", "Роҳ пурра баста"]

var state := State.new()
var _serial := 0
var _scenario_index := 0
var _phone_allowed := true
var _yaw := 0.0
var _pitch := -0.06
var _result: Dictionary = {}
var _probe := Clearance.new([])
var _avatar: MeshInstance3D
@onready var _rig: Camera3D = $Rig
@onready var _mask: ColorRect = $UI/Mask
@onready var _phone_mark: Label = $UI/PhoneMark
@onready var _status: Label = $UI/Top/Stack/Status
@onready var _row: HFlowContainer = $UI/Top/Stack/ModeRow


func _ready() -> void:
	_box($Scenery, Vector3(0.0, -0.13, -6.0), Vector3(25.0, 0.24, 26.0), Color("#57765c"))
	_box($Scenery, Vector3(-2.6, 1.3, -6.0), Vector3(1.1, 2.6, 0.9), Color("#dda866"))
	_box($Scenery, Vector3(1.5, 0.65, -5.2), Vector3(0.9, 1.3, 0.9), Color("#94b4cc"))
	_box($Scenery, Vector3(2.8, 1.85, -8.8), Vector3(1.2, 3.7, 1.4), Color("#f1cf89"))
	_avatar = _box($Scenery, Vector3(0.0, 0.72, 0.0), Vector3(0.48, 1.44, 0.42), Color("#83e59e"))
	_row.get_node("First").pressed.connect(request_mode.bind(State.Mode.FIRST))
	_row.get_node("Third").pressed.connect(request_mode.bind(State.Mode.THIRD))
	_row.get_node("Phone").pressed.connect(request_mode.bind(State.Mode.PHONE))
	_row.get_node("Back").pressed.connect(close_phone)
	_row.get_node("Fixture").pressed.connect(cycle_fixture)
	_row.get_node("Gate").pressed.connect(toggle_phone)
	_apply_pose()


func request_mode(mode: int) -> void:
	_serial += 1
	if state.request(mode, _serial) == State.Request.PENDING:
		_commit.call_deferred(_serial)
	_apply_pose()


func close_phone() -> void:
	_serial += 1
	if state.close_phone(_serial) == State.Request.PENDING:
		_commit.call_deferred(_serial)
	_apply_pose()


func _commit(serial: int) -> void:
	if state.commit(serial):
		_apply_pose()


func toggle_phone() -> void:
	_phone_allowed = not _phone_allowed
	state.set_phone_allowed(_phone_allowed)
	_row.get_node("Phone").disabled = not _phone_allowed
	_row.get_node("Gate").text = "Маҳдуд кардани телефон" if _phone_allowed else "Иҷозати телефон"
	_apply_pose()


func cycle_fixture() -> void:
	choose_fixture(Clearance.SCENARIOS[(_scenario_index + 1) % Clearance.SCENARIOS.size()])


func choose_fixture(name: String) -> bool:
	var next: int = Clearance.SCENARIOS.find(name)
	if next < 0:
		return false
	_scenario_index = next
	_probe = Clearance.new(Clearance.scenario_boxes(name))
	for node in $Obstacles.get_children():
		$Obstacles.remove_child(node)
		node.queue_free()
	for box in _probe.geometry():
		_box($Obstacles, box.get_center(), box.size, Color("#a16b54"))
	_apply_pose()
	return true


func snapshot() -> Dictionary:
	return _result.duplicate(true)


func _apply_pose() -> void:
	_result = state.solve(ANCHOR, _yaw, _pitch, _probe.trace)
	var visible_camera: bool = _result["visible"]
	_mask.visible = not visible_camera
	_phone_mark.visible = visible_camera and state.mode() == State.Mode.PHONE
	_avatar.visible = visible_camera and _result.get("effective") == State.Mode.THIRD
	var name: String = MODE_LABELS[state.mode()]
	var fixture_name: String = SCENARIO_LABELS[_scenario_index]
	if visible_camera:
		var pos: Vector3 = _result["position"]
		_rig.look_at_from_position(pos, pos + Vector3(_result["forward"]))
		_rig.fov = _result["fov"]
		_rig.make_current()
		if _result.get("reason") == "third_fallback":
			name += " → Назари аввал"
		elif _result["clipped"]:
			name += " · Ба монеа мутобиқ шуд"
	else:
		_rig.clear_current(false)
		name += " · Намоиш муваққатан пӯшида"
	_status.text = "%s  /  %s" % [name, fixture_name]


static func _box(parent: Node3D, center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var material := StandardMaterial3D.new()
	mesh.size = size
	material.albedo_color = color
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
	instance.position = center
	return instance
