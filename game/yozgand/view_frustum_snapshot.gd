extends RefCounted
## Exact reused world-space plane snapshots for high-fanout interest scans.
## Never share across cameras, viewport/aspect/projection changes or frames.
## Stores no Node references or physics decisions; it merely removes repeated
## array construction from the existing conservative bound comparisons.
static var _frame := Vector2i(-1,-1)
static var _cache: Dictionary = {}
static var computed := 0
static var reused := 0
const CAP := 8

static func planes(camera:Camera3D)->Array[Plane]:
	var frame:=Vector2i(Engine.get_physics_frames(),Engine.get_process_frames())
	if frame!=_frame:
		_cache.clear()
		_frame=frame
	# A camera can be rotated by tests, a second active lens or the control
	# handler between two queries in a single frame; cache only the exact
	# world transform and effective projection, not the Euler orientation.
	var id:=camera.get_instance_id()
	var pose:=camera.get_camera_transform()
	var projection:=camera.get_camera_projection()
	var prior:Dictionary=_cache.get(id,{})
	if not prior.is_empty() and prior.pose==pose and prior.projection==projection:
		reused+=1
		return prior.planes
	var exact:=camera.get_frustum()
	computed+=1
	if _cache.size()>=CAP and not _cache.has(id):_cache.clear()
	_cache[id]={"pose":pose,"projection":projection,"planes":exact}
	return exact
