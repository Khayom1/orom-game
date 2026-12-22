extends Node3D

const CLOSED_X := 3.32
const OPEN_X := 4.71
var slide_anim: Tween
@onready var slider := $SlideRail as AnimatableBody3D
@onready var leaf := $Visuals/slider as Node3D

func _ready() -> void:
	var interior := get_node_or_null("Visuals/inside") as GeometryInstance3D
	if interior:
		interior.visibility_range_end = 24.0
		interior.visibility_range_end_margin = 3.0
	set_kitchen_open(true, false)

# Production interaction can call this method, but no global player action is registered.
func set_kitchen_open(state: bool, animate: bool = true) -> void:
	if slide_anim and slide_anim.is_running():
		slide_anim.kill()
	var goal := OPEN_X if state else CLOSED_X
	if animate:
		slide_anim = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		slide_anim.tween_method(_slide, slider.position.x, goal, 0.26)
	else:
		_slide(goal)

func _slide(x: float) -> void:
	if slider and leaf:
		slider.position.x = x
		leaf.position.x = x - CLOSED_X
