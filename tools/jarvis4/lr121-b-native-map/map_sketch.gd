extends Control
## Decorative projection; the exact same shown rows have native button alternatives.

const Model := preload("res://map_model.gd")
const INK := Color("e7f5fd")
const TONES := {"clinic": Color("9fe9c8"), "school": Color("ffdf9d"),
	"shop": Color("fdacd1"), "park": Color("b4d9ff")}
var _rows: Array = []
var _selected := ""

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_mode = FOCUS_NONE
	custom_minimum_size.y = 180.0
	resized.connect(queue_redraw)

func sync(rows: Array, selected: String) -> void:
	_rows = rows.duplicate(true)
	_selected = selected
	queue_redraw()

func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	draw_rect(bounds, Color("172f40"))
	for x in [0.20, 0.40, 0.60, 0.80]:
		var across: float = x * size.x
		draw_line(Vector2(across, 0), Vector2(across, size.y), Color("294354"), 1.0)
	for y in [0.25, 0.50, 0.75]:
		var down: float = y * size.y
		draw_line(Vector2(0.0, down), Vector2(size.x, down), Color("294354"), 1.0)
	for row in _rows:
		var pos := Model.map_point(row.point, bounds)
		var tone: Color = TONES[row.kind]
		match row.kind:
			"clinic":
				draw_line(pos - Vector2(8, 0), pos + Vector2(8, 0), tone, 4.0, true)
				draw_line(pos - Vector2(0, 8), pos + Vector2(0, 8), tone, 4.0, true)
			"school":
				draw_rect(Rect2(pos - Vector2(7, 7), Vector2(14, 14)), tone)
			"shop":
				draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -9), pos + Vector2(9, 0),
					pos + Vector2(0, 9), pos + Vector2(-9, 0)]), tone)
			"park":
				draw_circle(pos, 7, tone, false, 3.0, true)
		if row.id == _selected:
			draw_arc(pos, 15, 0, TAU, 30, INK, 2.5, true)
