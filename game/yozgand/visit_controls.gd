extends "res://game/touch_controls.gd"
## Retain native movement/look/jump/camera; save/LAN phone is not part of a visit.
func action_centers() -> Dictionary:
	var shown := super.action_centers()
	shown.erase(&"settings")
	shown.erase(&"phone")
	return shown
