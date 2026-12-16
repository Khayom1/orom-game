extends Node3D
## Existing player context/line-of-sight path queries this transfer point.
var _pen:WeakRef
var _kind:=-1

func setup(pen:Node3D,kind:int)->void:
	_pen=weakref(pen)
	_kind=kind
	add_to_group("orom_mechanism")

func interaction_point()->Vector3:
	return global_position

func action_for(actor:CharacterBody3D)->StringName:
	var pen:Node3D=_pen.get_ref() if _pen!=null else null
	return pen.station_action(_kind,actor) if pen!=null else &""

func use(actor:CharacterBody3D,action:StringName)->bool:
	var pen:Node3D=_pen.get_ref() if _pen!=null else null
	return pen!=null and pen.transfer(_kind,actor,action)
