extends Node3D
## Local physical reflections for polished materials at the two inhabited
## road hubs, not screen-space copies or geometry behind the player hidden
## from the main camera. Only one stationary engine probe is resident.
## Open roads retain the high resolution regional radiance cubemap.
## Culling mask contains only the authored scenery; moving people, wheels,
## held phone, traffic and particles never leave ghosts in a captured cube.
const STATIC_CAPTURE_MASK := 1<<16 # 17/18/19 are local character/phone bits.
const WARM_M := 125.0
const RELEASE_M := 160.0
const CAPTURE_RANGE_M := 115.0
const SCAN_BUDGET := 96
const VILLAGE_ROOTS := ["RoadsFieldsAndRills","ExteriorOnlyBuildings","CivicDestinations","TwentyEnterableFamilyHomes","OrchardsCourtyardsAndTreeLines","WesternNeighborhood","NeighborhoodShadeAndPlanting","YozgandStreetCourts"]
const PANJ_ROOTS := ["PanjCivicArrival/PanjPublicRealm","PanjCivicArrival/CivicPad","PanjMappedQuarter","NeighborhoodShadeAndPlanting","MappedRoadsideContext"]
var land:Node3D
var probe:ReflectionProbe
var _region := ""
var _period := -1
var _wet_class:=0
var _centre := Vector3.INF
var _pending:Array[Node] = []
var _tagged:Array[WeakRef] = []
var captures := 0
var tagged_count := 0
var _geometry_count:=0
var _retry_frame:=0

func setup(world:Node3D)->void:
	land=world

func _horizontal_squared(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length_squared()

func _candidate(at:Vector3)->Dictionary:
	var origin:Vector3=land.arrival_marker()+Vector3.UP*1.65
	var best:Dictionary={}
	if _horizontal_squared(at,origin)<=WARM_M*WARM_M:
		best={"zone":"village","at":origin,"roots":VILLAGE_ROOTS,"size":Vector3(88.,22.,84.),"yaw":0.}
	var site:=land.get("panj") as Node3D
	if is_instance_valid(site) and bool(site.get("built")):
		# Actual public visitor lane beside the marked parking, not an invented
		# camera room or a probe inside the BMW. Site-local coordinate system.
		var centre:=site.to_global(Vector3(29.25,1.65,-86.2))
		if _horizontal_squared(at,centre)<=WARM_M*WARM_M and (best.is_empty() or _horizontal_squared(at,centre)<_horizontal_squared(at,best.at)):
			best={"zone":"panj","at":centre,"roots":PANJ_ROOTS,"size":Vector3(100.,22.,92.),"yaw":site.global_rotation.y}
	return best

func tick(at:Vector3,period:int,wetness:=0.0)->void:
	if not at.is_finite() or not is_instance_valid(land):return
	# A transition must not retain bright day reflections in a dark street.
	# The real live sky handles in-between sun/fog values. At every stable
	# period reconstruct once (never on frame-time/performance pressure).
	if period<0:
		if not _region.is_empty():clear()
		return
	# A single recapture for a sustained wet surface and once after drying,
	# not for each moving raindrop or gradual uniform update.
	var wet:=1 if wetness>=.72 else 0 if wetness<=.08 else _wet_class
	if not _region.is_empty() and (period!=_period or wet!=_wet_class or _horizontal_squared(at,_centre)>RELEASE_M*RELEASE_M):clear()
	_wet_class=wet
	if _region.is_empty():
		if Engine.get_physics_frames()<_retry_frame:return
		var rec:=_candidate(at)
		if rec.is_empty():_retry_frame=Engine.get_physics_frames()+30;return
		_region=rec.zone;_period=period;_centre=rec.at
		# Create the node only after bounded root traversal; capture cannot
		# begin on a partially tagged collection of scenery.
		_capture_size=rec.size;_capture_yaw=rec.yaw
		for path:String in rec.roots:
			var top:=land.get_node_or_null(path)
			if is_instance_valid(top):_pending.append(top)
		if _pending.is_empty():clear();_retry_frame=Engine.get_physics_frames()+60;return
		for n:Node in get_viewport().get_children():
			if n is DirectionalLight3D:_tag_light(n)
	if is_instance_valid(probe):return
	for i in mini(SCAN_BUDGET,_pending.size()):
		var item:Node=_pending.pop_back()
		if not is_instance_valid(item):continue
		_pending.append_array(item.get_children())
		if item is Light3D:
			if _horizontal_squared(item.global_position,_centre)<CAPTURE_RANGE_M*CAPTURE_RANGE_M:_tag_light(item)
			continue
		if not item is MeshInstance3D and not item is MultiMeshInstance3D:continue
		var geo:=item as GeometryInstance3D
		if geo.layers!=1 or not geo.is_visible_in_tree():continue
		if item is MeshInstance3D and (item.mesh==null or item.skin!=null):continue
		if item is MultiMeshInstance3D and item.multimesh==null:continue
		var bounds:=geo.global_transform*geo.get_aabb()
		var nearest:=_centre.clamp(bounds.position,bounds.end)
		if nearest.distance_squared_to(_centre)>CAPTURE_RANGE_M*CAPTURE_RANGE_M:continue
		geo.layers|=STATIC_CAPTURE_MASK
		_tagged.append(weakref(geo))
		_geometry_count+=1
	if not _pending.is_empty():return
	if _geometry_count==0:clear();_retry_frame=Engine.get_physics_frames()+60;return
	tagged_count=_tagged.size()
	# Official Mobile probe path, parallax-corrected local volumes.
	# One update renders six faces over six frames, no UPDATE_ALWAYS loop.
	probe=ReflectionProbe.new()
	probe.name="StationaryDistrictReflection"
	probe.position=to_local(_centre)
	probe.rotation.y=_capture_yaw
	probe.size=_capture_size
	probe.blend_distance=8.
	probe.box_projection=true
	probe.max_distance=CAPTURE_RANGE_M
	probe.enable_shadows=true
	probe.update_mode=ReflectionProbe.UPDATE_ONCE
	probe.cull_mask=STATIC_CAPTURE_MASK
	probe.reflection_mask=1
	probe.ambient_mode=ReflectionProbe.AMBIENT_ENVIRONMENT
	add_child(probe)
	captures+=1

func _tag_light(light:Light3D)->void:
	if light.layers==1:
		light.layers|=STATIC_CAPTURE_MASK
		_tagged.append(weakref(light))

var _capture_size:=Vector3.ZERO
var _capture_yaw:=0.

func clear()->void:
	if is_instance_valid(probe):
		probe.hide()
		remove_child(probe)
		probe.queue_free()
	probe=null
	for ref:WeakRef in _tagged:
		var geometry:=ref.get_ref() as VisualInstance3D
		if is_instance_valid(geometry):geometry.layers&=~STATIC_CAPTURE_MASK
	_tagged.clear();_pending.clear();_region="";_period=-1;_centre=Vector3.INF;tagged_count=0;_geometry_count=0

func _exit_tree()->void:
	# Nodes are already leaving the same world; avoid removing children
	# recursively in tree teardown, but drop our layer bit on any live item.
	for ref:WeakRef in _tagged:
		var geometry:=ref.get_ref() as VisualInstance3D
		if is_instance_valid(geometry):geometry.layers&=~STATIC_CAPTURE_MASK
	_tagged.clear();_pending.clear()
