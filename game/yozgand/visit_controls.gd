extends "res://game/touch_controls.gd"
## Retain native movement/look/jump/camera; save/LAN phone is not part of a visit.
func action_centers() -> Dictionary:
	var shown := super.action_centers()
	shown.erase(&"settings")
	shown.erase(&"phone")
	return shown

func _begin_action(action: StringName, owner: int) -> void:
	# This visit has one nearby driver seat, not the main game's
	# hold-to-open/borrow menu. Reboard with one ordinary tap.
	if action == &"context" and context_action == &"vehicle_enter":
		_activate(action)
		return
	super._begin_action(action, owner)

var menu_open := false

func _input(event: InputEvent) -> void:
	if not menu_open: super._input(event)

func _draw() -> void:
	if not menu_open: super._draw()
