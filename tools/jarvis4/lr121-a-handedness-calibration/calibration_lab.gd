extends MarginContainer

const Gauge := preload("res://aim_calibration.gd")
var calibration := Gauge.new()
var _sequence := 0
var _result: Dictionary = {}
var _feedback: Dictionary = {}
@onready var _board: Control = $Stack/Board
@onready var _status: Label = $Stack/Status
@onready var _tools: HFlowContainer = $Stack/Tools


func _ready() -> void:
	_tools.get_node("Mirror").toggled.connect(_board.set_mirrored)
	var presets: OptionButton = _tools.get_node("Preset")
	for title in ["Кушода", "Амудӣ бо канор", "Уфуқӣ бо канор", "Ҷой кам"]:
		presets.add_item(title)
	presets.item_selected.connect(_board.set_profile)
	var slider: HSlider = _tools.get_node("Gain")
	slider.value_changed.connect(_change_gain)
	_tools.get_node("Sample").pressed.connect(_apply.bind(Vector2(24, -12)))
	_tools.get_node("Replay").pressed.connect(_replay)
	_board.hit_named.connect(_hit)
	_board.raw_aim.connect(_apply)
	_change_gain(slider.value)


func _change_gain(value: float) -> void:
	if calibration.set_gain(value):
		_status.text = "Ҳассосият ×%.2f · Тағйирот танҳо дар ин намуна аст." % value


func _hit(target: String) -> void:
	if target.is_empty():
		_status.text = "Ба ягон тугма нарасидед."
	else:
		_status.text = "Ҷойи ламс: %s" % String(_board.TITLES[target])


func _apply(raw: Vector2) -> void:
	_sequence += 1
	_feedback = calibration.calibrate(Gauge.raw_packet(raw, _sequence, calibration.revision()))
	if _feedback["accepted"]:
		_result = _feedback.duplicate()
		var v: Vector2 = _result["rotation"]
		_status.text = "Ҳассосият ×%.2f · Гардиши ҳисобӣ: %.3f / %.3f радиан" % [calibration.gain(), v.x, v.y]
	else:
		_status.text = "Ҳаракати воридшуда қабул нашуд."


func _replay() -> void:
	if _result.is_empty():
		_status.text = "Аввал намунаи ҳаракатро санҷед."
		return
	_feedback = calibration.calibrate(_result)
	_status.text = "Натиҷаи ҳисобшуда дубора зарб карда нашуд."


func receipt() -> Dictionary:
	return {"last_accepted": _result.duplicate(), "last_feedback": _feedback.duplicate()}
