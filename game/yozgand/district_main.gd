extends Node3D
## Native district entry point. Never instantiate, pause, or restore the legacy
## coastline. Its scene and save format remain recoverable on the archive ref.
const District = preload("res://game/yozgand/yozgand_real.tscn")
const Session = preload("res://game/yozgand/visit.gd")
var session: CanvasLayer
var quality:=2
var handset_directory:="user://yozgand-panj/phone"

func _ready()->void:
	session=Session.new()
	session.name="DistrictSession"
	add_child(session)
	session.open_primary(self,District)

func reset_district()->void:
	# Restart only the district; never overwrite or migrate old saves.
	get_tree().reload_current_scene()
